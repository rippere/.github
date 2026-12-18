# rippere/.github — one pipeline, every repo

The delivery pipeline I run across my own projects. At work I build implementation pipelines for
other people; this is the same discipline applied to my own code.

Every repo calls the same reusable workflows and is protected by the same ruleset. Adopting it
takes one file. Changing it for all repos takes one PR here.

## How it fits together

```
repo/.github/workflows/ci.yml  (≈30 lines, from templates/ci.yml)
 ├─ python   → python-ci.yml   uv sync --locked · ruff lint + format · pytest + coverage floor
 ├─ node     → node-ci.yml     frozen install · typecheck · lint · test · build
 ├─ rust     → rust-ci.yml     cargo fmt · clippy -D warnings · test --locked · cargo-deny (if deny.toml)
 ├─ security → security.yml    gitleaks (full history) · zizmor (workflow audit) · pip-audit · dependency review
 └─ gate     ── needs all of the above; the ONLY required check in the ruleset
```

**Why a single `gate` check.** If a ruleset lists jobs by name, every repo needs its own ruleset and
renaming a job silently drops protection. Here each repo's `gate` job depends on whatever jobs that
repo runs, so one ruleset (`rulesets/main-baseline.json`) works everywhere.

## Rules every repo follows

| Rule | Where it lives | Why |
|---|---|---|
| Changes reach the default branch only through a PR | ruleset `pull_request` | Every change has a reviewable record, including ones my agents open |
| `gate` must be green to merge | ruleset `required_status_checks` | CI is a gate, not a suggestion |
| No force-push, no branch deletion, linear history | ruleset | History is an audit trail |
| Actions pinned to commit SHAs, not tags | every `uses:` | A moved tag can't change what runs ([zizmor](https://docs.zizmor.sh)) |
| `permissions: contents: read` by default | every workflow | Least privilege. Jobs ask for more only when they need it |
| `persist-credentials: false` on checkout | every checkout | The token isn't left on disk for later steps |
| Secrets scanned across full history | `security.yml` → gitleaks | Catches a key committed and later "deleted" |
| Dependabot weekly, grouped, 7-day cooldown | `templates/dependabot.yml` | Fresh dependencies without PR spam or day-zero supply-chain risk |
| This repo passes its own checks | `self-check.yml` | actionlint, zizmor, shellcheck and the security suite run here too |

## Adopting it in a repo

```bash
scripts/rollout.sh ~/code/my-repo <pipeline-sha> python   # comma list of python,node,rust (or both) → branch + commit
# push, open the PR, let `gate` go green, merge
scripts/apply-ruleset.sh my-repo --dry-run                  # shows direct-to-main pushes it would block
scripts/apply-ruleset.sh my-repo
```

Language jobs you don't list are dropped from `ci.yml`, and their Dependabot entries (uv, cargo)
with them. `security` and `gate` always stay.

`apply-ruleset.sh` refuses to run until the default branch already shows a green `gate`. Requiring
a check that has never reported would block every future merge.

## Layout

```
.github/workflows/   python-ci · node-ci · rust-ci · security · codeql (reusable) · self-check (this repo's CI)
templates/           ci.yml caller · dependabot.yml
rulesets/            main-baseline.json
scripts/             rollout.sh · apply-ruleset.sh
```
