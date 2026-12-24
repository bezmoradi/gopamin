#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 1
[ $# = 1 ] || {
	echo "usage: scripts/pinned-tool.sh NAME, a version that makefile.tmpl pins, such as GOLANGCI_LINT_VERSION" >&2
	exit 2
}
pin=$(sed -n "s/^$1 := //p" internal/templates/common/files/makefile.tmpl)
if [ -z "$pin" ]; then
	echo "pinned-tool: internal/templates/common/files/makefile.tmpl doesn't set $1" >&2
	exit 1
fi
printf '%s\n' "$pin"
