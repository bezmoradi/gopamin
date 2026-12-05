# shellcheck shell=sh disable=SC2034
# Sourced by tree.sh, read.sh and remove.sh: checks the project argument names
# one folder in the instance's work folder.
home=${GOPAMIN_PROCTOR_HOME:?GOPAMIN_PROCTOR_HOME is not set; see proctor/env/up.sh}
case ${1:-} in
'' | . | .. | */*)
	echo "not a project folder name: '${1:-}'" >&2
	exit 2
	;;
esac
project="$home/work/$1"
