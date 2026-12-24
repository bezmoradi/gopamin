#!/bin/sh
set -e
cd "$(dirname -- "$0")/.."
scratch=$(mktemp -d "${TMPDIR:-/tmp}/check-build.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
sh scripts/tree-state.sh >"$scratch/before"
go build -o "$scratch/gopamin" .
want="Gopamin CLI Version: v$(sh scripts/version.sh)"
got=$("$scratch/gopamin" version)
if [ "$got" != "$want" ]; then
	echo "check-build: gopamin version prints '$got', not '$want'"
	exit 1
fi
sh scripts/tree-state.sh >"$scratch/after"
if ! diff "$scratch/before" "$scratch/after"; then
	echo "check-build: the build changed the checkout as above"
	exit 1
fi
echo "check-build: $got, built on $(uname -sm); the checkout is as it was"
