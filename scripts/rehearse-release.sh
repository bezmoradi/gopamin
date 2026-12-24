#!/bin/sh
set -e
cd "$(dirname -- "$0")/.."
scratch=$(mktemp -d "${TMPDIR:-/tmp}/rehearse-release.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
version=$(sh scripts/version.sh)
scripts/release.sh "$version" "$scratch/dist"
scripts/check-release.sh "$version" "$scratch/dist"
