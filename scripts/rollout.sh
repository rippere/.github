#!/usr/bin/env bash
# Open a PR adding the standard ci.yml + dependabot.yml to a local repo checkout.
# Usage: scripts/rollout.sh <path-to-repo> <pipeline-sha> [python|node|both]
set -euo pipefail
dir=${1:?repo path}; sha=${2:?pipeline sha}; kind=${3:-python}
here=$(cd "$(dirname "$0")/.." && pwd)
cd "$dir"
[ -z "$(git status --porcelain)" ] || { echo "REFUSE: $dir has uncommitted changes" >&2; exit 2; }
git switch -c ci/standard-pipeline
mkdir -p .github/workflows
sed "s/0000000000000000000000000000000000000000/$sha/" "$here/templates/ci.yml" > .github/workflows/ci.yml
drop_job() {  # remove one caller job block and its entry in gate's needs
  python3 - .github/workflows/ci.yml "$1" <<'PY2'
import re, sys
p, job = sys.argv[1], sys.argv[2]
s = open(p).read()
s = re.sub(rf"\n  {job}:\n(?:    .*\n)+", "\n", s)
s = re.sub(rf"needs: \[(.*)\]", lambda m: "needs: [" + ", ".join(x for x in m.group(1).split(", ") if x != job) + "]", s)
open(p, "w").write(s)
PY2
}
case "$kind" in
  python) drop_job node ;;
  node)   drop_job python ;;
  both)   ;;
  *) echo "kind must be python|node|both" >&2; exit 2 ;;
esac
[ -f .github/dependabot.yml ] || cp "$here/templates/dependabot.yml" .github/dependabot.yml
git add .github
git commit -qm "ci: adopt standard pipeline (rippere/.github@${sha:0:7})"
echo "branch ci/standard-pipeline ready in $dir — push and open a PR"
