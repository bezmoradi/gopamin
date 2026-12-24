package main

import (
	goscanner "go/scanner"
	"go/token"
	"strings"
)

type syntax struct {
	line   []string
	block  [2]string
	quotes []quote
}

type quote struct {
	mark    string
	escapes bool
}

var (
	cssSyntax     = syntax{block: [2]string{"/*", "*/"}, quotes: []quote{{`"`, true}, {"'", true}}}
	graphQLSyntax = syntax{line: []string{"#"}, quotes: []quote{{`"""`, true}, {`"`, true}}}
	jsonSyntax    = syntax{line: []string{"//", "#"}, block: [2]string{"/*", "*/"}, quotes: []quote{{`"`, true}}}
	protoSyntax   = syntax{line: []string{"//"}, block: [2]string{"/*", "*/"}, quotes: []quote{{`"`, true}, {"'", true}}}
	sqlSyntax     = syntax{line: []string{"--", "#"}, block: [2]string{"/*", "*/"}, quotes: []quote{{"'", false}, {`"`, false}, {"`", false}}}
	tomlSyntax    = syntax{line: []string{"#"}, quotes: []quote{{`"""`, true}, {"'''", false}, {`"`, true}, {"'", false}}}
)

func scanCSS(src string) []finding     { return cssSyntax.scan(src) }
func scanGraphQL(src string) []finding { return graphQLSyntax.scan(src) }
func scanJSON(src string) []finding    { return jsonSyntax.scan(src) }
func scanProto(src string) []finding   { return protoSyntax.scan(src) }
func scanSQL(src string) []finding     { return sqlSyntax.scan(src) }
func scanTOML(src string) []finding    { return tomlSyntax.scan(src) }

func (s syntax) scan(src string) []finding {
	var findings []finding
	for i := 0; i < len(src); {
		rest := src[i:]
		line := lineAt(src, i)
		if s.startsLineComment(rest) {
			findings = append(findings, finding{line, isComment})
			i += lineLength(rest)
			continue
		}
		if s.block[0] != "" && strings.HasPrefix(rest, s.block[0]) {
			findings = append(findings, finding{line, isComment})
			end := strings.Index(rest[len(s.block[0]):], s.block[1])
			if end < 0 {
				return append(findings, finding{line, unterminated("comment")})
			}
			i += len(s.block[0]) + end + len(s.block[1])
			continue
		}
		if q, ok := s.startsString(rest); ok {
			end := q.end(rest[len(q.mark):])
			if end < 0 {
				return append(findings, finding{line, unterminated("string")})
			}
			i += len(q.mark) + end
			continue
		}
		i++
	}
	return findings
}

func (s syntax) startsLineComment(rest string) bool {
	for _, mark := range s.line {
		if strings.HasPrefix(rest, mark) {
			return true
		}
	}
	return false
}

func (s syntax) startsString(rest string) (quote, bool) {
	for _, q := range s.quotes {
		if strings.HasPrefix(rest, q.mark) {
			return q, true
		}
	}
	return quote{}, false
}

func (q quote) end(src string) int {
	for i := 0; i < len(src); i++ {
		if q.escapes && src[i] == '\\' {
			i++
			continue
		}
		if strings.HasPrefix(src[i:], q.mark) {
			return i + len(q.mark)
		}
	}
	return -1
}

func lineAt(src string, offset int) int {
	return 1 + strings.Count(src[:offset], "\n")
}

func lineLength(rest string) int {
	if end := strings.IndexByte(rest, '\n'); end >= 0 {
		return end
	}
	return len(rest)
}

func scanGo(src string) []finding {
	var findings []finding
	files := token.NewFileSet()
	file := files.AddFile("", files.Base(), len(src))
	var s goscanner.Scanner
	s.Init(file, []byte(src), func(at token.Position, message string) {
		findings = append(findings, finding{at.Line, "unreadable Go: " + message})
	}, goscanner.ScanComments)
	for {
		pos, kind, text := s.Scan()
		if kind == token.EOF {
			return findings
		}
		at := file.Position(pos)
		if kind == token.COMMENT && !isGoDirective(text, at.Column) {
			findings = append(findings, finding{at.Line, isComment})
		}
	}
}

func isGoDirective(text string, column int) bool {
	return column == 1 && (strings.HasPrefix(text, "//go:build ") || strings.HasPrefix(text, "//go:embed "))
}

func scanGoMod(src string) []finding {
	var findings []finding
	for i, line := range strings.Split(src, "\n") {
		_, note, found := strings.Cut(line, "//")
		if found && note != " indirect" {
			findings = append(findings, finding{i + 1, isComment})
		}
	}
	return findings
}

func scanIgnoreFile(src string) []finding {
	var findings []finding
	for i, line := range strings.Split(src, "\n") {
		if strings.HasPrefix(line, "#") {
			findings = append(findings, finding{i + 1, isComment})
		}
	}
	return findings
}

func scanHashAfterSpace(src string) []finding {
	var findings []finding
	for i, line := range strings.Split(src, "\n") {
		if hashAfterSpace(line) {
			findings = append(findings, finding{i + 1, isComment})
		}
	}
	return findings
}

func hashAfterSpace(line string) bool {
	return strings.HasPrefix(line, "#") || strings.Contains(line, " #") || strings.Contains(line, "\t#")
}

func scanEnv(src string) []finding {
	var findings []finding
	for i, line := range strings.Split(src, "\n") {
		_, value, assigned := strings.Cut(line, "=")
		value = strings.TrimLeft(value, " \t")
		if assigned && !strings.HasPrefix(strings.TrimSpace(line), "#") && value != "" && strings.ContainsRune(`"'`, rune(value[0])) {
			end := closingQuote(value[1:], value[0], value[0] == '"')
			if end < 0 {
				findings = append(findings, finding{i + 1, unterminated("quote")})
				continue
			}
			line = value[1+end+1:]
		}
		if hashAfterSpace(line) {
			findings = append(findings, finding{i + 1, isComment})
		}
	}
	return findings
}

func scanHTML(src string) []finding {
	text, findings := withoutActions(src)
	for i := 0; i < len(text); {
		rest := text[i:]
		line := lineAt(text, i)
		switch {
		case strings.HasPrefix(rest, "<!--"):
			findings = append(findings, finding{line, isComment})
			end := strings.Index(rest, "-->")
			if end < 0 {
				return append(findings, finding{line, unterminated("comment")})
			}
			i += end + len("-->")
		case strings.HasPrefix(rest, "<!") && !hasPrefixFold(rest, "<!doctype"), strings.HasPrefix(rest, "<?"):
			findings = append(findings, finding{line, isComment})
			i += len("<!")
		case hasPrefixFold(rest, "<script"), hasPrefixFold(rest, "<style"):
			findings = append(findings, finding{line, "an embedded script or style sheet, which this check can't read: put it in a file"})
			i += len("<s")
		case rest[0] == '<':
			end := tagEnd(rest)
			if end < 0 {
				return append(findings, finding{line, unterminated("tag")})
			}
			i += end
		default:
			i++
		}
	}
	return findings
}

func hasPrefixFold(s, prefix string) bool {
	return len(s) >= len(prefix) && strings.EqualFold(s[:len(prefix)], prefix)
}

func tagEnd(src string) int {
	for i := 0; i < len(src); i++ {
		switch src[i] {
		case '"', '\'':
			end := closingQuote(src[i+1:], src[i], false)
			if end < 0 {
				return -1
			}
			i += 1 + end
		case '>':
			return i + 1
		}
	}
	return -1
}

func unterminated(what string) string {
	return "unterminated " + what
}
