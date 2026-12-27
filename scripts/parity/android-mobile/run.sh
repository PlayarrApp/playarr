#!/usr/bin/env bash
# One command for the Android phone or tablet parity run on the static server (both themes), then score and publish.
#   PARITY_LEGEND_ROOT=<legend evidence root> PARITY_OUT=<scratch dir> scripts/parity/android-mobile/run.sh <phone|tablet> [screen...]
# Needs the emulator booted headless and signed in (emu-setup.sh, signin.sh) and the sideload debug APK installed.
# Defaults: all 15 screens (the player-controls screen plays the 60 s clip and pauses it at 2 s). Captures land in
# PARITY_EMU_UNIT: the emulator's systemd user unit (phone: playarr-android-phone.service); the unit is restarted when its memory is high.
# $PARITY_OUT/<device>/{dark,light}, are scored against <legend>/android-<device>/web, and replace <legend>/android-<device>/dev
# (old PNGs removed, JSON kept) with a build.json. PARITY_PUBLISH=0 scores only.
# PARITY_THEMES="Dark" (or "Light") runs one theme, so two emulators can share a run (each with its own PARITY_OUT and PARITY_PUBLISH=0).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../android-env.sh"
dev=${1:?phone or tablet}; shift
case $dev in
  phone) cap=$here/phone/cap.sh; export ANDROID_SERIAL=${ANDROID_SERIAL:-emulator-5562} ;;
  tablet) cap=$here/tablet/cap.sh; export ANDROID_SERIAL=${ANDROID_SERIAL:-emulator-5568} ;;
  *) echo "device must be phone or tablet" >&2; exit 2 ;;
esac
legend=${PARITY_LEGEND_ROOT:?legend evidence root required}/android-$dev
out=${PARITY_OUT:?scratch output dir required}/$dev
screens=("$@"); [ ${#screens[@]} -gt 0 ] || screens=(home movies series music calendar-month calendar-week calendar-agenda search film-detail series-detail settings filters profiles player-controls actions calendar-link)
adb -s "$ANDROID_SERIAL" shell pm list packages io.playarr.mobile 2>/dev/null | grep -q 'package:io.playarr.mobile$' || { echo "io.playarr.mobile is not installed on $ANDROID_SERIAL: install the sideload debug APK and run signin.sh" >&2; exit 2; }
eval "$(node "$here/../parity-config.mjs" --shell)"
export PARITY_CLOCK
failed=0
# Clear both themes, also for a one-theme run: the checks and scores below read both directories.
rm -rf "$out/dark" "$out/light"
for t in ${PARITY_THEMES:-Dark Light}; do
  d=$out/$(echo "$t" | tr A-Z a-z); mkdir -p "$d"
  # The swiftshader emulator leaks host memory per launch (emu-recycle.sh): capture in chunks of 5 screens and recycle in between.
  for ((i = 0; i < ${#screens[@]}; i += 5)); do
    "$here/emu-recycle.sh" "${PARITY_EMU_UNIT:-}" "$ANDROID_SERIAL" "${PARITY_EMU_MAX_GIB:-5}" || echo "emu-recycle failed, continuing"
    "$cap" "$d" "$t" "${screens[@]:i:5}" || failed=1
  done
done
[ "$failed" = 0 ] || { echo "some screens were not captured (see FAIL above): nothing is scored or published" >&2; exit 4; }
mkdir -p "$out"
python3 -I "$here/distinct.py" "$out" || { echo "two screens captured identically (wrong scene): fix the capture route" >&2; exit 3; }
node "$here/score.mjs" "$legend/web" "$out" --json "$out/scores.json"
# Layout score (docs/parity/LAYOUT.md) per screen and theme, from the layout JSON captured with each screenshot.
for t in dark light; do for f in "$out/$t/layout/"*.json; do
  [ -f "$f" ] || continue; id=$(basename "$f" .json)
  node "$here/../layout-score.mjs" --ref "$legend/web/layout/$t/$id.json" --device "$f" --role-alias link=button --role-alias img=image --json | python3 -I -c "import json,sys; d=json.load(sys.stdin); print('$t', '$id', d['score'], d['equal'], '/', d['total'])" || true
done; done | tee "$out/layout-scores.txt"
[ "${PARITY_PUBLISH:-1}" = 1 ] || exit 0
# Publishing replaces both theme sets, so a one-theme run never publishes.
case " ${PARITY_THEMES:-Dark Light} " in *" Dark "*) ;; *) echo "PARITY_THEMES has one theme: not published" >&2; exit 0;; esac
case " ${PARITY_THEMES:-Dark Light} " in *" Light "*) ;; *) echo "PARITY_THEMES has one theme: not published" >&2; exit 0;; esac
sha=$(git -C "$here" rev-parse HEAD); branch=$(git -C "$here" rev-parse --abbrev-ref HEAD)
pr=${PARITY_PR:-$(gh pr list --repo PlayarrApp/playarr --head "$branch" --state all --json number --jq '.[0].number' 2>/dev/null)}
case "$pr" in ''|*[!0-9]*) pr=null;; esac
mkdir -p "$legend/dev/light"
rm -f "$legend/dev/"*.png "$legend/dev/light/"*.png
cp "$out/dark/"*.png "$legend/dev/"; cp "$out/light/"*.png "$legend/dev/light/"
rm -rf "$legend/dev/layout"; for t in dark light; do mkdir -p "$legend/dev/layout/$t"; cp "$out/$t/layout/"*.json "$legend/dev/layout/$t/" 2>/dev/null || true; done
cp "$out/scores.json" "$legend/dev/scores.json"; cp "$out/layout-scores.txt" "$legend/dev/layout-scores.txt" 2>/dev/null || true
for d in "$legend/dev" "$legend/dev/light"; do
  printf '{"branch":"%s","sha":"%s","pr":%s,"captured_at":"%s","server":"static server"}\n' "$branch" "$sha" "$pr" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$d/build.json"
done
echo "published to the legend dir ($dev)"
