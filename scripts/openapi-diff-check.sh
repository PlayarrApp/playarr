#!/usr/bin/env bash
#
# scripts/openapi-diff-check.sh
#
# Diffs the working-tree OpenAPI spec (backend/openapi/playarr.yaml)
# against the last committed/tagged version of that same file, and fails
# (non-zero exit) if the diff contains a breaking change. This is what
# CI's `openapi-contract-check` job runs on every PR that touches the spec.
#
# Baseline resolution, in order:
#   1. --base <git-ref> if given explicitly.
#   2. The most recent `backend-vX.Y.Z` tag reachable from HEAD (the release
#      tag scheme cut by scripts/release.sh).
#   3. origin/main, if it exists and differs from HEAD.
#   4. HEAD~1, as a last resort (useful for a single-commit local check).
# If none of these resolve to a commit that actually has the spec file
# (e.g. this is the PR that introduces it), the check passes trivially --
# there is nothing to have broken yet.
#
# Diff engine, in order of preference:
#   1. A local `oasdiff` binary, if installed.
#      (https://github.com/oasdiff/oasdiff -- `go install`/`brew install oasdiff/tap/oasdiff`)
#   2. `oasdiff` via Docker, if no local binary but docker is available.
#   3. A naive `diff -u` fallback: prints the textual diff but CANNOT tell
#      a breaking change from a harmless one (e.g. added an optional field
#      vs. removed a required one both just show up as "lines changed"), so
#      it always exits 0. Loudly warns that this means the CI gate is not
#      actually enforcing anything until oasdiff is available.
#
# Usage:
#   ./scripts/openapi-diff-check.sh
#   ./scripts/openapi-diff-check.sh --base backend-v1.2.0
#   ./scripts/openapi-diff-check.sh --spec backend/openapi/playarr.yaml
#   ./scripts/openapi-diff-check.sh --changelog   # also print the full changelog, not just breaking changes
#
# Exit codes:
#   0  no baseline yet (nothing to diff), or diff ran and found no breaking changes
#   1  breaking changes detected
#   2  usage/tooling error (spec missing, git ref not found, oasdiff or its image failed, etc.)
#
# Intentional breaking changes: add the change to backend/openapi/accepted-breaking-changes.txt in the same PR, one
# line per change. On a failure this script prints the lines to copy, for example:
#   GET /api/v1/example API path removed without deprecation [api-path-removed-without-deprecation].
# The file is optional. Keep an entry until a later spec change is on main: a manual run on main compares with the
# parent of the last spec change, so it still sees the break until then.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

SPEC_PATH_REL="backend/openapi/playarr.yaml"
BASE_REF=""
SHOW_CHANGELOG=0
BREAKING_IGNORE_REL="backend/openapi/accepted-breaking-changes.txt"
# v1.46.0. Pinned by digest: this image's verdict blocks merges, so it changes only through a reviewed commit.
OASDIFF_IMAGE="${OASDIFF_IMAGE:-tufin/oasdiff@sha256:67581554d27e2ea46d16723da327be473d4d5480541f57dabb91fee8a7ae06cf}"

usage() {
  grep -E '^#( |$)' "${BASH_SOURCE[0]}" | sed -E 's/^# ?//'
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --base)
      BASE_REF="$2"
      shift 2
      ;;
    --spec)
      SPEC_PATH_REL="$2"
      shift 2
      ;;
    --changelog)
      SHOW_CHANGELOG=1
      shift
      ;;
    -h|--help)
      usage 0
      ;;
    *)
      echo "openapi-diff-check.sh: unknown argument: $1" >&2
      usage 2
      ;;
  esac
done

if [[ ! -f "${SPEC_PATH_REL}" ]]; then
  echo "openapi-diff-check.sh: spec not found at ${SPEC_PATH_REL}" >&2
  exit 2
fi

# ---------------------------------------------------------------------------
# Resolve the baseline git ref
# ---------------------------------------------------------------------------
if [[ -z "${BASE_REF}" ]] && git rev-parse --verify -q HEAD >/dev/null 2>&1; then
  # Latest backend-vX.Y.Z tag reachable from HEAD, newest first by version.
  # (guarded on HEAD existing at all: `--merged HEAD` errors on a brand new
  # repo with zero commits, i.e. an unborn HEAD.)
  BASE_REF="$(git tag --list 'backend-v*' --sort=-v:refname --merged HEAD 2>/dev/null | head -n1 || true)"
fi
if [[ -z "${BASE_REF}" ]] && git rev-parse --verify -q origin/main >/dev/null; then
  if [[ "$(git rev-parse origin/main)" != "$(git rev-parse HEAD)" ]]; then
    BASE_REF="origin/main"
  fi
fi
if [[ -z "${BASE_REF}" ]] && git rev-parse --verify -q HEAD~1 >/dev/null; then
  BASE_REF="HEAD~1"
fi

if [[ -z "${BASE_REF}" ]]; then
  echo "openapi-diff-check.sh: no baseline ref found (no backend-v* tag, no origin/main, no HEAD~1)." >&2
  echo "                       Treating this as the initial contract -- nothing to diff against." >&2
  exit 0
fi

if ! git rev-parse --verify -q "${BASE_REF}" >/dev/null; then
  echo "openapi-diff-check.sh: base ref '${BASE_REF}' does not exist" >&2
  exit 2
fi

if ! git cat-file -e "${BASE_REF}:${SPEC_PATH_REL}" 2>/dev/null; then
  echo "openapi-diff-check.sh: ${SPEC_PATH_REL} does not exist at ${BASE_REF} -- nothing to diff" >&2
  echo "                       (this is expected for the PR that first introduces the spec)" >&2
  exit 0
fi

echo "==> Diffing ${SPEC_PATH_REL} : ${BASE_REF} -> working tree"

WORKDIR="$(mktemp -d)"
trap 'rm -rf "${WORKDIR}"' EXIT

BASE_SPEC="${WORKDIR}/base.yaml"
git show "${BASE_REF}:${SPEC_PATH_REL}" > "${BASE_SPEC}"
CURRENT_SPEC="${REPO_ROOT}/${SPEC_PATH_REL}"

# ---------------------------------------------------------------------------
# Pick a diff engine
# ---------------------------------------------------------------------------
# oasdiff reads file paths, and the Docker path only sees the mounted WORKDIR, so every input is copied there.
cp "${CURRENT_SPEC}" "${WORKDIR}/current.yaml"
IGNORE_ARGS=()
if [[ -f "${BREAKING_IGNORE_REL}" ]]; then
  cp "${BREAKING_IGNORE_REL}" "${WORKDIR}/ignore.txt"
  chmod a+r "${WORKDIR}/ignore.txt"
fi
chmod a+rx "${WORKDIR}"
chmod a+r "${BASE_SPEC}" "${WORKDIR}/current.yaml"

if command -v oasdiff >/dev/null 2>&1; then
  echo "==> Using local oasdiff binary"
  OASDIFF=(oasdiff)
  SPECS="${WORKDIR}"
elif command -v docker >/dev/null 2>&1; then
  echo "==> No local oasdiff binary found; falling back to Docker (${OASDIFF_IMAGE})"
  echo "    (install a local binary for faster feedback: https://github.com/oasdiff/oasdiff#installation)"
  pulled=0
  for attempt in 1 2 3; do
    if docker pull -q "${OASDIFF_IMAGE}"; then pulled=1; break; fi
    if [[ "${attempt}" -lt 3 ]]; then sleep "$((attempt * ${OASDIFF_PULL_RETRY_SECONDS:-5}))"; fi
  done
  if [[ "${pulled}" -eq 0 ]]; then
    echo "openapi-diff-check.sh: could not pull ${OASDIFF_IMAGE}; the contract was NOT checked." >&2
    exit 2
  fi
  OASDIFF=(docker run --rm -v "${WORKDIR}:/specs:ro" "${OASDIFF_IMAGE}")
  SPECS="/specs"
else
  cat >&2 <<EOF
openapi-diff-check.sh: WARNING -- neither a local 'oasdiff' binary nor
'docker' is available, so this check cannot actually classify the diff as
breaking or non-breaking. Falling back to a plain textual diff for visibility
only. This means the CI gate is NOT enforcing anything right now -- install
oasdiff (https://github.com/oasdiff/oasdiff) or docker to restore real
contract-breakage detection.
EOF
  diff -u "${BASE_SPEC}" "${CURRENT_SPEC}" || true
  exit 0
fi

if [[ -f "${WORKDIR}/ignore.txt" ]]; then
  echo "==> Accepting the breaking changes recorded in ${BREAKING_IGNORE_REL}"
  IGNORE_ARGS=(--err-ignore "${SPECS}/ignore.txt")
fi

if [[ "${SHOW_CHANGELOG}" -eq 1 ]]; then
  echo "--- changelog (${BASE_REF} -> working tree) ---"
  "${OASDIFF[@]}" changelog "${SPECS}/base.yaml" "${SPECS}/current.yaml" || true
  echo "---"
fi

echo "--- breaking-changes check ---"
status=0
"${OASDIFF[@]}" breaking --fail-on ERR ${IGNORE_ARGS[@]+"${IGNORE_ARGS[@]}"} "${SPECS}/base.yaml" "${SPECS}/current.yaml" || status=$?
case "${status}" in
  0)
    echo "openapi-diff-check.sh: no breaking changes."
    ;;
  1)
    echo "openapi-diff-check.sh: BREAKING CHANGES DETECTED (see above)." >&2
    echo "    If a break is intentional, add its line to ${BREAKING_IGNORE_REL}:" >&2
    # oasdiff matches on "METHOD /path description"; its own "error at <file>, in API" prefix would stop the match.
    "${OASDIFF[@]}" breaking -f singleline ${IGNORE_ARGS[@]+"${IGNORE_ARGS[@]}"} "${SPECS}/base.yaml" "${SPECS}/current.yaml" |
      sed -nE 's/^error at [^,]*, (in API |in )?//p' >&2 || true
    exit 1
    ;;
  *)
    # oasdiff uses 100 and above for its own errors, docker 125 and above.
    echo "openapi-diff-check.sh: oasdiff failed with exit ${status}; the contract was NOT checked." >&2
    exit 2
    ;;
esac
