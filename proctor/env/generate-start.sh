#!/bin/sh
# Starts a generated project's app, without any service it needs, to show how it
# refuses to start:
#   generate-start.sh <folder> <settings> [NAME=VALUE]
# <settings> is generated (the project's .env), example (.env.example copied to
# .env) or none (no .env, as in a fresh clone). NAME=VALUE replaces that key's line
# in .env; PORT=busy sets PORT to a port a local listener already holds. The app is
# built offline and runs in a copy, so the project stays as gopamin wrote it. stdout
# and the exit code are the app's; an app that starts is stopped after 20 s by
# SIGALRM. Unlike generate-vet.sh this runs the generated code: in CI only in the
# sandbox, with a build cache of its own that nothing else reads.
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
settings=${2:?usage: generate-start.sh <folder> <settings> [NAME=VALUE]}
change=${3:-}
tmp=${TMPDIR:-/tmp}
cache="${tmp%/}/gopamin-proctor/gocache"
mkdir -p "$cache"
copy=$(mktemp -d "${tmp%/}/generate-start.XXXXXX")
listener=
trap '[ -z "$listener" ] || kill "$listener" 2>/dev/null || true; rm -rf "$copy"' EXIT
cp -R "$project/." "$copy/"
cd "$copy"
case $settings in
generated) ;;
example) cp .env.example .env ;;
none) rm .env ;;
*) refuse "not generated, example or none: $settings" ;;
esac
if [ "$change" = PORT=busy ]; then
	held=$(perl -MIO::Socket::INET -e '
		my $s = IO::Socket::INET->new(LocalAddr => "0.0.0.0", LocalPort => 0, Listen => 1) or die "listen: $!\n";
		print $s->sockport, " $$\n";
		close STDOUT;
		sleep 60;
	' </dev/null &)
	listener=${held#* }
	change=PORT=${held% *}
fi
if [ -n "$change" ]; then
	name=${change%%=*}
	grep -q "^$name=" .env || refuse "no $name in .env"
	awk -v name="$name" -v line="$change" 'index($0, name "=") == 1 { print line; next } { print }' .env >.env.new
	mv .env.new .env
fi
main=
for f in cmd/*/main.go; do
	[ -z "$main" ] || refuse "more than one cmd/<name>/main.go"
	main=$(dirname "$f")
done
go="$GOPAMIN_GOROOT/bin/go"
env GOENV=off GOTOOLCHAIN=local GOMODCACHE="$GOPAMIN_GOMODCACHE" GOCACHE="$cache" \
	GOPROXY=off GOWORK=off GOFLAGS=-mod=readonly PATH="$GOPAMIN_GOROOT/bin:$PATH" \
	"$go" build -o app.bin "./$main"
status=0
env -i PATH="$PATH" HOME="$copy" perl -e 'alarm 20; exec @ARGV or die "exec: $!\n"' ./app.bin || status=$?
exit "$status"
