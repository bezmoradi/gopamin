#!/bin/sh
set -e
cd "$(dirname -- "$0")/.."
objects=$(git rev-parse --path-format=absolute --git-path objects)
scratch=$(mktemp -d "${TMPDIR:-/tmp}/tree-state.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
mkdir "$scratch/objects"
export GIT_INDEX_FILE="$scratch/index" GIT_OBJECT_DIRECTORY="$scratch/objects" GIT_ALTERNATE_OBJECT_DIRECTORIES="$objects"
git read-tree HEAD
git add --all
git diff --cached --name-status HEAD
git write-tree
