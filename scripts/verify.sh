#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2
[ $# = 0 ] || {
	echo "usage: scripts/verify.sh" >&2
	exit 2
}
head=$(git rev-parse HEAD) && changes=$(git status --porcelain --untracked-files=all) || exit 2
scratch=$(mktemp -d "${TMPDIR:-/tmp}/verify.XXXXXX") || exit 2
trap 'rm -rf "$scratch"' EXIT
trap 'echo "verify: interrupted"; exit 1' HUP INT TERM
sh scripts/tree-state.sh >"$scratch/before" || exit 2
: >"$scratch/results"
passed=0 failed=0 missed=0

record() {
	printf '%s\n' "$1" | tee -a "$scratch/results"
}

not_run() {
	missed=$((missed + 1))
	record "NOT RUN  $1: $2. Repeat: $3"
}

check() {
	began=$(date +%s)
	if sh -c "$2" >"$scratch/output" 2>&1 </dev/null; then
		passed=$((passed + 1))
		record "PASS     $1 ($(($(date +%s) - began))s)"
	else
		failed=$((failed + 1))
		cat "$scratch/output"
		record "FAIL     $1 ($(($(date +%s) - began))s). Repeat: ${3:-$2}"
	fi
}

unless() {
	if [ -n "$1" ]; then
		not_run "$2" "$1" "$3"
	else
		check "$2" "$3"
	fi
}

no_docker=
docker info >/dev/null 2>&1 || no_docker="Docker isn't running"
uncommitted=
[ -z "$changes" ] || uncommitted="the checkout has uncommitted changes, and this check reads commits"
series=$(sed -n 's/^  PROCTOR_SERIES: "\(.*\)"$/\1/p' .github/workflows/proctor.yml)
no_proctor="Proctor $series isn't on PATH"
if installed=$(proctor version 2>/dev/null); then
	case $installed in
	"$series".*) no_proctor= ;;
	*) no_proctor="PATH has Proctor $installed, not $series" ;;
	esac
fi

echo "verify: checking $head${changes:+, with uncommitted changes}"
check "No test files or testdata" "sh scripts/lint.sh tests"
check "No measured claims" "sh scripts/lint.sh measured"
check "Files" "sh scripts/check-files.sh"
check "Spelling" "sh scripts/lint.sh spelling"
unless "$no_docker" "actionlint" "sh scripts/lint.sh actionlint"
unless "$no_docker" "zizmor" "sh scripts/lint.sh zizmor"
unless "$no_docker" "Shell" "sh scripts/lint.sh shell"
unless "$no_docker" "Markdown" "sh scripts/lint.sh markdown"
unless "$no_docker" "Links" "sh scripts/lint.sh links"
unless "$uncommitted" "Secrets in the whole history" "sh scripts/lint.sh secrets"
check "No comments" "go run ./internal/nocomments"
check "Required checks" "go run ./scripts/checkrequired"
unless "$no_docker" "Generated CI" "sh scripts/lint.sh generated-ci"
check "Go: modules" "sh scripts/check-go.sh modules"
check "Go: lint" "sh scripts/lint.sh go"
check "Architecture" "sh scripts/check-arch.sh"
check "Build (ubuntu-24.04)" "sh scripts/check-build.sh"
check "Cross-builds" "sh scripts/check-go.sh cross"
unless "$uncommitted" "Release archives" "sh scripts/rehearse-release.sh"
check "Vulnerabilities" "sh scripts/check-go.sh vulnerabilities"
check "Generated projects" "sh scripts/check-generated.sh"
unless "$no_proctor" "Proctor" "sh proctor/env/run.sh"
check "The checkout is as it was" "sh scripts/tree-state.sh | diff '$scratch/before' -" "sh scripts/verify.sh"

echo
echo "verify: $passed passed, $failed failed, $missed not run"
cat "$scratch/results"
echo "Only GitHub can run: the Claude review, Linked issue, Workflow guard, Breaking label, Proctor's authoritative approval, reuse, build, verify and verdict, and a release's attestations."
if [ "$failed" -gt 0 ] || [ "$missed" -gt 0 ]; then
	echo "verify: not everything passed"
	exit 1
fi
echo "verify: everything passed"
