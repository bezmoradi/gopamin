package main

import (
	"path"
	"strings"

	"github.com/bezmoradi/gopamin/internal/templates"
)

type scanner func(src string) []finding

const templatesFolder = "internal/templates/"

var byName = map[string]scanner{
	".dockerignore": scanIgnoreFile,
	".env":          scanEnv,
	".env.example":  scanEnv,
	".gitignore":    scanIgnoreFile,
	"CODEOWNERS":    scanHashAfterSpace,
	"Dockerfile":    scanDockerfile,
	"LICENSE":       scanProse,
	"Makefile":      scanMakefile,
	"go.mod":        scanGoMod,
	"go.sum":        scanProse,
	"shapes.txt":    scanHashAfterSpace,
}

var byExtension = map[string]scanner{
	".css":     scanCSS,
	".go":      scanGo,
	".graphql": scanGraphQL,
	".html":    scanHTML,
	".json":    scanJSON,
	".jsonc":   scanJSON,
	".md":      scanProse,
	".proto":   scanProto,
	".sh":      scanShell,
	".sql":     scanSQL,
	".toml":    scanTOML,
	".yaml":    scanYAML,
	".yml":     scanYAML,
}

func scannerFor(file, content string) scanner {
	if path.Ext(file) == ".tmpl" {
		return templateScanner(file)
	}
	if scan := plainScanner(file); scan != nil {
		return scan
	}
	if path.Ext(file) == "" && isShellScript(content) {
		return scanShell
	}
	return nil
}

func plainScanner(file string) scanner {
	if scan, ok := byName[path.Base(file)]; ok {
		return scan
	}
	return byExtension[path.Ext(file)]
}

func templateScanner(file string) scanner {
	source, ok := strings.CutPrefix(file, templatesFolder)
	if !ok {
		return nil
	}
	output, verbatim, ok := templates.Output(source)
	if !ok {
		return nil
	}
	if verbatim {
		return scanGeneratorOutput
	}
	scan := plainScanner(output)
	if scan == nil {
		return nil
	}
	return func(src string) []finding {
		text, findings := withoutActions(src)
		return append(findings, scan(text)...)
	}
}

func scanProse(string) []finding {
	return nil
}

func scanGeneratorOutput(src string) []finding {
	first, _, _ := strings.Cut(src, "\n")
	if strings.HasPrefix(first, "// Code generated ") && strings.HasSuffix(first, " DO NOT EDIT.") {
		return nil
	}
	return []finding{{1, "registered as generator output, but has no \"Code generated\" header"}}
}
