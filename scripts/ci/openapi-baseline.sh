#!/usr/bin/env bash
# Prints the commit that the OpenAPI contract check compares with, for the CI event in EVENT_NAME:
#   pull_request       the first parent of the merge commit, which is the base branch tip.
#   push               the tip before the push (BEFORE_SHA), so a push of several commits is compared as a whole.
#   workflow_dispatch  on a branch, its merge base with origin/main; on main, the parent of the last spec change.
# Fails when the baseline cannot be resolved: a check without a baseline must not look like a pass.
set -euo pipefail

spec=backend/openapi/playarr.yaml
fail() { echo "openapi-baseline.sh: $1" >&2; exit 2; }
resolve() { git rev-parse --verify -q "$1^{commit}" || fail "cannot resolve $1"; }

case "${EVENT_NAME:-}" in
  pull_request)
    resolve 'HEAD^1'
    ;;
  push)
    [ -n "${BEFORE_SHA:-}" ] || fail "BEFORE_SHA is not set"
    git cat-file -e "$BEFORE_SHA^{commit}" 2>/dev/null || git fetch -q --no-tags --depth=1 origin "$BEFORE_SHA" >&2 ||
      fail "cannot fetch $BEFORE_SHA"
    resolve "$BEFORE_SHA"
    ;;
  workflow_dispatch)
    if [ "$(git rev-parse --is-shallow-repository)" = true ]; then git fetch -q --no-tags --unshallow origin >&2; fi
    git fetch -q --no-tags origin +refs/heads/main:refs/remotes/origin/main >&2
    base="$(git merge-base origin/main HEAD)" || fail "no merge base with origin/main"
    if [ "$base" = "$(git rev-parse HEAD)" ]; then
      change="$(git log -1 --format=%H -- "$spec")"
      [ -n "$change" ] || fail "no commit changes $spec"
      base="$change^1"
    fi
    resolve "$base"
    ;;
  *) fail "unsupported event '${EVENT_NAME:-}'" ;;
esac
