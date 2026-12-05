#!/bin/sh
# Runs gopamin's Proctor suite locally: sh proctor/env/run.sh [N] [proctor run flags]
# N is the number of instances (default 1). Needs proctor on PATH and, for prepare,
# the network.
set -eu
cd "$(dirname "$0")/../.."
instances=1
case ${1:-} in
[1-9] | [1-9][0-9])
	instances=$1
	shift
	;;
esac
command -v proctor >/dev/null || {
	echo "run.sh: proctor is not on PATH; see https://github.com/bezmoradi/proctor" >&2
	exit 3
}
proctor validate
exec proctor run --instances "$instances" "$@"
