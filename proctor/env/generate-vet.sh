#!/bin/sh
# Runs go vet ./... in a generated project, offline, with the Go and the module
# cache prepare.sh chose and go.mod and go.sum read-only, so it fails when the
# generated code doesn't compile or go.sum misses a module it imports. vet
# compiles the project (cgo included, under Go's default flag allowlist) but
# runs none of it. The project must hold no symbolic link, and its go.mod only
# module, go and require lines (no replace pointing outside it, no toolchain).
# GOENV=off ignores the user's go env file; the build cache is the one folder it
# writes, $TMPDIR/gopamin-proctor/gocache, outside the repository and the module
# cache, shared by every instance as Go allows.
set -eu
# shellcheck source=proctor/env/ci-sandbox.sh
. "$(dirname "$0")/ci-sandbox.sh"
# shellcheck source=proctor/env/project.sh
. "$(dirname "$0")/project.sh"
# shellcheck source=proctor/env/generate-common.sh
. "$(dirname "$0")/generate-common.sh"
no_links
sh "$(dirname "$0")/generate-gomod.sh" "$1" >/dev/null || refuse "go.mod holds more than module, go and require lines"
# shellcheck source=/dev/null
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
