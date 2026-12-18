#!/usr/bin/env bash
# Apply rulesets/main-baseline.json to a repo, refusing if it would lock the repo:
#   - the default branch must already report a green `gate` check (else every PR blocks forever)
#   - direct pushes to the default branch in the last 30 days are listed, since automation
#     that pushes straight to main will start failing once this lands.
# Usage: scripts/apply-ruleset.sh <repo> [--dry-run]
set -euo pipefail
owner=rippere; repo=${1:?repo}; dry=${2:-}
here=$(cd "$(dirname "$0")/.." && pwd)
def=$(gh api "repos/$owner/$repo" --jq .default_branch)
gate=$(gh api "repos/$owner/$repo/commits/$def/check-runs?check_name=gate" --jq '.check_runs[0].conclusion // "missing"')
if [ "$gate" != success ]; then
  echo "REFUSE $repo: gate check on $def is '$gate'. Roll out ci.yml and get it green first." >&2; exit 2
fi
since=$(date -u -d '30 days ago' +%Y-%m-%dT%H:%M:%SZ)
direct=$(gh api "repos/$owner/$repo/commits?sha=$def&since=$since&per_page=100" --jq '.[].sha' | while read -r s; do
  n=$(gh api "repos/$owner/$repo/commits/$s/pulls" --jq 'length'); [ "$n" = 0 ] && echo "$s"; done | wc -l)
echo "$repo: $direct direct-to-$def commits in last 30d (these pushes will be blocked from now on)"
existing=$(gh api "repos/$owner/$repo/rulesets" --jq '.[] | select(.name=="main-baseline") | .id')
[ "$dry" = --dry-run ] && { echo "dry run: would ${existing:+update}${existing:-create} main-baseline"; exit 0; }
if [ -n "$existing" ]; then
  gh api -X PUT "repos/$owner/$repo/rulesets/$existing" --input "$here/rulesets/main-baseline.json" --jq '"updated \(.name) #\(.id)"'
else
  gh api -X POST "repos/$owner/$repo/rulesets" --input "$here/rulesets/main-baseline.json" --jq '"created \(.name) #\(.id)"'
fi
