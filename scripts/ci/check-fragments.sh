#!/usr/bin/env bash
# Fails a pull request that edits CHANGELOG.md directly or re-introduces retired TASKS.md / tasks.d/ files.
# PRs add changelog.d/ fragment files and the Fold board workflow folds them into CHANGELOG.md on main.
# Task tracking lives in Momento for PlayarrApp/playarr. Also validates fragment syntax when node exists.
#
# Env: BASE_REF (default main). Looks only at the PR's own non-merge commits, skipping any already on main (a main-into-integration sync).
set -euo pipefail
cd "$(dirname "$0")/../.."
base="${BASE_REF:-main}"
git fetch -q --no-tags origin "$base"
[ "$base" = main ] || git fetch -q --no-tags origin main
head=$(git rev-parse HEAD^2 2>/dev/null || git rev-parse HEAD)
bad=""
for c in $(git rev-list --no-merges "origin/$base..$head"); do
  git merge-base --is-ancestor "$c" origin/main && continue  # already landed on main (e.g. a main-into-integration sync)
  # "chore(scrub):" is reserved for owner-ordered repository-wide scrubs (for example removing media
  # titles) that must rewrite existing CHANGELOG.md text, which fragments cannot express.
  # "chore(board-format):" is reserved for repository-wide board migrations (including retiring TASKS.md).
  case "$(git log -1 --format=%s "$c")" in "chore(board): fold fragments"*|"chore(train): fold fragments"*|"chore(scrub):"*|"chore(board-format):"*) continue ;; esac
  # Key mode: a fold commit carries a Board-Fold trailer (Merge-Train: older history).
  git log -1 --format=%B "$c" | grep -qxE 'Board-Fold: yes|Merge-Train: yes' && continue
  if git diff-tree --no-commit-id --name-only -r "$c" | grep -qxE 'CHANGELOG\.md|TASKS\.md|tasks\.d/.*'; then
    bad="$bad$(git log -1 --format='%h %s' "$c")"$'\n'
  fi
done
if [ -n "$bad" ]; then
  echo "::error::Do not edit CHANGELOG.md directly (add changelog.d/<slug>.<category>.md instead) and do not create or restore TASKS.md or tasks.d/ (task tracking lives in Momento; see AGENTS.md). Offending commits:"
  printf '%s' "$bad"
  exit 1
fi
if command -v node >/dev/null; then node scripts/fold-fragments.mjs --check; fi
