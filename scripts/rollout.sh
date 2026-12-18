#!/usr/bin/env bash
# Open a PR adding the standard ci.yml + dependabot.yml to a local repo checkout.
# Usage: scripts/rollout.sh <path-to-repo> <pipeline-sha> [kinds]
#   kinds: comma list of python, node, rust (default python). "both" = python,node.
#   security and gate are always kept; language jobs not listed are dropped.
set -euo pipefail
dir=${1:?repo path}; sha=${2:?pipeline sha}; kinds=${3:-python}
[ "$kinds" = both ] && kinds=python,node
for k in ${kinds//,/ }; do
  case "$k" in python|node|rust) ;; *) echo "kinds must be a comma list of python|node|rust (or both)" >&2; exit 2 ;; esac
done
want() { case ",$kinds," in *",$1,"*) return 0 ;; *) return 1 ;; esac; }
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
for k in python node rust; do want "$k" || drop_job "$k"; done
drop_ecosystem() {  # remove one package-ecosystem entry from dependabot.yml
  python3 - .github/dependabot.yml "$1" <<'PY2'
import re, sys
p, eco = sys.argv[1], sys.argv[2]
s = open(p).read()
s = re.sub(rf"  - package-ecosystem: {eco}\n(?:    .*\n)+", "", s)
open(p, "w").write(s)
PY2
}
if [ ! -f .github/dependabot.yml ]; then
  cp "$here/templates/dependabot.yml" .github/dependabot.yml
  want python || drop_ecosystem uv
  want rust || drop_ecosystem cargo
fi
git add .github
git commit -qm "ci: adopt standard pipeline (rippere/.github@${sha:0:7})"
echo "branch ci/standard-pipeline ready in $dir — push and open a PR"
