# Sourced by static-server.sh. Sets SCOPE, the command prefix that keeps a process inside a memory cgroup, and defines scoped().
# - With a systemd user manager: a transient scope with its own limit.
# - Without one (a container or an agent pod): no prefix, as long as the cgroup of this process already has a memory limit.
# - Neither: refuse, because an unbounded build or server can take the whole host down.
CGROUP_ROOT="${CGROUP_ROOT:-/sys/fs/cgroup}"
memory_limited() {
  local limit
  limit="$(cat "$CGROUP_ROOT/memory.max" 2>/dev/null || cat "$CGROUP_ROOT/memory/memory.limit_in_bytes" 2>/dev/null || true)"
  # cgroup v1 reports "no limit" as a page-aligned number close to 2^63.
  [[ "$limit" =~ ^[0-9]+$ ]] && (( ${#limit} < 19 ))
}
SCOPE=(systemd-run --user --scope --quiet -p MemoryHigh=8G -p MemoryMax=12G -p MemorySwapMax=512M --)
if ! systemd-run --user --scope --quiet -- true >/dev/null 2>&1; then
  memory_limited || { echo "static-server: no systemd user manager and no memory limit on this cgroup; refusing to run unbounded" >&2; exit 1; }
  SCOPE=()
fi
scoped() { ${SCOPE[@]+"${SCOPE[@]}"} "$@"; }
