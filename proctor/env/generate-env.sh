#!/bin/sh
# Prints a generated project's .env as JSON, {"<NAME>": "<value>"}, in file order.
# Blank lines and # comments are skipped; any other line must be NAME=value with
# NAME in [A-Z_][A-Z0-9_]*, and a name given twice exits 1, naming the line.
set -eu
# shellcheck source=proctor/env/project.sh
. "$(dirname "$0")/project.sh"
# shellcheck source=proctor/env/generate-common.sh
. "$(dirname "$0")/generate-common.sh"
no_link_path .env
exec awk '
function fail(msg) { printf "%s:%d: %s\n", FILENAME, NR, msg >"/dev/stderr"; failed = 1; exit 1 }
/^[ \t]*(#|$)/ { next }
{
	if ($0 !~ /^[A-Z_][A-Z0-9_]*=/) fail("a line that is not NAME=value")
	name = substr($0, 1, index($0, "=") - 1)
	value = substr($0, index($0, "=") + 1)
	if (name in seen) fail("the name " name " twice")
	seen[name] = 1
	gsub(/\\/, "\\\\", value)
	gsub(/"/, "\\\"", value)
	out = out (n++ ? "," : "") "\"" name "\":\"" value "\""
}
END { if (failed) exit 1; print "{" out "}" }
' "$project/.env"
