#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
fail() {
	echo "rehearse: $*" >&2
	exit 3
}
[ "$(uname -s)" = Linux ] || fail "the pipeline's sandbox holds this machine's Go and gopamin, so it needs Linux; push, or run this on a Linux machine"
for tool in proctor docker; do
	command -v "$tool" >/dev/null || fail "$tool is not on PATH"
done
[ -z "$(git status --porcelain)" ] || fail "the pipeline tests a commit; commit your changes first"
SANDBOX_BASE_IMAGE=$(sed -n 's/^  SANDBOX_BASE_IMAGE: //p' .github/workflows/proctor.yml)
[ -n "$SANDBOX_BASE_IMAGE" ] || fail "proctor.yml names no SANDBOX_BASE_IMAGE"
base=$(git merge-base origin/main HEAD) || fail "git finds no commit shared with origin/main; run git fetch origin"
goroot=$(GOFLAGS='' go env GOROOT)
PATH="$goroot/bin:$PATH"
tmp=${TMPDIR:-/tmp}
scratch=$(mktemp -d "${tmp%/}/gopamin-rehearse.XXXXXX")
trap 'chmod -R u+w "$scratch"; rm -rf "$scratch"' EXIT
trap 'exit 1' HUP INT TERM
export PATH SANDBOX_BASE_IMAGE

mkdir "$scratch/build" "$scratch/subject"
TMPDIR="$scratch/build" sh proctor/env/ci-build.sh "$scratch/subject.tar"
chmod -R u+w "$scratch/build"
rm -rf "$scratch/build"
tar -xf "$scratch/subject.tar" -C "$scratch/subject"
rm -f "$scratch/subject.tar"
proctor run --authoritative --rehearse --config proctor/proctor.yaml --base "$base" \
	--environment-var "GOPAMIN_CI_SUBJECT=$scratch/subject" --environment-var SANDBOX_BASE_IMAGE "$@"
