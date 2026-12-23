package main

import (
	"regexp"
	"strings"
)

var (
	runInstruction    = regexp.MustCompile(`(?i)^\s*(ONBUILD\s+)?RUN\s`)
	dockerfileHeredoc = regexp.MustCompile(`<<-?\s*["']?\w`)
)

func scanMakefile(src string) []finding {
	var findings []finding
	lines := strings.Split(src, "\n")
	for i := 0; i < len(lines); {
		first := i
		for i < len(lines)-1 && endsWithBackslash(lines[i]) {
			i++
		}
		i++
		logical := strings.Join(lines[first:i], "\n")
		if recipe, ok := strings.CutPrefix(logical, "\t"); ok {
			for _, f := range scanShell(shellOfRecipe(recipe)) {
				findings = append(findings, finding{first + f.line, f.problem + " in a recipe"})
			}
			continue
		}
		if at := makeComment(logical); at >= 0 {
			findings = append(findings, finding{first + lineAt(logical, at), isComment})
		}
	}
	return findings
}

func endsWithBackslash(line string) bool {
	return (len(line)-len(strings.TrimRight(line, `\`)))%2 == 1
}

func shellOfRecipe(recipe string) string {
	return strings.ReplaceAll(strings.TrimLeft(recipe, "@+- \t"), "$$", "x$")
}

func makeComment(line string) int {
	depth := 0
	for i := 0; i < len(line); i++ {
		switch line[i] {
		case '\\':
			i++
		case '$':
			if i+1 < len(line) && strings.IndexByte("({", line[i+1]) >= 0 {
				depth++
			}
			i++
		case '(', '{':
			if depth > 0 {
				depth++
			}
		case ')', '}':
			depth = max(0, depth-1)
		case '#':
			if depth == 0 {
				return i
			}
		}
	}
	return -1
}

func scanDockerfile(src string) []finding {
	var findings []finding
	lines := strings.Split(src, "\n")
	for i := 0; i < len(lines); {
		first := i
		var instruction []string
		for continues := true; continues && i < len(lines); i++ {
			line := lines[i]
			trimmed := strings.TrimSpace(line)
			if strings.HasPrefix(trimmed, "#") {
				findings = append(findings, finding{i + 1, isComment})
			}
			if trimmed == "" || strings.HasPrefix(trimmed, "#") {
				instruction = append(instruction, `\`)
				continues = len(instruction) > 1
				continue
			}
			instruction = append(instruction, line)
			continues = endsWithBackslash(strings.TrimRight(line, blanks))
		}
		text := strings.Join(instruction, "\n")
		if dockerfileHeredoc.MatchString(text) {
			findings = append(findings, finding{first + 1, "a here-document, which this check can't read in a Dockerfile"})
			continue
		}
		if runInstruction.MatchString(text) {
			for _, f := range scanShell(text) {
				findings = append(findings, finding{first + f.line, f.problem + " in a RUN instruction"})
			}
		}
	}
	return findings
}
