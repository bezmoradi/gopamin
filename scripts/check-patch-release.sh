#!/usr/bin/env bash
set -euo pipefail

usage() {
	echo "usage: scripts/check-patch-release.sh OWNER/REPO TAG" >&2
	echo "  TAG is vX.Y.Z or vX.Y.Z-PRERELEASE, and no number in it starts with an extra zero" >&2
	echo "  fails when TAG is a patch release (vX.Y.Z, Z above 0) and a commit since vX.Y.0 came from a pull request labelled breaking or with neither label; needs a clone with the whole history and its tags, gh and GH_TOKEN" >&2
	exit 2
}

[ $# -eq 2 ] || usage
repo=$1
tag=$2
number='(0|[1-9][0-9]*)'
[[ $tag =~ ^v$number\.$number\.$number(-[0-9A-Za-z.-]+)?$ ]] || usage
first=v${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.0
if [ "${BASH_REMATCH[3]}" = 0 ]; then
	echo "$tag isn't a patch release, so it may hold breaking changes."
	exit 0
fi

if ! git rev-parse --quiet --verify "refs/tags/$first^{commit}" >/dev/null || ! git merge-base --is-ancestor "refs/tags/$first" "refs/tags/$tag"; then
	echo "::error title=Not a patch release::$tag doesn't follow a tag $first, so what changed since then is unknown."
	exit 1
fi

judge() {
	commit=$1 gh api "repos/$repo/commits/$1/pulls" --jq '
		map(select(.merge_commit_sha == env.commit)) | first
		| if . == null then "refused: commit \(env.commit) came from no pull request"
		  else
			([.labels[].name | select(IN("breaking", "not-breaking"))] | sort | join(" and ")) as $labels
			| if $labels == "not-breaking" then "fine: \(.html_url) is labelled not-breaking"
			  elif $labels != "" then "refused: \(.html_url) is labelled \($labels)"
			  elif .user.login == "dependabot[bot]" then "fine: \(.html_url) is by Dependabot and not labelled breaking"
			  else "refused: \(.html_url) is labelled neither breaking nor not-breaking"
			  end
		  end'
}

commits=$(git rev-list --first-parent "refs/tags/$first..refs/tags/$tag")
refused=0
for commit in $commits; do
	verdict=$(judge "$commit")
	case $verdict in
	"fine: "*) echo "${verdict#fine: }" ;;
	*)
		echo "::error title=Not a patch release::${verdict#refused: }"
		refused=$((refused + 1))
		;;
	esac
done
if [ "$refused" -gt 0 ]; then
	echo "$tag can't be a patch release: $refused of the changes since $first may be breaking. If a label is missing or wrong, correct it and run this job again. Otherwise release a new minor or major version."
	exit 1
fi
echo "Nothing since $first is breaking, so $tag can be a patch release."
