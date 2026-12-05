#!/bin/sh
# Prints the entries of the instance's work folder as {"entries": [...]}.
set -eu
home=${GOPAMIN_PROCTOR_HOME:?GOPAMIN_PROCTOR_HOME is not set; see proctor/env/up.sh}
cd "$home/work"
find . -mindepth 1 -maxdepth 1 | sed 's|^\./||' | LC_ALL=C sort |
	awk '
		BEGIN { printf "{\"entries\":[" }
		{ gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); printf "%s\"%s\"", (NR > 1 ? "," : ""), $0 }
		END { print "]}" }'
