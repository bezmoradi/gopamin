#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 1
version=$(sed -n 's/^const VERSION = "v\([^"]*\)"$/\1/p' internal/commands/constants.go)
if [ -z "$version" ]; then
	echo 'version: internal/commands/constants.go holds no line const VERSION = "v..."' >&2
	exit 1
fi
printf '%s\n' "$version"
