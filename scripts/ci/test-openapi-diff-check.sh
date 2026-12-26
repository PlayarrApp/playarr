#!/usr/bin/env bash
# Tests scripts/openapi-diff-check.sh: a breaking spec change must fail the gate, a harmless one must pass.
# A stub `oasdiff` reproduces the real exit codes: `breaking` exits 1 only when --fail-on is given.
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/openapi-diff-check.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/bin" "$work/repo/scripts" "$work/repo/backend/openapi"
cat > "$work/bin/oasdiff" <<'STUB'
#!/usr/bin/env bash
[ "$1" = breaking ] || exit 0
fail_on=0
for arg in "$@"; do case "$arg" in --fail-on | --fail-on=*) fail_on=1 ;; esac; done
base="${*: -2:1}"; current="${*: -1}"
while read -r line; do
  if ! grep -qxF -- "$line" "$current"; then echo "removed: $line"; exit "$fail_on"; fi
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
git commit -qam breaking
expect 1 "removed path against the parent commit"
echo "openapi-diff-check tests passed"
