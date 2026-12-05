# shellcheck shell=sh disable=SC2034
# Sourced by the environment scripts, which Proctor runs from the repository root.
# prepare builds gopamin into one folder per checkout, outside the repository; the
# Go module cache is shared by every checkout on the machine, since Go keeps it
# safe for concurrent use and each prepare proves its own shapes against it.
repo=$(pwd -P)
tmp=${TMPDIR:-/tmp}
tmp=${tmp%/}
shared="$tmp/gopamin-proctor/$(printf '%s' "$repo" | cksum | cut -d ' ' -f 1)"
modcache="$tmp/gopamin-proctor/modcache"
