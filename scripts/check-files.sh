#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2
export LC_ALL=C
most=524288
scratch=$(mktemp -d "${TMPDIR:-/tmp}/check-files.XXXXXX") || exit 2
trap 'rm -rf "$scratch"' EXIT
cr=$(printf '\r')

git -c core.quotePath=false ls-files --cached --others --exclude-standard >"$scratch/files" || exit 2
[ -s "$scratch/files" ] || {
	echo "check-files: git lists no files"
	exit 2
}

{
	awk '{ key = tolower($0) } key in seen { print $0 ": differs from " seen[key] " only by case" } { seen[key] = $0 }' "$scratch/files"
	while IFS= read -r file; do
		[ -f "$file" ] || continue
		bytes=$(($(wc -c <"$file")))
		[ "$bytes" -le "$most" ] || echo "$file: $bytes bytes, over the limit of $most"
		awk -v file="$file" -v cr="$cr" '
			index($0, cr) && !reported { print file ":" NR ": a carriage return; use LF line endings"; reported = 1 }
			/^<<<<<<< / || /^>>>>>>> / || /^=======$/ { print file ":" NR ": a merge conflict marker" }
		' "$file"
	done <"$scratch/files"
} >"$scratch/problems"

if [ -s "$scratch/problems" ]; then
	cat "$scratch/problems"
	exit 1
fi
echo "check-files: sizes, line endings, conflict markers and paths are fine"
