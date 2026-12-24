#!/bin/sh
cd "${1:-$(dirname -- "$0")/..}" || exit 2
export GOWORK=off GOFLAGS=-mod=readonly CGO_ENABLED=0
scratch=$(mktemp -d "${TMPDIR:-/tmp}/check-covered.XXXXXX") || exit 2
trap 'rm -rf "$scratch"' EXIT
root=$(pwd -P)
for os in linux darwin; do
	GOOS=$os go list -f '{{range .GoFiles}}{{$.Dir}}/{{.}}{{"\n"}}{{end}}' ./... || exit 2
done >"$scratch/covered"
[ -s "$scratch/covered" ] || {
	echo "check-covered: go list ./... names no file in $root"
	exit 2
}
if [ $# = 0 ]; then
	git ls-files -z --cached --others --exclude-standard -- '*.go'
else
	find . -name '*.go' -print0
fi >"$scratch/listed" || exit 2
xargs -0 sh -c 'root=$1; shift; for file; do printf "%s\n" "$root/${file#./}"; done' sh "$root" <"$scratch/listed" >"$scratch/files" || exit 2
grep -vxF -f "$scratch/covered" "$scratch/files" >"$scratch/hidden"
if [ -s "$scratch/hidden" ]; then
	echo "check-covered: go list ./... leaves these files out for Linux and macOS, so no check reads them:"
	sed 's/^/  /' "$scratch/hidden"
	echo "Rename a folder that starts with _ or ., and drop the module, vendor folder, ignore line or build constraint that hides a file."
	exit 1
fi
echo "check-covered: go list ./... names every Go file"
