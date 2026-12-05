#!/bin/sh
# Prints a generated project's go.mod as JSON: {"module", "go", "direct":
# {"<module>": "<version>"}, "indirect": {...}}. It takes the module, go and
# require directives, one per line or in a block; any other directive, or a
# module required twice, exits 1, naming the line.
set -eu
# shellcheck source=proctor/env/project.sh
. "$(dirname "$0")/project.sh"
# shellcheck source=proctor/env/generate-common.sh
. "$(dirname "$0")/generate-common.sh"
no_link_path go.mod
exec awk '
function fail(msg) { printf "%s:%d: %s\n", FILENAME, NR, msg >"/dev/stderr"; failed = 1; exit 1 }
function req(s,   n, f) {
	n = split(s, f, " ")
	if (n == 2) direct = direct (nd++ ? "," : "") "\"" f[1] "\":\"" f[2] "\""
	else if (n == 4 && f[3] == "//" && f[4] == "indirect") indirect = indirect (ni++ ? "," : "") "\"" f[1] "\":\"" f[2] "\""
	else fail("a requirement that is not <module> <version> [// indirect]")
	if (f[1] in seen) fail("the module " f[1] " twice")
	seen[f[1]] = 1
}
/^[ \t]*$/ { next }
block && /^\)$/ { block = 0; next }
block { sub(/^\t/, ""); req($0); next }
$1 == "module" && NF == 2 { if (module != "") fail("a second module line"); module = $2; next }
$1 == "go" && NF == 2 { if (gover != "") fail("a second go line"); gover = $2; next }
$0 == "require (" { block = 1; next }
$1 == "require" { sub(/^require /, ""); req($0); next }
{ fail("a line this reader does not take") }
END {
	if (failed) exit 1
	if (block) fail("an unterminated require block")
	if (module == "" || gover == "") fail("no module or no go line")
	printf "{\"module\":\"%s\",\"go\":\"%s\",\"direct\":{%s},\"indirect\":{%s}}\n", module, gover, direct, indirect
}
' "$project/go.mod"
