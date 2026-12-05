#!/bin/sh
# Runs gofmt -l over a generated project with the gofmt of the Go that prepare.sh
# chose, outside the repository, and prints {"go_files": <count>, "unformatted":
# [<path>, ...]}, so a project with no Go files can't pass as formatted.
set -eu
# shellcheck source=proctor/env/project.sh
. "$(dirname "$0")/project.sh"
# shellcheck source=proctor/env/generate-common.sh
. "$(dirname "$0")/generate-common.sh"
no_links
# shellcheck source=/dev/null
. "$home/go.env"
cd "$project"
count=$(find . -path ./.git -prune -o -name '*.go' -type f -print | wc -l | tr -d ' ')
"$GOPAMIN_GOROOT/bin/gofmt" -l . | LC_ALL=C sort |
	awk -v count="$count" '
		BEGIN { printf "{\"go_files\":%d,\"unformatted\":[", count }
		{ gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); printf "%s\"%s\"", (NR > 1 ? "," : ""), $0 }
		END { print "]}" }'
