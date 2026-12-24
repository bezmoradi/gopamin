#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2
export GOWORK=off GOFLAGS=-mod=readonly
version=$(sh scripts/pinned-tool.sh GO_ARCH_LINT_VERSION) || exit 2
scratch=$(mktemp -d "${TMPDIR:-/tmp}/check-arch.XXXXXX") || exit 2
trap 'rm -rf "$scratch"' EXIT
failed=

complain() {
	echo "check-arch: $1"
	failed=1
}

lint() {
	go run "github.com/fe3dback/go-arch-lint@$version" "$@" --output-color=false
}

lint check >"$scratch/check" 2>&1 || complain "go-arch-lint found an import that .go-arch-lint.yml doesn't allow, or couldn't run"
cat "$scratch/check"
for linter in 'Base: component imports' 'Advanced: vendor imports'; do
	grep -Eq "^[[:space:]]*On \| $linter" "$scratch/check" || complain "go-arch-lint's linter '$linter' is off, so this check can't pass"
done

module=$(go list -m) && go list ./... >"$scratch/packages" || exit 2
lint mapping --scheme list >"$scratch/mapping" 2>&1 || {
	cat "$scratch/mapping"
	complain "go-arch-lint couldn't list the packages of each component"
}
while IFS= read -r package; do
	folder=${package#"$module"}
	awk -v folder="${folder:-/}" '$NF == folder { found = 1 } END { exit !found }' "$scratch/mapping" ||
		complain "$package belongs to no component of .go-arch-lint.yml, so no rule covers it"
done <"$scratch/packages"

[ -z "$failed" ] || exit 1
echo "check-arch: every package belongs to a component and imports only what .go-arch-lint.yml allows"
