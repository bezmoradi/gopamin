#!/bin/sh
set -eu
. "$(dirname "$0")/project.sh"
. "$(dirname "$0")/generate-common.sh"
no_links
. "$home/go.env"
cd "$project"
count=$(find . -path ./.git -prune -o -name '*.go' -type f -print | wc -l | tr -d ' ')
"$GOPAMIN_GOROOT/bin/gofmt" -l . | LC_ALL=C sort |
	awk -v count="$count" '
		BEGIN { printf "{\"go_files\":%d,\"unformatted\":[", count }
		{ gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); printf "%s\"%s\"", (NR > 1 ? "," : ""), $0 }
		END { print "]}" }'
