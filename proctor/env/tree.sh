#!/bin/sh
# Prints one generated project as JSON: whether it exists, whether it has a .git
# folder, and every entry below it outside .git but folders, as
# {"<path>": "file"}, or "symlink" for a symbolic link and "other" for anything
# else. It runs on the trusted host and follows no symbolic link: it refuses
# (exit 2) a project folder that is one, and a name holding a newline, which
# could forge an entry.
set -eu
# shellcheck source=proctor/env/project.sh
. "$(dirname "$0")/project.sh"
# shellcheck source=proctor/env/generate-common.sh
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
