#!/usr/bin/env bash
set -euo pipefail

usage() {
	echo "usage: scripts/require-ci.sh OWNER/REPO COMMIT WORKFLOW_FILE [JOB]" >&2
	echo "  waits for the WORKFLOW_FILE run that main's push of COMMIT started, and fails unless it passed, with JOB passed in it when one is named; needs gh and GH_TOKEN" >&2
	exit 2
}

[ $# -eq 3 ] || [ $# -eq 4 ] || usage
repo=$1
commit=$2
workflow=$3
job=${4:-}
export repo commit job
[[ $commit =~ ^[0-9a-f]{40}$ ]] || usage
until_started=600
until_finished=5400

refuse() {
	echo "::error::$1 So $commit isn't released."
	exit 1
}

latest_run() {
	gh api -X GET "repos/$repo/actions/workflows/$workflow/runs" -f head_sha="$commit" -f event=push -f branch=main -f per_page=100 \
		--jq '[.workflow_runs[]
			| select(.head_sha == env.commit and .event == "push" and .head_branch == "main" and .head_repository.full_name == env.repo)]
			| max_by(.run_number) // empty | "\(.id) \(.status) \(.conclusion) \(.html_url)"'
}

while :; do
	run=$(latest_run)
	read -r id status conclusion url <<<"$run" || true
	if [ -z "$run" ]; then
		[ "$SECONDS" -lt "$until_started" ] || refuse "$workflow never ran on main's push of this commit; tag a commit it ran on."
		echo "$workflow hasn't started on main's push of $commit yet; waiting."
	elif [ "$status" = completed ]; then
		break
	else
		[ "$SECONDS" -lt "$until_finished" ] || refuse "$url is still $status after $((SECONDS / 60)) minutes; run this release again once it has passed."
		echo "$url is $status; waiting."
	fi
	sleep 30
done

[ "$conclusion" = success ] || refuse "$url ended as $conclusion, not success."
if [ -n "$job" ]; then
	result=$(gh api -X GET "repos/$repo/actions/runs/$id/jobs" -f filter=latest -f per_page=100 \
		--jq '[.jobs[] | select(.name == env.job)] | if length == 1 then .[0].conclusion else "missing" end')
	[ "$result" = success ] || refuse "The job $job of $url is $result, not success."
fi
echo "$url passed on $commit${job:+, its job $job included}."
