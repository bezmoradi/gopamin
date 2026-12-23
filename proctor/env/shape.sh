#!/bin/sh
set -u
shared=$1 dir=$2 mode=$3 n=$4
shift 4
. "$shared/go.env"
mkdir -p "$dir"
cd "$dir" || exit 1
proxy=$(GOFLAGS='' "$GOPAMIN_GOROOT/bin/go" env GOPROXY)
sumdb=$(GOFLAGS='' "$GOPAMIN_GOROOT/bin/go" env GOSUMDB)
if [ "$mode" = offline ]; then
	proxy=off sumdb=off
fi
if PATH="$GOPAMIN_GOROOT/bin:$PATH" GOTOOLCHAIN=local GOMODCACHE="$GOPAMIN_GOMODCACHE" GOPROXY="$proxy" GOSUMDB="$sumdb" \
	GOFLAGS='' GOWORK=off GOPAMIN_NO_UPDATE_CHECK=1 \
	"$shared/bin/gopamin" new -n "shape$n" "$@" >"shape$n.log" 2>&1 &&
	! grep -q 'warning' "shape$n.log"; then
	rm -rf "shape$n"
	echo "$n $* ok"
else
	rm -rf "shape$n"
	echo "$n $* failed, see $dir/shape$n.log"
fi
