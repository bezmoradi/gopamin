#!/bin/sh
# Runs once before the instances start, with the network on: builds gopamin from
# this checkout and makes sure the shared Go module cache holds every module the
# shapes in shapes.txt need, so the scenarios can generate projects with GOPROXY=off.
# In CI (GOPAMIN_CI_SUBJECT set) the build job did this with ci-build.sh.
set -eu
if [ -n "${GOPAMIN_CI_SUBJECT:-}" ]; then
	echo "prepare: CI; the build job's gopamin and module cache are in $GOPAMIN_CI_SUBJECT"
	exit 0
fi
# shellcheck source=proctor/env/common.sh
. proctor/env/common.sh

goroot=$(GOFLAGS='' go env GOROOT)
go="$goroot/bin/go"
want=$(sed -n 's/^go \([0-9.]*\)$/go\1/p' go.mod)
have=$(GOTOOLCHAIN=local "$go" env GOVERSION)
if [ "$have" != "$want" ]; then
	echo "prepare: go.mod asks for $want but go resolved $have ($goroot)" >&2
	exit 1
fi

mkdir -p "$shared/bin" "$modcache"
GOTOOLCHAIN=local "$go" build -trimpath -o "$shared/bin/gopamin.$$" .
mv -f "$shared/bin/gopamin.$$" "$shared/bin/gopamin"
printf 'GOPAMIN_GOROOT=%s\nGOPAMIN_GOMODCACHE=%s\n' "$goroot" "$modcache" >"$shared/go.env"
echo "prepare: built $("$shared/bin/gopamin" version) with $have into $shared/bin"

stamp=$( (printf '%s\n' "$goroot" "$modcache"; find internal go.mod go.sum proctor/env/prepare.sh proctor/env/shapes.txt proctor/env/shape.sh -type f | LC_ALL=C sort | xargs cat) | cksum)
if [ -d "$modcache/cache/download" ] && [ -f "$shared/warm.stamp" ] && [ "$(cat "$shared/warm.stamp")" = "$stamp" ]; then
	echo "prepare: module cache already holds every shape in shapes.txt"
	exit 0
fi

rm -f "$shared/warm.stamp"
warm="$shared/warm"
rm -rf "$warm"
mkdir -p "$warm"
grep -v '^[[:space:]]*\(#\|$\)' proctor/env/shapes.txt | awk '{ print NR " " $0 }' >"$warm/all"

generate() {
	xargs -P 8 -L 1 sh proctor/env/shape.sh "$shared" "$warm/$1" "$1" <"$2" | LC_ALL=C sort -n >"$warm/$1.results" || true
	grep -v ' ok$' "$warm/$1.results" | sed 's/ failed, see .*//' >"$warm/$1.failed" || true
}

generate offline "$warm/all"
if [ -s "$warm/offline.failed" ]; then
	echo "prepare: $(wc -l <"$warm/offline.failed" | tr -d ' ') shape(s) do not generate offline; generating them with the network on"
	mv "$warm/offline.failed" "$warm/missing"
	generate online "$warm/missing"
	generate offline "$warm/missing"
	for mode in online offline; do
		if [ -s "$warm/$mode.failed" ]; then
			echo "prepare: $mode generation failed for these shapes (logs in $warm/$mode):" >&2
			grep -v ' ok$' "$warm/$mode.results" >&2
			exit 1
		fi
	done
fi
echo "prepare: every one of the $(wc -l <"$warm/all" | tr -d ' ') shapes in shapes.txt generates offline"
rm -rf "$warm"
printf '%s\n' "$stamp" >"$shared/warm.stamp"
