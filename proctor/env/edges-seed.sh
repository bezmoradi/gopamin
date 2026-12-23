#!/bin/sh
set -eu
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
