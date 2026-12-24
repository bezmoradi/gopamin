#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2
export GOWORK=off GOFLAGS=-mod=readonly
govulncheck=v1.9.0
failed=

attempt() {
	name=$1
	shift
	"$@" || failed="$failed, $name"
}

finish() {
	[ -z "$failed" ] || {
		echo "check-go: failed: ${failed#, }"
		exit 1
	}
	echo "check-go: $1"
}

formatted() {
	files=$(gofmt -l .) || return 1
	[ -z "$files" ] || {
		printf '%s\n' "$files"
		echo "check-go: gofmt would change these files; run gofmt -w ."
		return 1
	}
}

modern() {
	changes=$(go fix -diff ./...) && [ -z "$changes" ] || {
		printf '%s\n' "$changes"
		echo "check-go: go fix failed or would change the code as above; run go fix ./..."
		return 1
	}
}

build_for() {
	echo "check-go: building and vetting for $1/$2"
	(export GOOS="$1" GOARCH="$2" CGO_ENABLED=0 && go build -o /dev/null . && go vet ./...)
}

case ${1:-} in
modules)
	attempt "covered files" sh scripts/check-covered.sh
	attempt "go build" go build -o /dev/null ./...
	attempt "go vet" go vet ./...
	attempt gofmt formatted
	attempt "go mod tidy" go mod tidy -diff
	attempt "go fix" modern
	finish "every Go file is covered, it builds, and go vet, gofmt, go mod tidy and go fix find nothing"
	;;
cross)
	for os in linux darwin; do
		for arch in amd64 arm64; do
			attempt "$os/$arch" build_for "$os" "$arch"
		done
	done
	finish "it builds for every platform a release has"
	;;
vulnerabilities)
	attempt govulncheck go run "golang.org/x/vuln/cmd/govulncheck@$govulncheck" ./...
	attempt "generated projects" sh scripts/check-generated.sh vulnerabilities "$govulncheck"
	finish "govulncheck found nothing that gopamin or a generated project reaches"
	;;
*)
	echo "usage: scripts/check-go.sh modules|cross|vulnerabilities" >&2
	exit 2
	;;
esac
