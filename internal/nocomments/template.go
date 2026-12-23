package main

import (
	"regexp"
	"strings"
)

var controlAction = regexp.MustCompile(`^(if|else|end|range|with|define|block|break|continue)\b|^\$\w*(\s*,\s*\$\w+)?\s*:?=`)

func withoutActions(src string) (string, []finding) {
	var text strings.Builder
	var findings []finding
	line := 1
	for {
		before, rest, found := strings.Cut(src, "{{")
		text.WriteString(before)
		line += strings.Count(before, "\n")
		if !found {
			return text.String(), findings
		}
		end := actionEnd(rest)
		if end < 0 {
			return text.String(), append(findings, finding{line, unterminated("template action")})
		}
		action := strings.TrimSpace(strings.TrimSuffix(strings.TrimPrefix(rest[:end], "-"), "-"))
		raw := strings.HasPrefix(action, "`") && strings.HasSuffix(action, "`") && strings.Count(action, "`") == 2
		newlines := strings.Count(rest[:end], "\n")
		switch {
		case strings.HasPrefix(action, "/*"):
			findings = append(findings, finding{line, isComment})
			text.WriteString(strings.Repeat("\n", newlines))
		case raw:
			text.WriteString(action[1 : len(action)-1])
		case controlAction.MatchString(action):
			text.WriteString(" " + strings.Repeat("\n", newlines))
		default:
			text.WriteString("x" + strings.Repeat("\n", newlines))
		}
		line += newlines
		src = rest[end+len("}}"):]
	}
}

func actionEnd(src string) int {
	if strings.HasPrefix(strings.TrimLeft(src, "- \t\r\n"), "/*") {
		closed := strings.Index(src, "*/")
		if closed < 0 {
			return -1
		}
		end := strings.Index(src[closed:], "}}")
		if end < 0 {
			return -1
		}
		return closed + end
	}
	for i := 0; i < len(src); i++ {
		switch src[i] {
		case '"', '\'', '`':
			end := closingQuote(src[i+1:], src[i], src[i] != '`')
			if end < 0 {
				return -1
			}
			i += 1 + end
		case '}':
			if strings.HasPrefix(src[i:], "}}") {
				return i
			}
		}
	}
	return -1
}

func closingQuote(src string, quote byte, escapes bool) int {
	for i := 0; i < len(src); i++ {
		if escapes && src[i] == '\\' {
			i++
			continue
		}
		if src[i] == quote {
			return i
		}
	}
	return -1
}
