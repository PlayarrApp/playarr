#!/usr/bin/env bash
# Waits until the iOS app reports that it is signed in as the expected account (Documents/parity-state.json, written by
# clients/ios/Sources/PlayarrApp/ParityLaunch.swift). Fails with the app's own reason, so a capture is never a picture of the sign-in spinner.
# usage: await-identity.sh <udid> <bundle-id>   (remove the state file before the launch: await-identity.sh --reset <udid> <bundle-id>)
#        await-identity.sh --drawn <udid> <bundle-id>   waits until the layout probe, which hides views while it measures them, is not running
set -euo pipefail
reset=""; if [[ "$1" == --reset ]]; then reset=1; shift; fi
drawn=""; if [[ "$1" == --drawn ]]; then drawn=1; shift; fi
state="$(xcrun simctl get_app_container "$1" "$2" data)/Documents/parity-state.json"
if [[ -n "$reset" ]]; then rm -f -- "$state"; exit 0; fi
node -e '
  const { readFileSync } = require("fs");
  const deadline = Date.now() + 1000 * Number((process.argv[2] ? process.env.PARITY_PROBE_SECONDS || 90 : process.env.PARITY_IDENTITY_SECONDS || 60));
  const read = () => { try { return JSON.parse(readFileSync(process.argv[1], "utf8")); } catch { return {}; } };
  const poll = () => {
    const s = read();
    if (s.failure) { console.error(`iOS parity app failed: ${s.failure}`); process.exit(1); }
    if (process.argv[2] ? s.layoutProbing !== true : s.identityVerified === true) process.exit(0);
    if (Date.now() >= deadline) { console.error(process.argv[2] ? "iOS parity app was still probing its layout" : "iOS parity app did not verify the signed-in account in time"); process.exit(1); }
    setTimeout(poll, 250);
  };
  poll();' "$state" "$drawn"
