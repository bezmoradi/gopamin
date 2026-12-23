package main

import (
	"regexp"
	"strconv"
	"strings"
)

const shellKey = "run"

var (
	blockHeader      = regexp.MustCompile(`^[|>]([0-9+-]*)[ \t]*(#.*)?$`)
	githubExpression = regexp.MustCompile(`\$\{\{.*?\}\}`)
)

type yamlScanner struct {
	src        string
	pos        int
	findings   []finding
	key        string
	parent     int
	flow       int
	startsNode bool
}

func scanYAML(src string) []finding {
	s := &yamlScanner{src: src}
	for s.pos < len(s.src) {
		s.scanLine()
	}
	return s.findings
}

func (s *yamlScanner) report(problem string) {
	s.findings = append(s.findings, finding{lineAt(s.src, s.pos), problem})
}

func (s *yamlScanner) column() int {
	return s.pos - (strings.LastIndexByte(s.src[:s.pos], '\n') + 1)
}

func (s *yamlScanner) rest() string {
	return s.src[s.pos : s.pos+lineLength(s.src[s.pos:])]
}

func (s *yamlScanner) scanLine() {
	s.startsNode = true
	if s.flow == 0 {
		s.key = ""
		s.parent = -1
	}
	afterSpace := true
	for s.pos < len(s.src) {
		c := s.src[s.pos]
		switch {
		case c == '\n':
			s.pos++
			return
		case c == ' ' || c == '\t' || c == '\r':
			s.pos++
			afterSpace = true
			continue
		case c == '#' && afterSpace:
			s.report(isComment)
			s.pos += len(s.rest())
			continue
		case s.isIndicator("-?"):
			s.parent = s.column()
			s.pos++
		case s.isIndicator(":") || c == ':' && !s.startsNode && s.flow > 0:
			s.pos++
			s.startsNode = true
		case c == '[' || c == '{':
			s.flow++
			s.pos++
			s.startsNode = true
		case c == ']' || c == '}':
			s.flow = max(0, s.flow-1)
			s.pos++
			s.startsNode = false
		case c == ',' && s.flow > 0:
			s.pos++
			s.startsNode = true
			s.key = ""
		case s.startsNode && (c == '"' || c == '\''):
			s.quoted(c)
		case s.startsNode && s.flow == 0 && blockHeader.MatchString(strings.TrimRight(s.rest(), "\r")):
			s.block()
			return
		case s.startsNode && strings.IndexByte("&*!", c) >= 0:
			s.pos += nodePropertyLength(s.rest())
		default:
			s.plain()
		}
		afterSpace = false
	}
}

func (s *yamlScanner) isIndicator(marks string) bool {
	if strings.IndexByte(marks, s.src[s.pos]) < 0 {
		return false
	}
	return s.pos+1 == len(s.src) || strings.IndexByte(" \t\r\n", s.src[s.pos+1]) >= 0
}

func nodePropertyLength(rest string) int {
	if end := strings.IndexAny(rest, " \t,]}"); end > 0 {
		return end
	}
	return len(rest)
}

func (s *yamlScanner) quoted(mark byte) {
	start := s.pos
	column := s.column()
	end := quote{string(mark), mark == '"'}.end(s.src[start+1:])
	if end < 0 {
		s.report(unterminated("quoted scalar"))
		s.pos = len(s.src)
		return
	}
	s.pos += 1 + end
	s.scalar(s.src[start+1:s.pos-1], start+1, column)
}

func (s *yamlScanner) plain() {
	start := s.pos
	column := s.column()
	for s.pos < len(s.src) && s.src[s.pos] != '\n' {
		c := s.src[s.pos]
		if s.isIndicator(":") || s.flow > 0 && strings.IndexByte(",[]{}", c) >= 0 {
			break
		}
		if c == '#' && s.pos > start && strings.IndexByte(" \t", s.src[s.pos-1]) >= 0 {
			s.pos--
			break
		}
		s.pos++
	}
	s.scalar(s.src[start:s.pos], start, column)
}

func (s *yamlScanner) scalar(text string, start, column int) {
	s.startsNode = false
	if strings.HasPrefix(strings.TrimLeft(s.rest(), " \t"), ":") {
		s.key = strings.TrimSpace(text)
		s.parent = column
		return
	}
	s.embedded(text, start)
}

func (s *yamlScanner) block() {
	header := s.rest()
	digits := strings.Trim(blockHeader.FindStringSubmatch(strings.TrimRight(header, "\r"))[1], "+-")
	if at := strings.IndexByte(header, '#'); at >= 0 {
		s.report(isComment)
	}
	s.pos += len(header)
	if s.pos < len(s.src) {
		s.pos++
	}
	indent := 0
	if digits != "" {
		indent = max(0, s.parent) + int(digits[0]-'0')
	}
	start := s.pos
	for s.pos < len(s.src) {
		line := s.rest()
		if content := strings.TrimLeft(line, " "); strings.TrimSpace(content) != "" {
			width := len(line) - len(content)
			if indent == 0 {
				indent = max(width, s.parent+1)
			}
			if width < indent {
				break
			}
		}
		s.pos = min(len(s.src), s.pos+len(line)+1)
	}
	margin := regexp.MustCompile(`(?m)^ {1,` + strconv.Itoa(max(1, indent)) + `}`)
	s.embedded(margin.ReplaceAllString(s.src[start:s.pos], ""), start)
}

func (s *yamlScanner) embedded(text string, start int) {
	if s.key != shellKey {
		return
	}
	firstLine := lineAt(s.src, start)
	for _, f := range scanShell(githubExpression.ReplaceAllString(text, "x")) {
		s.findings = append(s.findings, finding{firstLine + f.line - 1, f.problem + " in a shell script"})
	}
}
