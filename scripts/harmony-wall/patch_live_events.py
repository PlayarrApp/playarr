# Preview-only (never committed): keep the /api/v1/events stream closed. In the Previewer the app sends no further route poll once
# that stream is open, so every later capture shows the same page. The parity library is frozen: no event is ever needed.
# Usage: patch_live_events.py <LiveEventsService.ets>
import sys
p = sys.argv[1]
s = open(p).read()
old = "    this.coordinator.setActive(active);\n"
new = "    this.coordinator.setActive(false); // preview: no event stream\n"
if new in s:
    sys.exit(0)
assert s.count(old) == 1, "setActive call not found exactly once"
open(p, "w").write(s.replace(old, new, 1))
