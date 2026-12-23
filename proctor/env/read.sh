#!/bin/sh
set -eu
. "$(dirname "$0")/project.sh"
. "$(dirname "$0")/generate-common.sh"
case ${2:-} in
'' | /* | .. | ../* | */.. | */../*)
	echo "not a path inside the project: '${2:-}'" >&2
	exit 2
	;;
esac
no_link_path "$2"
exec cat "$project/$2"
