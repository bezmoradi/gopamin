#!/bin/sh
# Prints what one name in the instance's work folder is, as JSON:
# {"type": "none"|"dir"|"file"|"symlink"|"other", "text": <a file's text>,
# "link": <a symbolic link's target>}; "text" and "link" are "" otherwise.
# A symbolic link is reported as a link, never followed.
set -eu
# shellcheck source=proctor/env/project.sh
. "$(dirname "$0")/project.sh"
type=none text='' link=''
if [ -L "$project" ]; then
	type="symlink"
	link=$(readlink "$project")
elif [ -d "$project" ]; then
	type="dir"
elif [ -f "$project" ]; then
	type="file"
	text=$(cat "$project"; printf x)
	text=${text%x}
elif [ -e "$project" ]; then
	type="other"
fi
printf '%s\n%s\n%sx' "$type" "$link" "$text" | awk '
	function esc(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); gsub(/\t/, "\\t", s); return s }
	NR == 1 { type = $0; next }
	NR == 2 { link = esc($0); next }
	{ text = text (n++ ? "\\n" : "") esc($0) }
	END { sub(/x$/, "", text); printf "{\"type\":\"%s\",\"link\":\"%s\",\"text\":\"%s\"}\n", type, link, text }'
