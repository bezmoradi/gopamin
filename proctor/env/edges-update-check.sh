#!/bin/sh
# Shows whether gopamin runs its update check, without the network:
#   edges-update-check.sh <switch> <gopamin args...>
# <switch> is - (none) or NAME=VALUE for CI, GITHUB_ACTIONS or GOPAMIN_NO_UPDATE_CHECK,
# the only one of the three set. gopamin runs in the instance's work folder with
# HTTPS_PROXY at a local listener that records the first request line and never
# answers, so a check that runs asks it for api.github.com and waits for its own
# deadline. stdout and the exit code are gopamin's; stderr is gopamin's, then one
# line, "proxy: <request line>" or "proxy: no request".
set -eu
# shellcheck source=proctor/env/ci-sandbox.sh
. "$(dirname "$0")/ci-sandbox.sh"
home=${GOPAMIN_PROCTOR_HOME:?GOPAMIN_PROCTOR_HOME is not set; see proctor/env/up.sh}
# shellcheck source=/dev/null
. "$home/go.env"
switch=${1:?usage: edges-update-check.sh <switch> <gopamin args...>}
shift
case $switch in
- | CI=* | GITHUB_ACTIONS=* | GOPAMIN_NO_UPDATE_CHECK=*) ;;
*)
	echo "edges-update-check: not a switch: '$switch'" >&2
	exit 2
	;;
esac
tmp=$(mktemp -d "$home/edges-proxy.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
listener=$(perl -MIO::Socket::INET -e '
	my $s = IO::Socket::INET->new(LocalAddr => "127.0.0.1", LocalPort => 0, Listen => 5) or die "listen: $!\n";
	print $s->sockport, " $$\n";
	close STDOUT;
	my $c = $s->accept or exit 1;
	my $line = <$c>;
	$line = "" unless defined $line;
	$line =~ s/\r?\n\z//;
	open my $f, ">", "$ARGV[0].part" or die "record: $!\n";
	print $f $line, "\n";
	close $f;
	rename "$ARGV[0].part", $ARGV[0];
	sleep 60;
' "$tmp/request" </dev/null &)
port=${listener% *}
pid=${listener#* }
case $port in
"" | *[!0-9]*)
	echo "edges-update-check: the local listener did not start" >&2
	exit 2
	;;
esac
set -- "$home/bin/gopamin" "$@"
if [ "$switch" != - ]; then
	set -- "$switch" "$@"
fi
cd "$home/work"
status=0
env -u CI -u GITHUB_ACTIONS -u GOPAMIN_NO_UPDATE_CHECK -u NO_PROXY -u no_proxy \
	HTTPS_PROXY="http://127.0.0.1:$port" https_proxy="http://127.0.0.1:$port" \
	PATH="$GOPAMIN_GOROOT/bin:$PATH" GOTOOLCHAIN=local GOMODCACHE="$GOPAMIN_GOMODCACHE" \
	GOPROXY=off GOWORK=off "$@" || status=$?
kill "$pid" 2>/dev/null || true
if [ -f "$tmp/request" ]; then
	echo "proxy: $(cat "$tmp/request")" >&2
else
	echo "proxy: no request" >&2
fi
exit "$status"
