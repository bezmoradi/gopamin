#!/bin/sh
set -eu
out=${1:?usage: sh proctor/env/ci-build.sh OUT.tar}
. proctor/env/common.sh
CGO_ENABLED=0 sh proctor/env/prepare.sh
tar -cf "$out" -C "$shared/bin" gopamin -C "$tmp/gopamin-proctor" modcache
echo "ci-build: packed $("$shared/bin/gopamin" version) and $(du -sk "$modcache" | cut -f 1) KiB of module cache into $out"
