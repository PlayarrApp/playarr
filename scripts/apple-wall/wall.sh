#!/usr/bin/env bash
# Apple device wall on a GitHub-hosted macOS runner (.github/workflows/apple-wall.yml).
#   wall.sh <build|up|capture|stream> <tvos|iphone|ipad|macos>
# Environment: SRC (checkout of the exact app SHA under test), TRUSTED (checkout of the workflow branch, source of every script that sees
# a secret), WORK (scratch dir), and per command: SERVER_URL TEST_USERNAME TEST_PASSWORD DEVICE_TEST_USERNAME (up, capture, stream), OUT and REF
# (capture), STREAM_BIND PLAYARR_VNC_PASSWORD DEADLINE DISPATCH_AT (stream). Never prints a secret or a token.
set -euo pipefail
cmd=${1:?command}; DEVICE=${2:?device}
: "${SRC:?}" "${TRUSTED:?}" "${WORK:?}"
mkdir -p "$WORK"; STATE="$WORK/state.env"
log() { echo "wall[$DEVICE]: $*"; }

case $DEVICE in # kind, vnc port (health text on port+1), bundle id
  tvos)   KIND=tvos;  PORT=5904; BUNDLE=com.playarr.playarr.tvos ;;
  iphone) KIND=ios;   PORT=5911; BUNDLE=app.playarr.ios ;;
  ipad)   KIND=ios;   PORT=5913; BUNDLE=app.playarr.ios ;;
  macos)  KIND=macos; PORT=5915; BUNDLE=app.playarr.macos ;;
  *) echo "unknown device $DEVICE" >&2; exit 2 ;;
esac
# Screen ids (legend names) and the app's own route per id. The full D-pad suite replaces this list when an Apple driver lands.
if [[ $DEVICE == iphone || $DEVICE == ipad ]]; then
  SCREENS="home:home movies:movies series:series calendar-agenda:calendar settings:settings profiles:profiles"
else
  SCREENS="home:home movies:movies series:series music:music calendar-agenda:calendar settings:settings profiles:profiles"
fi

[[ -f $STATE ]] && . "$STATE"
save() { printf '%s=%q\n' "$1" "$2" >> "$STATE"; }
app_path() { find "$WORK/dd/Build/Products" -maxdepth 2 -name "$1" -type d | head -1; }

pick_sim() { # prints "<device type id> <runtime id>"
  python3 - "$DEVICE" <<'P'
import json, subprocess, sys
dev = sys.argv[1]
j = lambda *a: json.loads(subprocess.check_output(["xcrun", "simctl", "list", *a, "-j"]))
types, runtimes = j("devicetypes")["devicetypes"], [r for r in j("runtimes")["runtimes"] if r["isAvailable"]]
ver = lambda r: [int(x) for x in r["version"].split(".")]
if dev == "tvos":
    t = [d for d in types if "Apple-TV" in d["identifier"]]
    t = next((d for d in t if "1080p" in d["name"].lower()), None) or next((d for d in t if d["name"] == "Apple TV"), t[0])
    r = sorted([x for x in runtimes if ".tvOS-" in x["identifier"]], key=ver)[-1]
elif dev == "iphone":
    t = next(d for d in types if d["name"] == "iPhone 16")
    r = sorted([x for x in runtimes if ".iOS-" in x["identifier"]], key=ver)[-1]
else:  # the iPad sim must be iOS 18 (iPadOS 26 rotation fails on the landscape wall build); newest as fallback
    t = next(d for d in types if d["name"] == "iPad Air 13-inch (M2)")  # the M4 type needs iOS 26
    ios = sorted([x for x in runtimes if ".iOS-" in x["identifier"]], key=ver)
    r = next((x for x in reversed(ios) if ver(x)[0] == 18), None)
    if r is None:  # no iOS 18 runtime installed: the newest preinstalled iPadOS with its own newest iPad Air or Pro type
        r = ios[-1]
        t = next((d for d in reversed(types) if d["name"].startswith("iPad Air 13-inch")), None) or next(d for d in reversed(types) if "iPad" in d["name"])
print(t["identifier"], r["identifier"])
P
}

token() { # a fresh sign-in for the Device Test profile: sets ACCESS_TOKEN and REFRESH_TOKEN (the pair one login issued), masked in the log
  local t; t=$(DEVICE_NAME="wall-$DEVICE" python3 "$TRUSTED/scripts/apple-wall/login.py" --include-user-id) || return 1
  read -r ACCESS_TOKEN REFRESH_TOKEN VERIFIED_USER_ID <<<"$t"
  [[ -n $ACCESS_TOKEN && -n $REFRESH_TOKEN && -n $VERIFIED_USER_ID ]] || return 1
  printf '%s\n' "$VERIFIED_USER_ID" > "$WORK/verified-user-id"
  echo "::add-mask::$ACCESS_TOKEN" >&2; echo "::add-mask::$REFRESH_TOKEN" >&2
}

crashes() { # recent crash reports and a memory snapshot for the diagnosis artifact
  mkdir -p "$WORK/failed"; vm_stat > "$WORK/failed/vm_stat.txt" 2>&1 || true
  find "$HOME/Library/Logs/DiagnosticReports" -type f -mmin -90 2>/dev/null | head -5 | while read -r f; do head -c 4000 "$f" > "$WORK/failed/$(basename "$f").txt"; done
}

rejected() { # keep the frames and the app's recent log for diagnosis (the log has no credentials)
  rm -rf "$WORK/failed"; mv "$OUT" "$WORK/failed"; crashes
  if [[ $KIND == macos ]]; then cp "$WORK/app.log" "$WORK/failed/app.log" 2>/dev/null || true
  else xcrun simctl spawn "$UDID" log show --last 5m --style compact --predicate 'subsystem CONTAINS "playarr" OR processImagePath CONTAINS "Playarr"' 2>/dev/null | tail -n 400 > "$WORK/failed/app.log" || true; fi
}

shot() { # <file.png|jpg>: one frame of the device, never the desktop
  local f=$1 raw="$WORK/raw.$$.png"
  case $DEVICE in
    tvos|iphone) xcrun simctl io "$UDID" screenshot --type="${f##*.}" "$f" >/dev/null 2>&1 ;;
    ipad) xcrun simctl io "$UDID" screenshot --type=png "$raw" >/dev/null 2>&1 && sips -r 90 "$raw" --out "$f" >/dev/null 2>&1; rm -f "$raw" ;;
    macos)
      rm -f "$WORK/mac-snap.png"; "$WORK/notify" "snapshot:$WORK/mac-snap.png"
      for n in $(seq 360); do
        [[ -s $WORK/mac-snap.png ]] && break
        if [[ $n == 100 && $cmd == capture && ! -e $WORK/sampled ]]; then # once per capture, diagnosis: where the app spends the time, and the memory state (no credentials in either)
          touch "$WORK/sampled"
          sample "$(pgrep -x PlayarrMac | head -1)" 3 -file "$WORK/sample.txt" >/dev/null 2>&1 || true
          grep -m1 -A40 "Call graph" "$WORK/sample.txt" 2>/dev/null | cut -c1-170 | sed 's/^/  sample: /' >&2 || true
          vm_stat | head -8 | sed 's/^/  vm: /' >&2
        fi
        sleep 0.25
      done # a busy screen (the Movies grid) renders for tens of seconds on the hosted runner
      [[ -s $WORK/mac-snap.png ]] && { if [[ $f == *.jpg ]]; then sips -s format jpeg -s formatOptions 80 "$WORK/mac-snap.png" --out "$f" >/dev/null 2>&1; else cp "$WORK/mac-snap.png" "$f"; fi; } ;;
  esac
  [[ -s $f ]]
}

pin_device() { # the app must send the device id its token was issued for
  local id; id=$(DEVICE_NAME="wall-$DEVICE" python3 "$TRUSTED/scripts/apple-wall/login.py" --device-id)
  case $KIND in
    tvos) xcrun simctl spawn "$UDID" defaults write "$BUNDLE" com.playarr.playarr.tvos.deviceID -string "$id" ;;
    macos) CFFIXED_USER_HOME="$WORK/machome" defaults write "$BUNDLE" com.playarr.playarr.tvos.deviceID -string "$id" ;;
  esac
}

ensure_sim() { # a simulator that died mid-run (memory pressure on the runner) is booted again
  [[ $KIND == macos ]] && return 0
  if ! xcrun simctl list devices booted | grep -q "$UDID"; then
    log "simulator was not booted: booting it again"; vm_stat | head -4 | tr '\n' ' '; echo
    xcrun simctl boot "$UDID" 2>/dev/null || true; xcrun simctl bootstatus "$UDID" -b >/dev/null 2>&1 || true; sleep 10
  fi
}

restart_sim() { # tvOS/iOS simulators only: shut down and boot again (state and the saved session stay)
  [[ $KIND == macos ]] && return 0
  xcrun simctl shutdown "$UDID" 2>/dev/null || true
  xcrun simctl boot "$UDID" 2>/dev/null || true; xcrun simctl bootstatus "$UDID" -b >/dev/null 2>&1 || true; sleep 8
}

launch() { # <theme> [route]: (re)launch the app signed in, muted, on the route (default Home)
  local theme=$1 route=${2:-home}
  ensure_sim
  if [[ $route == fixture:* ]]; then # a fixture screen of the app itself (-PlayarrParityScreen), signed out, no server
    case $KIND in
      tvos) xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
            xcrun simctl launch "$UDID" "$BUNDLE" -PlayarrParityScreen "${route#fixture:}" -PlayarrTheme "$theme" -PlayarrMuted >/dev/null ;;
      macos) pkill -x PlayarrMac 2>/dev/null || true; sleep 1
             mkdir -p "$WORK/machome/Documents"
             open -n -g -j "$APP" --env CFFIXED_USER_HOME="$WORK/machome" --stdout "$WORK/app.log" --stderr "$WORK/app.log" \
               --args -PlayarrInvisible -PlayarrMuted -PlayarrTheme "$theme" -ApplePersistenceIgnoreState YES -PlayarrParityScreen "${route#fixture:}" ;;
    esac
    return 0
  fi
  case $KIND in
    tvos)
      xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
      if [[ -n ${ACCESS_TOKEN:-} ]]; then
        token || return 1; pin_device # a fresh sign-in per launch: a refresh token reused across launches revokes its family
        xcrun simctl launch "$UDID" "$BUNDLE" -PlayarrServerURL "$SERVER_URL" -PlayarrAccessToken "$ACCESS_TOKEN" -PlayarrRefreshToken "$REFRESH_TOKEN" -PlayarrParityRoute "$route" -PlayarrTheme "$theme" -PlayarrMuted >/dev/null
      else xcrun simctl launch "$UDID" "$BUNDLE" -PlayarrTheme "$theme" -PlayarrMuted >/dev/null; fi ;;
    ios)
      xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
      xcrun simctl ui "$UDID" appearance "$theme"
      : "${DEVICE_TEST_USERNAME:?}"
      SIMCTL_CHILD_PLAYARR_PARITY_SERVER="$SERVER_URL" \
        SIMCTL_CHILD_PLAYARR_PARITY_USER="$TEST_USERNAME" \
        SIMCTL_CHILD_PLAYARR_PARITY_PASSWORD="$TEST_PASSWORD" \
        SIMCTL_CHILD_PLAYARR_PARITY_EXPECTED_USERNAME="$DEVICE_TEST_USERNAME" \
        xcrun simctl launch "$UDID" "$BUNDLE" -PlayarrMuted --playarr-parity-route "$route" --playarr-parity-theme "$theme" \
        $([[ $DEVICE == ipad ]] && echo --playarr-parity-landscape) >/dev/null ;;
    macos)
      token || return 1 # fresh sign-in per launch (see tvOS above); a failure leaves the running app alone
      pkill -x PlayarrMac 2>/dev/null || true; sleep 1
      mkdir -p "$WORK/machome/Documents"; pin_device # the app writes parity-state.json under Documents; a missing folder made every write fail
      local open_flags=(-n -g -j)
      local app_args=(-PlayarrMuted -PlayarrTheme "$theme" -ApplePersistenceIgnoreState YES \
        -PlayarrServerURL "$SERVER_URL" -PlayarrAccessToken "$ACCESS_TOKEN" -PlayarrRefreshToken "$REFRESH_TOKEN")
      if [[ ${MAC_PARITY_VISIBLE:-false} == true ]]; then
        open_flags=(-n)
      else
        app_args=(-PlayarrInvisible "${app_args[@]}")
      fi
      open "${open_flags[@]}" "$APP" --env CFFIXED_USER_HOME="$WORK/machome" --stdout "$WORK/app.log" --stderr "$WORK/app.log" \
        --args "${app_args[@]}" \
        $([[ $route != - ]] && echo "-PlayarrParityRoute $route") ${LAUNCH_EXTRA:-} ;; # route "-": a keys-driven launch (the Apple driver)
  esac
}

case $cmd in
launch) # <theme> [route|-]: used by the Apple driver (drivers/apple-sim.mjs) to restart the Mac app signed in; LAUNCH_EXTRA adds app arguments
  . "$STATE"; ACCESS_TOKEN=1 launch "${3:-dark}" "${4:--}" ;;
build)
  case $DEVICE in
    tvos) xcodebuild build -project "$SRC/clients/apple-tv/PlayarrTV.xcodeproj" -scheme PlayarrTV -configuration Debug \
            -destination "generic/platform=tvOS Simulator" -derivedDataPath "$WORK/dd" CODE_SIGNING_ALLOWED=NO ;;
    iphone|ipad) bash "$SRC/clients/ios/scripts/prepare.sh"
          xcodebuild build -workspace "$SRC/clients/ios/Playarr.xcworkspace" -scheme PlayarrApp -configuration Debug \
            -destination "generic/platform=iOS Simulator" -derivedDataPath "$WORK/dd" CODE_SIGNING_ALLOWED=NO ;;
    macos) xcodebuild build -project "$SRC/clients/apple-tv/PlayarrTV.xcodeproj" -scheme PlayarrMac -configuration Debug \
            -destination "platform=macOS" -derivedDataPath "$WORK/dd" CODE_SIGNING_ALLOWED=NO ARCHS=arm64 ONLY_ACTIVE_ARCH=YES
          swiftc -O -o "$WORK/notify" "$TRUSTED/scripts/apple-wall/notify.swift" ;;
  esac ;;
up)
  : "${SERVER_URL:?}" "${TEST_USERNAME:?}" "${TEST_PASSWORD:?}"
  [[ $KIND != ios ]] || : "${DEVICE_TEST_USERNAME:?}"
  if [[ $KIND == macos ]]; then
    save APP "$(app_path PlayarrMac.app)"; . "$STATE"; [[ -n $APP ]] || { log "no built app"; exit 1; }
    launch dark; sleep 15
  else
    read -r type runtime < <(pick_sim); log "device type $type, runtime $runtime"
    udid=$(xcrun simctl create "Playarr wall $DEVICE" "$type" "$runtime"); save UDID "$udid"; . "$STATE"
    xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b >/dev/null
    app=$(app_path '*.app')
    if [[ $DEVICE == ipad ]]; then # full-screen copy so the app runs landscape in the iPad frame
      mkdir -p "$WORK/ipad-app"; cp -R "$app" "$WORK/ipad-app/"; app="$WORK/ipad-app/$(basename "$app")"
      /usr/libexec/PlistBuddy -c "Add :UIRequiresFullScreen bool true" "$app/Info.plist" || true; codesign -f -s - "$app" >/dev/null 2>&1 || true
    fi
    xcrun simctl install "$UDID" "$app"
    save BUNDLE "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")"; . "$STATE"
    [[ $KIND == tvos ]] && python3 "$TRUSTED/scripts/sim-vnc/seed_session.py" --udid "$UDID" --bundle "$BUNDLE"
    launch dark; sleep 25 # a fresh simulator shows system banners for a few seconds
  fi ;;
capture)
  : "${OUT:?}" "${REF:?}"
  rm -rf "$OUT" "$WORK/sampled"; mkdir -p "$OUT"
  if [[ ${DESIGN_CAPTURE:-} == 1 ]]; then # design report: every route-reachable screen the app has, both themes (the key-driven 15 come from the suite step)
    artist=$(node --input-type=module -e 'import(process.argv[1]).then((m) => console.log(m.ARTISTS[0].title))' "$SRC/scripts/parity/static/catalogue.mjs" 2>/dev/null || true)
    designs=("downloads|downloads" "watchlist|watchlist" "requests|requests" "playlists|playlists" "search-results|search:the"
      "settings-appearance|settings:appearance" "settings-profile-avatar|settings:avatar" "settings-language|settings:language"
      "settings-player|settings:player" "settings-server|settings:server" "settings-profile-lock|settings:lock"
      "settings-invite|settings:invite" "settings-remote|settings:remote" "settings-your-data|settings:your-data"
      "login-qr|fixture:device-code-pairing")
    token && ACCESS_TOKEN=$ACCESS_TOKEN python3 "$TRUSTED/scripts/apple-wall/seed-playlist.py" >&2 || log "playlist seed failed"
    designs+=("playlist-detail|playlist-detail" "home--focus-second-rail|home-rail2" "profiles--add|profiles-add")
    [[ $DEVICE == tvos ]] && designs+=("search--keyboard|search-keyboard") # macOS has no on-screen keyboard (hardware keys)
    film=$(node --input-type=module -e 'import(process.argv[1]).then((m) => console.log(m.MOVIES[0].title))' "$SRC/scripts/parity/static/catalogue.mjs" 2>/dev/null || true)
    [[ -z $film ]] || designs+=("player-controls|player:$film" "player|player:$film:hidden")
    [[ $DEVICE == macos ]] && designs+=("settings|settings") # the suite's key path ends on Home on macOS
    [[ -z $artist ]] || designs+=("music-detail|detail:artist:$artist")
    [[ $DEVICE == tvos ]] || designs+=("settings-home|settings:home") # tvOS hides Customise Home (TVSettingsView.visibleSections)
    [[ $DEVICE == macos ]] || designs+=("settings-request-latency|settings:latency") # macOS hides Request latency
    for theme in ${THEMES:-dark light}; do
      mkdir -p "$OUT/$theme"; restart_sim
      for pair in "${designs[@]}"; do
        id=${pair%%|*}; route=${pair#*|}; f="$OUT/$theme/$id.png"
        for attempt in 1 2 3; do
          if [[ $route == fixture:* ]]; then ACCESS_TOKEN= launch "$theme" "$route" || true; else ACCESS_TOKEN=1 launch "$theme" "$route" || true; fi
          sleep 14
          if shot "$f" && [[ $(stat -f %z "$f") -gt 20000 ]]; then log "captured $theme/$id"; break; fi
          rm -f "$f"; log "no usable frame for $theme/$id (attempt $attempt)"; restart_sim
        done
      done
    done
    printf '{"branch":"%s","sha":"%s","pr":null,"captured_at":"%s","runner":"github-hosted","design":true}\n' \
      "$REF" "$(git -C "$SRC" rev-parse HEAD)" "$(date -u +%FT%TZ)" > "$OUT/build.json"
    ACCESS_TOKEN= launch dark || true
    exit 0
  fi
  for theme in ${THEMES:-dark light}; do
    mkdir -p "$OUT/$theme"; restart_sim # the runner swaps hard: a fresh simulator per theme keeps SimLaunchHost alive
    bad=
    for pair in $SCREENS; do
      id=${pair%%:*}; route=${pair#*:}; f="$OUT/$theme/$id.png"
      for attempt in 1 2; do
        ACCESS_TOKEN=1 launch "$theme" "$route" || true
        sleep 14
        if shot "$f" && [[ $(stat -f %z "$f") -gt 20000 ]]; then bad=; break; fi
        bad="$theme/$id"; rm -f "$f"; log "no usable frame for $bad (attempt $attempt)"; restart_sim
      done
      [[ -z $bad ]] || break
      log "captured $theme/$id"
    done
    if [[ -z $bad ]]; then
      [[ $(stat -f %z "$OUT/$theme/home.png") -gt 150000 ]] || bad="$theme/home too plain: an error or signed-out screen"
      # An app stuck on one screen (sign-in, error) gives identical frames.
      [[ $(shasum "$OUT/$theme"/*.png | awk '{print $1}' | sort -u | wc -l) -ge 3 ]] || bad="$theme frames nearly identical"
    fi
    if [[ -n $bad ]]; then
      log "theme $theme rejected: $bad"
      # Dark is the base: without it nothing is published. A missing light theme only drops the light set.
      if [[ $theme == dark || ${THEMES:-dark light} != *" "* ]]; then rejected; exit 1; fi
      rm -rf "$OUT/$theme"
    fi
  done
  printf '{"branch":"%s","sha":"%s","pr":null,"captured_at":"%s","runner":"github-hosted"}\n' \
    "$REF" "$(git -C "$SRC" rev-parse HEAD)" "$(date -u +%FT%TZ)" > "$OUT/build.json"
  # Back to Home, dark, for the stream.
  ACCESS_TOKEN= launch dark || true ;;
stream)
  : "${STREAM_BIND:?}" "${PLAYARR_VNC_PASSWORD:?}" "${DEADLINE:?}"
  frame="$WORK/frame.jpg"; health="$WORK/health.txt"
  # Streams show the app's own saved session on Home, whatever state a capture left it in (macOS has no saved session).
  if [[ $KIND != macos ]]; then ACCESS_TOKEN= launch dark; sleep 20; fi
  if [[ $DEVICE == tvos || $DEVICE == iphone ]]; then
    python3 "$TRUSTED/scripts/sim-vnc/sim_vnc.py" --udid "$UDID" --bind "$STREAM_BIND" --port "$PORT" --source simctl --no-keys --fps 5 \
      --metrics-file "$health" > "$WORK/vnc.log" 2>&1 &
  else
    echo "starting" > "$health"
    # macOS: the app may not be running (a rejected capture leaves it closed): launch it, then wait for its first snapshot
    [[ $KIND == macos ]] && { ACCESS_TOKEN=$(token) launch dark || true; sleep 20; }
    for _ in $(seq 1 12); do shot "$frame" && break; sleep 5; done
    [[ -s $frame ]] || { log "no first frame"; exit 1; }
    python3 "$TRUSTED/scripts/sim-vnc/sim_vnc.py" --bind "$STREAM_BIND" --port "$PORT" --frame-file "$frame" --fps 2 --no-keys \
      --metrics-file "$health" > "$WORK/vnc.log" 2>&1 &
  fi
  VNC=$!; sleep 3; kill -0 $VNC || { log "VNC server did not start"; tail -n 5 "$WORK/vnc.log"; exit 1; }
  log "streaming on port $PORT until $(date -u -r "$DEADLINE" +%FT%TZ)"
  dispatched=0; last_launch=$(date +%s)
  while kill -0 $VNC 2>/dev/null && [[ $(date +%s) -lt $DEADLINE ]]; do
    if [[ $DEVICE == ipad || $DEVICE == macos ]]; then
      tmp="$WORK/frame.tmp.jpg"; if shot "$tmp"; then mv "$tmp" "$frame"; fi
    fi
    { echo "time $(date -u +%FT%TZ)"; echo "device $DEVICE"; } > "$health.tmp"; mv "$health.tmp" "$health"
    # Chain: start the successor run early so it is up before this one ends (6 h cap per hosted job).
    if [[ $dispatched == 0 && -n ${DISPATCH_AT:-} && $(date +%s) -ge $DISPATCH_AT ]]; then
      if bash -c "$CHAIN_CMD"; then dispatched=1; log "successor dispatched"; else log "successor dispatch failed, retrying"; DISPATCH_AT=$(( $(date +%s) + 60 )); fi
    fi
    # A signed-in token for the macOS app only lives about 15 minutes: relaunch it every 10.
    if [[ $DEVICE == macos && $(( $(date +%s) - last_launch )) -gt 600 ]]; then ACCESS_TOKEN= launch dark || true; last_launch=$(date +%s); sleep 15; fi
    sleep 1
  done
  kill $VNC 2>/dev/null || true; log "stream ended" ;;
*) echo "unknown command $cmd" >&2; exit 2 ;;
esac
