#!/bin/sh
set -eu
. "$(dirname "$0")/project.sh"
. "$(dirname "$0")/generate-common.sh"
no_links
sh "$(dirname "$0")/generate-gomod.sh" "$1" >/dev/null || refuse "go.mod holds more than module, go and require lines"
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
main=
for f in cmd/*/main.go; do
	[ -z "$main" ] || refuse "more than one cmd/<name>/main.go"
	main=$(dirname "$f")
done
go="$GOPAMIN_GOROOT/bin/go"
env GOENV=off GOTOOLCHAIN=local GOMODCACHE="$GOPAMIN_GOMODCACHE" GOCACHE="$cache" \
	GOPROXY=off GOWORK=off GOFLAGS=-mod=readonly PATH="$GOPAMIN_GOROOT/bin:$PATH" \
	"$go" build -o app.bin "./$main"
if [ "$change" = PORT=busy ]; then
	held=$(perl -MIO::Socket::INET -e '
		my $s = IO::Socket::INET->new(LocalAddr => "0.0.0.0", LocalPort => 0, Listen => 1) or die "listen: $!\n";
		print $s->sockport, " $$\n";
		close STDOUT;
		close STDERR;
		sleep;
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
status=0
env -i PATH="$PATH" HOME="$copy" perl -e '
	my $app = fork // die "fork: $!\n";
	if (!$app) {
		exec @ARGV or die "exec: $!\n";
	}
	$SIG{ALRM} = sub {
		kill "KILL", $app;
		waitpid $app, 0;
		print STDERR "generate-start: the app started, so it was stopped after 20 s\n";
		exit 124;
	};
	alarm 20;
	waitpid $app, 0;
	exit($? & 127 ? 128 + ($? & 127) : $? >> 8);
' ./app.bin || status=$?
exit "$status"
