package main

import (
	"regexp"
	"strings"
)

var (
	shellInterpreter = regexp.MustCompile(`^#!\s*(/usr)?/bin/(env +)?(sh|bash|dash)\b`)
	heredocStart     = regexp.MustCompile(`^<<(-?)[ \t]*(\\?[\w.-]+|'[^'\n]+'|"[^"\n]+")`)
	word             = regexp.MustCompile(`^[a-z]+`)
)

const (
	endOfInput     byte = 0
	blanks              = " \t\r"
	wordTerminates      = " \t\r\n;&|()<>"
)

var keepsCommandPosition = map[string]bool{
	"then": true, "do": true, "else": true, "elif": true, "if": true, "while": true, "until": true,
}

type heredoc struct {
	delimiter string
	stripTabs bool
	literal   bool
}

type nesting int

const (
	inParentheses nesting = iota
	inCase
)

type shellScanner struct {
	src      string
	pos      int
	pending  []heredoc
	findings []finding
	failed   bool
}

func isShellScript(content string) bool {
	return shellInterpreter.MatchString(content)
}

func scanShell(src string) []finding {
	s := &shellScanner{src: src}
	if strings.HasPrefix(src, "#!") {
		if !isShellScript(src) {
			return []finding{{1, "a script for an interpreter this check can't read"}}
		}
		s.pos = lineLength(src)
	}
	s.commands(endOfInput)
	if len(s.pending) > 0 {
		s.fail("here-document")
	}
	return s.findings
}

func (s *shellScanner) report(problem string) {
	s.findings = append(s.findings, finding{lineAt(s.src, min(s.pos, len(s.src))), problem})
}

func (s *shellScanner) fail(what string) {
	if !s.failed {
		s.report(unterminated(what))
	}
	s.failed = true
	s.pending = nil
	s.pos = len(s.src)
}

func (s *shellScanner) commands(closer byte) {
	startsWord, startsCommand := true, true
	var nested []nesting
	innermost := func(kind nesting) bool { return len(nested) > 0 && nested[len(nested)-1] == kind }
	for s.pos < len(s.src) {
		c := s.src[s.pos]
		switch {
		case c == '\\' && strings.HasPrefix(s.src[s.pos:], "\\\n"):
			s.pos += 2
			continue
		case c == '\n':
			s.pos++
			s.heredocs()
			startsWord, startsCommand = true, true
			continue
		case strings.IndexByte(blanks, c) >= 0:
			s.pos++
			startsWord = true
			continue
		case c == '#' && startsWord:
			s.report(isComment)
			s.comment(closer)
			continue
		case c == '`' && closer == '`':
			s.pos++
			return
		case startsWord && strings.HasPrefix(s.src[s.pos:], "(("):
			s.pos += 2
			s.arithmetic()
		case c == '(':
			nested = append(nested, inParentheses)
			s.pos++
			startsWord, startsCommand = true, true
			continue
		case c == ')':
			if closer == ')' && len(nested) == 0 {
				s.pos++
				return
			}
			if innermost(inParentheses) {
				nested = nested[:len(nested)-1]
			} else if !innermost(inCase) {
				s.report("a ) that closes nothing")
				s.failed = true
				s.pos = len(s.src)
				return
			}
			s.pos++
			startsWord, startsCommand = true, true
			continue
		case strings.IndexByte(";&|", c) >= 0:
			s.pos++
			startsWord, startsCommand = true, true
			continue
		case strings.HasPrefix(s.src[s.pos:], "<<<"):
			s.pos += 3
			startsWord = true
			continue
		case heredocStart.MatchString(s.src[s.pos:]):
			s.openHeredoc()
			startsWord = true
			continue
		case c == '<' || c == '>':
			s.pos++
			startsWord = true
			continue
		case startsWord && startsCommand && s.keyword() != "":
			keyword := s.keyword()
			s.pos += len(keyword)
			startsCommand = keepsCommandPosition[keyword]
			startsWord = false
			if keyword == "case" {
				nested = append(nested, inCase)
			}
			if keyword == "esac" && innermost(inCase) {
				nested = nested[:len(nested)-1]
			}
			continue
		case startsWord && startsCommand && (c == '{' || c == '!'):
			s.pos++
			startsWord = false
			continue
		default:
			s.part(false)
		}
		startsWord, startsCommand = false, false
	}
	if closer != endOfInput {
		s.fail("command substitution")
	}
}

func (s *shellScanner) keyword() string {
	found := word.FindString(s.src[s.pos:])
	end := s.pos + len(found)
	if end < len(s.src) && strings.IndexByte(wordTerminates, s.src[end]) < 0 {
		return ""
	}
	if found == "case" || found == "esac" || keepsCommandPosition[found] {
		return found
	}
	return ""
}

func (s *shellScanner) comment(closer byte) {
	for s.pos < len(s.src) && s.src[s.pos] != '\n' && (closer != '`' || s.src[s.pos] != '`') {
		s.pos++
	}
}

func (s *shellScanner) part(quoted bool) {
	c := s.src[s.pos]
	s.pos++
	switch c {
	case '\\':
		s.pos++
	case '\'':
		if !quoted {
			s.skipQuote('\'', false)
		}
	case '"':
		s.doubleQuoted()
	case '`':
		s.commands('`')
	case '$':
		s.expansion(quoted)
	}
}

func (s *shellScanner) skipQuote(mark byte, escapes bool) {
	end := closingQuote(s.src[min(s.pos, len(s.src)):], mark, escapes)
	if end < 0 {
		s.fail("quote")
		return
	}
	s.pos += end + 1
}

func (s *shellScanner) doubleQuoted() {
	for s.pos < len(s.src) {
		if s.src[s.pos] == '"' {
			s.pos++
			return
		}
		s.part(true)
	}
	s.fail("quote")
}

func (s *shellScanner) expansion(quoted bool) {
	rest := s.src[s.pos:]
	switch {
	case strings.HasPrefix(rest, "(("):
		s.pos += 2
		s.arithmetic()
	case strings.HasPrefix(rest, "("):
		s.pos++
		s.commands(')')
	case strings.HasPrefix(rest, "{"):
		s.pos++
		s.until("}", "parameter expansion", quoted)
	case strings.HasPrefix(rest, "'") && !quoted:
		s.pos++
		s.skipQuote('\'', true)
	case rest != "" && strings.IndexByte("#$?!@*-", rest[0]) >= 0:
		s.pos++
	}
}

func (s *shellScanner) arithmetic() {
	depth := 0
	for s.pos < len(s.src) {
		switch s.src[s.pos] {
		case '(':
			depth++
			s.pos++
		case ')':
			if depth == 0 && strings.HasPrefix(s.src[s.pos:], "))") {
				s.pos += 2
				return
			}
			depth--
			s.pos++
		default:
			s.part(false)
		}
	}
	s.fail("arithmetic expression")
}

func (s *shellScanner) until(closer, what string, quoted bool) {
	for s.pos < len(s.src) {
		if strings.HasPrefix(s.src[s.pos:], closer) {
			s.pos += len(closer)
			return
		}
		s.part(quoted)
	}
	s.fail(what)
}

func (s *shellScanner) openHeredoc() {
	match := heredocStart.FindStringSubmatch(s.src[s.pos:])
	s.pos += len(match[0])
	delimiter := strings.Trim(match[2], `\'"`)
	s.pending = append(s.pending, heredoc{delimiter, match[1] == "-", delimiter != match[2]})
}

func (s *shellScanner) heredocs() {
	for len(s.pending) > 0 {
		doc := s.pending[0]
		s.pending = s.pending[1:]
		start := s.pos
		for {
			if s.pos >= len(s.src) {
				s.fail("here-document")
				return
			}
			line := s.src[s.pos : s.pos+lineLength(s.src[s.pos:])]
			end := s.pos
			s.pos = min(len(s.src), s.pos+len(line)+1)
			if doc.stripTabs {
				line = strings.TrimLeft(line, "\t")
			}
			if line == doc.delimiter {
				s.embedded(doc, s.src[start:end], lineAt(s.src, start))
				break
			}
		}
	}
}

func (s *shellScanner) embedded(doc heredoc, body string, firstLine int) {
	if !strings.HasPrefix(body, "#!") {
		return
	}
	if !doc.literal {
		body = strings.NewReplacer(`\$`, `$`, "\\`", "`", `\\`, `\`).Replace(body)
	}
	for _, f := range scanShell(body) {
		s.findings = append(s.findings, finding{firstLine + f.line - 1, f.problem + " in a script this one writes"})
	}
}
