#!/bin/sh
# Puts something in the instance's work folder where gopamin would write a project:
#   edges-seed.sh <name> dir|file|symlink|dirlink|repo
# dir: a folder holding keep.txt and sub/note.txt; file: a file holding one line;
# symlink: a symbolic link to missing-target, which doesn't exist; dirlink: a
# symbolic link to a new empty folder, <name>-target; repo: a folder
# holding only a new git repository whose user.name is "Edge <name>". Refuses a name
# that is already taken, so a seed can't pass over leftovers.
set -eu
# shellcheck source=proctor/env/project.sh
. "$(dirname "$0")/project.sh"
if [ -e "$project" ] || [ -L "$project" ]; then
	echo "edges-seed: '$1' already exists" >&2
	exit 1
fi
case ${2:-} in
dir)
	mkdir -p "$project/sub"
	printf 'seeded by edges-seed.sh\n' >"$project/keep.txt"
	printf 'seeded below\n' >"$project/sub/note.txt"
	;;
file) printf 'a file, not a folder\n' >"$project" ;;
symlink) ln -s missing-target "$project" ;;
dirlink)
	mkdir "$project-target"
	ln -s "$1-target" "$project"
	;;
repo)
	git init -q "$project"
	git -C "$project" config user.name "Edge $1"
	;;
*)
	echo "edges-seed: not a kind: '${2:-}' (dir, file, symlink, dirlink or repo)" >&2
	exit 2
	;;
esac
echo "seeded $2 $1"
