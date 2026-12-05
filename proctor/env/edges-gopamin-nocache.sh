#!/bin/sh
# Runs gopamin like gopamin.sh, but with an empty Go module cache of its own, so
# with GOPROXY=off its `go get` can't find a module and the generation fails.
# The cache is made in the instance's folder, outside work/, and removed after.
set -eu
# shellcheck source=proctor/env/ci-sandbox.sh
. "$(dirname "$0")/ci-sandbox.sh"
home=${GOPAMIN_PROCTOR_HOME:?GOPAMIN_PROCTOR_HOME is not set; see proctor/env/up.sh}
# shellcheck source=/dev/null
. "$home/go.env"
cache=$(mktemp -d "$home/edges-modcache.XXXXXX")
trap 'chmod -R u+w "$cache" 2>/dev/null; rm -rf "$cache"' EXIT
cd "$home/work"
status=0
PATH="$GOPAMIN_GOROOT/bin:$PATH" GOTOOLCHAIN=local GOMODCACHE="$cache" \
	GOPROXY=off GOSUMDB=off GOWORK=off GOPAMIN_NO_UPDATE_CHECK=1 \
	"$home/bin/gopamin" "$@" || status=$?
exit "$status"
