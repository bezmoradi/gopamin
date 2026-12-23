#!/bin/sh
set -eu
. "$(dirname "$0")/project.sh"
. "$(dirname "$0")/generate-common.sh"
[ ! -L "$project" ] || refuse "the project folder is a symbolic link: $project"
if [ ! -d "$project" ]; then
	printf '{"exists":false,"git":false,"files":{}}\n'
	exit 0
fi
git=false
[ -d "$project/.git" ] && [ ! -L "$project/.git" ] && git=true
cd "$project"
nl='
'
[ -z "$(find . -name "*$nl*" -print | head -n 1)" ] || refuse "a name with a newline in $project"
find . -path ./.git -type d -prune -o -type l -exec printf 'symlink %s\n' {} + \
	-o -type f -exec printf 'file %s\n' {} + -o ! -type d -exec printf 'other %s\n' {} + |
	sed 's| \./| |' | LC_ALL=C sort -k 2 |
	awk -v git="$git" '
		BEGIN { printf "{\"exists\":true,\"git\":%s,\"files\":{", git }
		{
			i = index($0, " "); kind = substr($0, 1, i - 1); path = substr($0, i + 1)
			gsub(/\\/, "\\\\", path); gsub(/"/, "\\\"", path)
			printf "%s\"%s\":\"%s\"", (NR > 1 ? "," : ""), path, kind
		}
		END { print "}}" }'
