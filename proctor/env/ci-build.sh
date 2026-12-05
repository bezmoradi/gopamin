#!/bin/sh
# The build job of .github/workflows/proctor.yml: runs prepare.sh with the network
# on, which builds gopamin from this checkout and proves that the module cache
# generates every shape in shapes.txt offline, then packs that build and that
# cache into one tar for the verify job's sandbox (ci-up.sh):
#   sh proctor/env/ci-build.sh OUT.tar
# The build is static (CGO_ENABLED=0), so it runs in the sandbox's image.
set -eu
out=${1:?usage: sh proctor/env/ci-build.sh OUT.tar}
# shellcheck source=proctor/env/common.sh
. proctor/env/common.sh
CGO_ENABLED=0 sh proctor/env/prepare.sh
tar -cf "$out" -C "$shared/bin" gopamin -C "$tmp/gopamin-proctor" modcache
echo "ci-build: packed $("$shared/bin/gopamin" version) and $(du -sk "$modcache" | cut -f 1) KiB of module cache into $out"
