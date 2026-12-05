#!/bin/sh
# Prints a generated project's Makefile as JSON: {"targets": [...], "variables":
# {"<NAME>": "<value>"}}, targets in file order, repeats kept, so a target the
# concatenated templates define twice shows twice. Variables are the NAME := and
# NAME ?= lines; recipe lines, comments and conditionals are skipped.
set -eu
# shellcheck source=proctor/env/project.sh
. "$(dirname "$0")/project.sh"
# shellcheck source=proctor/env/generate-common.sh
. "$(dirname "$0")/generate-common.sh"
no_link_path Makefile
exec awk '
function esc(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
/^\t/ || /^[ \t]*(#|$)/ { next }
/^[A-Za-z0-9_]+ *[:?]?= / {
	name = $1
	value = $0
	sub(/^[A-Za-z0-9_]+ *[:?]?= */, "", value)
	vars = vars (nv++ ? "," : "") "\"" name "\":\"" esc(value) "\""
	next
}
/^[A-Za-z0-9_.-]+:/ {
	target = substr($0, 1, index($0, ":") - 1)
	targets = targets (nt++ ? "," : "") "\"" target "\""
}
END { printf "{\"targets\":[%s],\"variables\":{%s}}\n", targets, vars }
' "$project/Makefile"
