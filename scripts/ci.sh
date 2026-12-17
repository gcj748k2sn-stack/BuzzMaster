#!/bin/bash
# Waits for GitHub's build of the current commit and prints the result and any errors.
# Needs gh or GH_TOKEN. Usage: scripts/ci.sh [seconds to wait, default 540]
set -uo pipefail
cd "$(dirname "$0")/.."
repo=gcj748k2sn-stack/BuzzMaster
commit=$(git rev-parse HEAD)
end=$((SECONDS + ${1:-540}))
id="" state="" result=""
while [ $SECONDS -lt $end ]; do
  read -r id state result < <(gh api "repos/$repo/actions/runs?head_sha=$commit" \
    --jq '.workflow_runs[0] // empty | "\(.id) \(.status) \(.conclusion)"' 2>/dev/null)
  [ "$state" = completed ] && break
  sleep 5
done
if [ -z "$id" ]; then
  echo "No build for ${commit:0:7}. Is it pushed? Changes to documents only are not built."
  exit 2
elif [ "$state" != completed ]; then
  echo "still $state: https://github.com/$repo/actions/runs/$id"
  exit 3
fi
echo "${commit:0:7} $result"
gh api "repos/$repo/actions/runs/$id/jobs" --jq '.jobs[] | .name as $job | .steps[] | select(.conclusion != "skipped") | "\($job): \(.name): \(.conclusion)"' |
  grep -v -E "Set up job|checkout|Complete job"
job=$(gh api "repos/$repo/actions/runs/$id/jobs" --jq '.jobs[] | select(.name == "mac") | .id')
gh api "repos/$repo/actions/jobs/$job/logs" 2>/dev/null | sed 's/^[^ ]* //' |
  grep -E "error:|warning: |' failed|Executed|Fatal" | sort -u | head -60
[ "$result" = success ]
