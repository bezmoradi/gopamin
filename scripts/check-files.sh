#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2
export LC_ALL=C
most=524288
scratch=$(mktemp -d "${TMPDIR:-/tmp}/check-files.XXXXXX") || exit 2
trap 'rm -rf "$scratch"' EXIT
cr=$(printf '\r')

git ls-files -z --cached --others --exclude-standard >"$scratch/listed" || exit 2
tr '\n\0' '\001\n' <"$scratch/listed" >"$scratch/files"
[ -s "$scratch/files" ] || {
	echo "check-files: git lists no files"
	exit 2
}

{
	awk '/[^A-Za-z0-9._\/-]/ || /^-/ { print $0 ": use only letters, digits, dots, hyphens, underscores and slashes in a path, and no hyphen at its start" }' "$scratch/files"
	awk '/(^|\/)CLAUDE\.md$/ || /^\.claude\// { print $0 ": instructions for one coding agent only; write them in an AGENTS.md, which every agent reads" }' "$scratch/files"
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
echo "check-files: sizes, line endings, conflict markers, paths and agent instructions are fine"
