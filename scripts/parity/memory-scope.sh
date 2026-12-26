# Sourced by static-server.sh and capture-refs-serial.sh. scoped <command...>: runs it in its own memory cgroup through the systemd user
# manager. A container has no user bus and already runs inside its own memory limit, so the command then runs directly.
if [ -z "${PARITY_SCOPED:-}" ]; then
  if systemd-run --user --scope --quiet -- true >/dev/null 2>&1; then PARITY_SCOPED=systemd; else
    PARITY_SCOPED=none
    [ "$(cat /sys/fs/cgroup/memory.max 2>/dev/null || echo max)" != max ] || echo "memory-scope: no systemd user manager and no memory limit on this host: running without a cap" >&2
  fi
fi
SCOPE=()
[ "$PARITY_SCOPED" = systemd ] && SCOPE=(systemd-run --user --scope --quiet -p MemoryHigh=8G -p MemoryMax=12G -p MemorySwapMax=512M --)
scoped() { "${SCOPE[@]}" "$@"; }
