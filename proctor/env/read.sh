#!/bin/sh
# Prints one file of a generated project: read.sh <project> <path below it>.
# It runs on the trusted host, so it refuses (exit 2) a path any part of which,
# the project folder included, is a symbolic link, or that isn't a regular file.
set -eu
# shellcheck source=proctor/env/project.sh
. "$(dirname "$0")/project.sh"
# shellcheck source=proctor/env/generate-common.sh
. "$(dirname "$0")/generate-common.sh"
case ${2:-} in
'' | /* | .. | ../* | */.. | */../*)
	echo "not a path inside the project: '${2:-}'" >&2
	exit 2
	;;
esac
no_link_path "$2"
exec cat "$project/$2"
