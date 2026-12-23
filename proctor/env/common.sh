#!/bin/sh
repo=$(pwd -P)
tmp=${TMPDIR:-/tmp}
tmp=${tmp%/}
shared="$tmp/gopamin-proctor/$(printf '%s' "$repo" | cksum | cut -d ' ' -f 1)"
modcache="$tmp/gopamin-proctor/modcache"
export shared modcache
