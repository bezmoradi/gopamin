#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2
actionlint=docker.io/rhysd/actionlint:1.7.12@sha256:b1934ee5f1c509618f2508e6eb47ee0d3520686341fec936f3b79331f9315667
lychee=docker.io/lycheeverse/lychee:0.24.2@sha256:e2d19e57cf6ab037026f20b8e449a1f30d9d7f81eef4194763aab2eab20bd28d
markdownlint=docker.io/davidanson/markdownlint-cli2:v0.24.2@sha256:c768e94d8bb161c449bde28f60656929ca1f02c3010a405f65c9cac71563a889
shellcheck=docker.io/koalaman/shellcheck:v0.12.0@sha256:58f379f5dc85dd049c9795f66706745f7cf9c8638f5149f4a5b87c0d42de4149
zizmor=ghcr.io/zizmorcore/zizmor:1.33.1@sha256:ecd3ffe6158de1322e05a044ed43749bee12b1dccb7e1a7859bc6ac4b2a1c516
gitleaks=8.30.1
typos=1.52.0
root=$(pwd)
scratch=$(mktemp -d "${TMPDIR:-/tmp}/lint.XXXXXX") || exit 2
trap 'rm -rf "$scratch"' EXIT
trap 'exit 1' HUP INT TERM

stop() {
	echo "lint: $1"
	exit "${2:-1}"
}

list_files() {
	git ls-files -z --cached --others --exclude-standard -- "$@" >"$scratch/files" || stop "git can't list the files" 2
	[ -s "$scratch/files" ] || stop "git lists no file for: $*" 2
}

in_container() {
	folder=$1
	shift
	docker run --rm --network none --volume "$folder:/src:ro" --workdir /src "$@"
}

on_files() {
	image=$1
	shift
	xargs -0 docker run --rm --network none --volume "$root:/src:ro" --workdir /src "$image" "$@" <"$scratch/files"
}

platform_of() {
	case $(uname -sm) in
	"Linux x86_64") echo "$1" ;;
	"Linux aarch64") echo "$2" ;;
	"Darwin x86_64") echo "$3" ;;
	"Darwin arm64") echo "$4" ;;
	*) return 1 ;;
	esac
}

download() {
	url=$1 want=$2 member=$3
	curl -fsSL --retry 3 --output "$scratch/archive" "$url" || stop "can't download $url" 2
	if command -v sha256sum >/dev/null; then
		have=$(sha256sum <"$scratch/archive")
	else
		have=$(shasum -a 256 <"$scratch/archive")
	fi
	[ "${have%% *}" = "$want" ] || stop "$url has the SHA-256 ${have%% *}, not $want" 2
	tar -xzf "$scratch/archive" -C "$scratch" "$member" || stop "$url holds no $member" 2
}

lint_go() {
	version=$(sh scripts/pinned-tool.sh GOLANGCI_LINT_VERSION) || exit 2
	GOBIN=$scratch GOWORK=off go install "github.com/golangci/golangci-lint/v2/cmd/golangci-lint@$version" || stop "can't build golangci-lint $version" 2
	failed=
	for os in linux darwin; do
		echo "lint: golangci-lint $version for $os"
		GOOS=$os CGO_ENABLED=0 GOWORK=off "$scratch/golangci-lint" run --config .golangci.yml ./... || failed="$failed $os"
	done
	[ -z "$failed" ] || stop "golangci-lint failed for:$failed"
}

lint_generated_ci() {
	go build -o "$scratch/gopamin" . || stop "can't build gopamin" 2
	(cd "$scratch" && GOPAMIN_NO_UPDATE_CHECK=1 ./gopamin new -n generated -t hello-world -c github) || stop "can't generate a project with -c github" 2
	chmod -R a+rX "$scratch"
	failed=
	in_container "$scratch/generated" "$actionlint" -config-file /dev/null || failed="$failed actionlint"
	in_container "$scratch/generated" "$zizmor" --no-config --collect all --offline --strict-collection --no-progress --color never .github || failed="$failed zizmor"
	[ -z "$failed" ] || stop "the workflow that gopamin new -c github writes failed:$failed"
}

lint_secrets() {
	[ "$(git rev-parse --is-shallow-repository)" = false ] || stop "this clone lacks part of the history; run git fetch --unshallow" 2
	asset=$(platform_of linux_x64 linux_arm64 darwin_x64 darwin_arm64) &&
		sum=$(platform_of \
			551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb \
			e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080 \
			dfe101a4db2255fc85120ac7f3d25e4342c3c20cf749f2c20a18081af1952709 \
			b40ab0ae55c505963e365f271a8d3846efbc170aa17f2607f13df610a9aeb6a5) || stop "no gitleaks is pinned for $(uname -sm)" 2
	download "https://github.com/gitleaks/gitleaks/releases/download/v$gitleaks/gitleaks_${gitleaks}_$asset.tar.gz" "$sum" gitleaks
	range="--full-history --text -m --diff-filter=d HEAD"
	git log -p $range >"$scratch/commits" || stop "git can't read the history" 2
	"$scratch/gitleaks" git --config .gitleaks.toml --gitleaks-ignore-path "$scratch/no-ignore-file" --log-opts="$range" --ignore-gitleaks-allow --redact --no-banner --no-color --verbose "$(git rev-parse --absolute-git-dir)" >"$scratch/leaks" 2>&1
	result=$?
	cat "$scratch/leaks"
	[ "$result" -eq 0 ] || stop "gitleaks found a secret or couldn't run"
	grep -q '[1-9][0-9]* commits scanned' "$scratch/leaks" || stop "gitleaks scanned no commit" 2
}

lint_spelling() {
	asset=$(platform_of x86_64-unknown-linux-musl aarch64-unknown-linux-musl x86_64-apple-darwin aarch64-apple-darwin) &&
		sum=$(platform_of \
			6155d4114f9a0f5b8f6d4fda96266c9d5f6add71df80da7f684ee5e72eb14588 \
			63b7d4478d467a61fe47cdb3162f720c6797856e61a04f7e125d1cdc282488b8 \
			8de057f425909b02c0184892539755d70ecc3244c4b214ae9382cedd691127e0 \
			90724dd2905cb1ce033343c71ed60e52fe898674f882803e3110cd228e09e1c5) || stop "no typos is pinned for $(uname -sm)" 2
	download "https://github.com/crate-ci/typos/releases/download/v$typos/typos-v$typos-$asset.tar.gz" "$sum" ./typos
	list_files
	xargs -0 "$scratch/typos" --isolated --config .typos.toml --force-exclude <"$scratch/files"
}

lint_markdown() {
	list_files '*.md'
	mkdir "$scratch/pages" &&
		tar -cf "$scratch/pages.tar" --null -T "$scratch/files" .markdownlint-cli2.jsonc &&
		tar -xf "$scratch/pages.tar" -C "$scratch/pages" &&
		chmod -R a+rX "$scratch" || stop "can't copy the pages" 2
	xargs -0 docker run --rm --network none --volume "$scratch/pages:/src:ro" --workdir /src "$markdownlint" <"$scratch/files"
}

lint_measured() {
	list_files 'proctor/specs/*'
	xargs -0 awk '/\$\.(duration_ms|cpu_user_ms|cpu_system_ms|max_rss_kib)/ { print FILENAME ":" FNR ": " $0; found = 1 } END { exit found }' <"$scratch/files" || stop "a specification claims a time, CPU or memory figure, which measures the machine too; have the command's script reach a verdict that a slow machine can't change, as proctor/env/edges-update-check.sh does"
}

lint_tests() {
	find . \( -path ./.git -o -path ./.worktrees \) -prune -o \( -name '*_test.go' -o -name '*_test.tmpl' -o -name testdata \) -print >"$scratch/tests" || stop "can't search the checkout" 2
	[ ! -s "$scratch/tests" ] || {
		cat "$scratch/tests"
		stop "gopamin and the projects it generates have no unit tests (AGENTS.md, Testing)"
	}
}

case ${1:-} in
actionlint)
	in_container "$root" "$actionlint" -config-file /dev/null
	;;
generated-ci)
	lint_generated_ci
	;;
go)
	lint_go
	;;
links)
	list_files '*.md'
	xargs -0 sh -c 'for page; do printf "/src/%s\0" "$page"; done' sh <"$scratch/files" >"$scratch/pages"
	xargs -0 docker run --rm --network none --volume "$root:/src:ro" --workdir / "$lychee" --config /dev/null --offline --include-fragments --no-progress <"$scratch/pages"
	;;
markdown)
	lint_markdown
	;;
measured)
	lint_measured
	;;
secrets)
	lint_secrets
	;;
shell)
	list_files '*.sh' '.githooks/*'
	on_files "$shellcheck" --norc -x -P SCRIPTDIR -S warning
	;;
spelling)
	lint_spelling
	;;
tests)
	lint_tests
	;;
zizmor)
	docker run --rm --env GH_TOKEN --volume "$root:/src:ro" --workdir /src "$zizmor" --config .github/zizmor.yml --collect all --strict-collection --no-progress --color never .github
	;;
*)
	stop "usage: scripts/lint.sh actionlint|generated-ci|go|links|markdown|measured|secrets|shell|spelling|tests|zizmor" 2
	;;
esac
