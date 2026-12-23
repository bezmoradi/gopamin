#!/bin/sh
set -eu
. "$(dirname "$0")/ci-sandbox.sh"
. "$(dirname "$0")/project.sh"
. "$(dirname "$0")/generate-common.sh"
no_links
sh "$(dirname "$0")/generate-gomod.sh" "$1" >/dev/null || refuse "go.mod holds more than module, go and require lines"
. "$home/go.env"
tmp=${TMPDIR:-/tmp}
cache="${tmp%/}/gopamin-proctor/gocache"
mkdir -p "$cache"
cd "$project"
PATH="$GOPAMIN_GOROOT/bin:$PATH"
export PATH GOENV=off GOTOOLCHAIN=local GOMODCACHE="$GOPAMIN_GOMODCACHE" \
	GOCACHE="$cache" GOPROXY=off GOWORK=off GOFLAGS=-mod=readonly
go vet ./...
packages=$(go list ./...)
printf '{"packages":%d}\n' "$(printf '%s\n' "$packages" | grep -c .)"
