#!/bin/sh
# The cli driver's way to run gopamin: the instance's build, in the instance's work
# folder, offline, with the Go and the module cache prepare.sh chose. GOSUMDB=off
# too: Go checks new modules against sum.golang.org even with GOPROXY=off, and
# the cache was checked when prepare filled it.
set -eu
home=${GOPAMIN_PROCTOR_HOME:?GOPAMIN_PROCTOR_HOME is not set; see proctor/env/up.sh}
# shellcheck source=/dev/null
. "$home/go.env"
cd "$home/work"
PATH="$GOPAMIN_GOROOT/bin:$PATH" GOTOOLCHAIN=local GOMODCACHE="$GOPAMIN_GOMODCACHE" \
	GOPROXY=off GOSUMDB=off GOWORK=off GOPAMIN_NO_UPDATE_CHECK=1 \
	exec "$home/bin/gopamin" "$@"
