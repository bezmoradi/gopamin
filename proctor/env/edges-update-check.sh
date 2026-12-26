#!/bin/sh
set -eu
home=${GOPAMIN_PROCTOR_HOME:?GOPAMIN_PROCTOR_HOME is not set; see proctor/env/up.sh}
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
pid=
trap '[ -z "$pid" ] || kill "$pid" 2>/dev/null || true; rm -rf "$tmp"' EXIT
listener=$(perl -MIO::Socket::INET -e '
	my $s = IO::Socket::INET->new(LocalAddr => "127.0.0.1", LocalPort => 0, Listen => 5) or die "listen: $!\n";
	print $s->sockport, " $$\n";
	close STDOUT;
	close STDERR;
	my $c = $s->accept or exit 1;
	my $line = <$c>;
	$line = "" unless defined $line;
	$line =~ s/\r?\n\z//;
	open my $f, ">", "$ARGV[0].part" or exit 1;
	print $f $line, "\n";
	close $f;
	rename "$ARGV[0].part", $ARGV[0];
	sleep;
' "$tmp/request" </dev/null &)
port=${listener% *}
pid=${listener#* }
case $port in
"" | *[!0-9]*)
	echo "edges-update-check: the local listener did not start" >&2
	exit 2
	;;
esac
cd "$home/work"
PATH="$GOPAMIN_GOROOT/bin:$PATH"
export PATH GOTOOLCHAIN=local GOMODCACHE="$GOPAMIN_GOMODCACHE" GOPROXY=off GOWORK=off
unset CI GITHUB_ACTIONS GOPAMIN_NO_UPDATE_CHECK NO_PROXY no_proxy
set -- "$home/bin/gopamin" "$@"
if [ "$switch" != - ]; then
	set -- env "$switch" "$@"
fi
status=0
HTTPS_PROXY="http://127.0.0.1:$port" https_proxy="http://127.0.0.1:$port" perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e '
	my $record = shift;
	my ($fastest, $ended);
	for my $run (1 .. 3) {
		my $began = clock_gettime(CLOCK_MONOTONIC);
		my $child = fork // die "fork: $!\n";
		if (!$child) {
			if ($run > 1) {
				open STDOUT, ">", "/dev/null" or die "/dev/null: $!\n";
				open STDERR, ">", "/dev/null" or die "/dev/null: $!\n";
			}
			exec { $ARGV[0] } @ARGV or die "exec $ARGV[0]: $!\n";
		}
		waitpid $child, 0;
		$ended //= $?;
		my $took = clock_gettime(CLOCK_MONOTONIC) - $began;
		$fastest = $took if !defined $fastest || $took < $fastest;
		last if $fastest < 3;
	}
	open my $f, ">", $record or die "$record: $!\n";
	print $f $fastest < 3 ? "no" : $fastest < 6 ? "3 s" : sprintf("%.1f s", $fastest);
	close $f or die "$record: $!\n";
	exit($ended & 127 ? 128 + ($ended & 127) : $ended >> 8);
' "$tmp/waited" "$@" || status=$?
if [ -f "$tmp/request" ]; then
	echo "proxy: $(cat "$tmp/request")" >&2
else
	echo "proxy: no request" >&2
fi
echo "waited: $(cat "$tmp/waited")" >&2
exit "$status"
