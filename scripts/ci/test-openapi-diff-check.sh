#!/usr/bin/env bash
# Tests scripts/openapi-diff-check.sh: a breaking spec change must fail the gate, a harmless one must pass.
# A stub `oasdiff` reproduces the real exit codes: `breaking` exits 1 only when --fail-on is given.
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/openapi-diff-check.sh"
ci="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/bin" "$work/repo/scripts" "$work/repo/backend/openapi"
cat > "$work/bin/oasdiff" <<'STUB'
#!/usr/bin/env bash
[ "$1" = breaking ] || exit 0
fail_on=0; ignore=/dev/null; prev=
for arg in "$@"; do
  case "$arg" in --fail-on | --fail-on=*) fail_on=1 ;; esac
  [ "$prev" = --err-ignore ] && ignore="$arg"
  prev="$arg"
done
base="${*: -2:1}"; current="${*: -1}"
while read -r line; do
  if ! grep -qxF -- "$line" "$current" && ! grep -qxF -- "GET $line removed" "$ignore"; then
    echo "error at $current, in API GET $line removed"; exit "$fail_on"
  fi
done < "$base"
STUB
chmod +x "$work/bin/oasdiff"
export PATH="$work/bin:$PATH"

cp "$script" "$work/repo/scripts/"
cd "$work/repo"
git init -q -b main
git config user.name test
git config user.email test@example.com
printf '/a:\n/b:\n' > backend/openapi/playarr.yaml
git add -A && git commit -qm base

expect() {
  local want="$1" label="$2" got=0
  shift 2
  bash scripts/openapi-diff-check.sh "$@" > "$work/out" 2>&1 || got=$?
  if [ "$got" != "$want" ]; then
    echo "FAIL: $label: exit $got, expected $want" >&2
    cat "$work/out" >&2
    exit 1
  fi
}

expect 0 "unchanged spec" --base HEAD
printf '/a:\n/b:\n/c:\n' > backend/openapi/playarr.yaml
expect 0 "added path" --base HEAD
printf '/a:\n' > backend/openapi/playarr.yaml
expect 1 "removed path" --base HEAD
# The line that a failure prints, recorded in the accepted-changes file, accepts that break and no other.
accepted=backend/openapi/accepted-breaking-changes.txt
tail -n 1 "$work/out" > "$accepted"
expect 0 "recorded break" --base HEAD
printf '/b:\n' > backend/openapi/playarr.yaml
expect 1 "unrecorded break" --base HEAD
rm "$accepted"
printf '/a:\n' > backend/openapi/playarr.yaml
git commit -qam breaking
expect 1 "removed path against the parent commit"

# A tool failure is not a contract break.
cat > "$work/bin/oasdiff" <<'STUB'
#!/usr/bin/env bash
exit 102
STUB
expect 2 "oasdiff error" --base HEAD

# Without a local binary the check runs in Docker, with the same flags and the accepted-changes file.
mv "$work/bin/oasdiff" "$work/oasdiff-error"
cat > "$work/bin/docker" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$DOCKER_LOG"
[ "$1" = pull ] && exit "${DOCKER_PULL_EXIT:-0}"
case " $* " in *" breaking --fail-on ERR "*) exit 1 ;; esac
STUB
chmod +x "$work/bin/docker"
export DOCKER_LOG="$work/docker.log" OASDIFF_PULL_RETRY_SECONDS=0
if ! command -v oasdiff > /dev/null; then
  expect 1 "breaking change through docker" --base HEAD
  grep -q 'oasdiff@sha256:' "$DOCKER_LOG" || { echo "FAIL: the image is not pinned by digest" >&2; exit 1; }
  echo "accepted" > backend/openapi/accepted-breaking-changes.txt
  expect 1 "accepted changes file" --base HEAD
  grep -q -- '--err-ignore /specs/ignore.txt' "$DOCKER_LOG" || { echo "FAIL: accepted changes are not passed" >&2; exit 1; }
  rm backend/openapi/accepted-breaking-changes.txt
  DOCKER_PULL_EXIT=1 expect 2 "image pull failure" --base HEAD
fi

# Baseline per CI event. `main` has two commits here; a merge commit and a branch follow.
baseline() { EVENT_NAME="$1" BEFORE_SHA="${2:-}" bash "$ci/openapi-baseline.sh"; }
same() { [ "$1" = "$2" ] || { echo "FAIL: $3: got '$1', expected '$2'" >&2; exit 1; }; }
first="$(git rev-parse HEAD~1)"
git remote add origin "$work/repo"
git commit -q --allow-empty -m "board fold"
same "$(baseline push "$first")" "$first" "push of several commits"
same "$(baseline workflow_dispatch)" "$first" "dispatch on main skips commits without a spec change"
fold="$(git rev-parse HEAD)"
git switch -qc topic
echo '/d:' >> backend/openapi/playarr.yaml && git commit -qam one
echo '/e:' >> backend/openapi/playarr.yaml && git commit -qam two
same "$(baseline workflow_dispatch)" "$fold" "dispatch on a branch covers every branch commit"
git switch -q main && git commit -q --allow-empty -m "main moves" && tip="$(git rev-parse HEAD)"
git switch -q --detach && git merge -q --no-ff -m merge topic
same "$(baseline pull_request)" "$tip" "pull request merge commit"
if baseline push > /dev/null 2>&1; then echo "FAIL: a push without a baseline passed" >&2; exit 1; fi
if baseline push 1111111111111111111111111111111111111111 > /dev/null 2>&1; then echo "FAIL: an unknown push baseline passed" >&2; exit 1; fi
echo "openapi-diff-check tests passed"
