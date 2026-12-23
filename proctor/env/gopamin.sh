#!/bin/sh
set -eu
home=${GOPAMIN_PROCTOR_HOME:?GOPAMIN_PROCTOR_HOME is not set; see proctor/env/up.sh}
. "$home/go.env"
cd "$home/work"
PATH="$GOPAMIN_GOROOT/bin:$PATH" GOTOOLCHAIN=local GOMODCACHE="$GOPAMIN_GOMODCACHE" \
	GOPROXY=off GOSUMDB=off GOWORK=off GOPAMIN_NO_UPDATE_CHECK=1 \
	exec "$home/bin/gopamin" "$@"
