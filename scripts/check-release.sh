#!/usr/bin/env bash
set -euo pipefail

if [ $# -ne 2 ]; then
	echo "usage: scripts/check-release.sh VERSION DIR" >&2
	echo "  checks the archives and install.sh that scripts/release.sh VERSION DIR wrote" >&2
	exit 2
fi
version=$1
dist=$(cd "$2" && pwd)
scratch=$(mktemp -d "${TMPDIR:-/tmp}/check-release.XXXXXX")
trap 'rm -rf "$scratch"' EXIT

refuse() {
	echo "check-release: $1" >&2
	exit 1
}

matches_sums() {
	if command -v sha256sum >/dev/null 2>&1; then
		(cd "$1" && sha256sum --strict -c SHA256SUMS)
	else
		(cd "$1" && shasum -a 256 --strict -c SHA256SUMS)
	fi
}

listed_sum() {
	awk -v name="$1" 'NF == 2 && $2 == name { print $1 }' "$dist/SHA256SUMS"
}

matches_sums "$dist" || refuse "a file in $dist differs from its SHA256SUMS"
[ "$(listed_sum "gopamin-$version-NOTICES.txt" | wc -l)" -eq 1 ] || refuse "SHA256SUMS doesn't list the notices once"

installer=$dist/install.sh
[[ $(listed_sum install.sh) =~ ^[0-9a-f]{64}$ ]] || refuse "SHA256SUMS doesn't list install.sh once"
sh -n "$installer" || refuse "install.sh doesn't parse"
if grep -n '@[A-Z0-9_]*@' "$installer"; then
	refuse "install.sh still holds a placeholder"
fi
[ "$(grep -cxF "version='$version'" "$installer")" = 1 ] || refuse "install.sh doesn't carry version $version once"

for os in linux darwin; do
	for arch in amd64 arm64; do
		name=gopamin-$version-$os-$arch
		sum=$(listed_sum "$name.tar.gz")
		[[ $sum =~ ^[0-9a-f]{64}$ ]] || refuse "SHA256SUMS doesn't list $name.tar.gz once"
		[ "$(grep -cxF "sha256_${os}_$arch='$sum'" "$installer")" = 1 ] || refuse "install.sh doesn't carry the checksum of $name.tar.gz"
		tar -xzf "$dist/$name.tar.gz" -C "$scratch"
		folder=$scratch/$name
		for file in gopamin LICENSE NOTICES.txt; do
			[ -s "$folder/$file" ] || refuse "$name.tar.gz holds no $file"
		done
		matches_sums "$folder" || refuse "a file in $name.tar.gz differs from its SHA256SUMS"
		[ -x "$folder/gopamin" ] || refuse "gopamin in $name.tar.gz isn't executable"
		built=$(go version -m "$folder/gopamin" | awk '$1 == "build" && sub(/^GOOS=/, "", $2) { os = $2 } $1 == "build" && sub(/^GOARCH=/, "", $2) { arch = $2 } END { print os "/" arch }')
		[ "$built" = "$os/$arch" ] || refuse "gopamin in $name.tar.gz is built for $built"
	done
done

host=$(go env GOHOSTOS)-$(go env GOHOSTARCH)
got=$("$scratch/gopamin-$version-$host/gopamin" version)
[ "$got" = "Gopamin CLI Version: v$version" ] || refuse "the $host gopamin reports '$got', not version v$version"
echo "check-release: the archives and install.sh of v$version are complete, and the $host gopamin reports that version"
