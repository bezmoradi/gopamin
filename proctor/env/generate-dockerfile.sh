#!/bin/sh
# Prints a generated project's Dockerfile as JSON: {"syntax": "<the # syntax=
# directive, or empty>", "instructions": ["FROM ...", ...]}, each instruction on
# one line with its \ continuations joined by one space, comments and blank
# lines left out.
set -eu
# shellcheck source=proctor/env/project.sh
. "$(dirname "$0")/project.sh"
# shellcheck source=proctor/env/generate-common.sh
. "$(dirname "$0")/generate-common.sh"
no_link_path Dockerfile
exec awk '
function esc(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
NR == 1 && /^# syntax=/ { syntax = substr($0, 10); next }
/^[ \t]*(#|$)/ { next }
{
	line = $0
	sub(/^[ \t]+/, "", line)
	more = sub(/[ \t]*\\$/, "", line)
	cur = cur (cur == "" ? "" : " ") line
	if (!more) { out = out (n++ ? "," : "") "\"" esc(cur) "\""; cur = "" }
}
END {
	if (cur != "") { printf "%s: a continuation at the end of the file\n", FILENAME >"/dev/stderr"; exit 1 }
	printf "{\"syntax\":\"%s\",\"instructions\":[%s]}\n", esc(syntax), out
}
' "$project/Dockerfile"
