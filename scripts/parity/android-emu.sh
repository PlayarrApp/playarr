#!/usr/bin/env bash
# Run a headless parity emulator without a systemd user unit (a container or toolset pod, or a plain shell).
#   android-emu.sh <tv|phone> start|restart|stop
# tv: 1920x1080 Android TV on emulator-5560. phone: 719x1558 at 295 dpi (390 CSS px wide) on emulator-5562.
# `start` creates the AVD when it is missing, boots it and waits; app data and the sign-in survive a restart.
# Env: ANDROID_HOME (android-env.sh), PARITY_EMU_HOME (AVDs, logs and pid files, default ~/.cache/playarr-parity-emu),
# PARITY_EMU_IMAGE (system image directory below $ANDROID_HOME), PARITY_EMU_CORES (4), PARITY_EMU_RAM_MB (3072).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/android-env.sh"
dev=${1:?tv or phone}; action=${2:?start, restart or stop}
case $dev in
  tv) port=5560 w=1920 h=1080 dpi=320 image=system-images/android-36/android-tv/x86_64 tag=android-tv dpad=yes ;;
  phone) port=5562 w=719 h=1558 dpi=295 image=system-images/android-35/google_apis/x86_64 tag=google_apis dpad=no ;;
  *) echo "device must be tv or phone" >&2; exit 2 ;;
esac
image=${PARITY_EMU_IMAGE:-$image}; serial=emulator-$port; name=parity_$dev
home=${PARITY_EMU_HOME:-$HOME/.cache/playarr-parity-emu}; avd=$home/avd/$name.avd; pidfile=$home/$name.pid
export ANDROID_AVD_HOME=$home/avd ANDROID_SERIAL=$serial

running() { [ -f "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null; }
stop() {
  running || { rm -f "$pidfile"; return 0; }
  timeout 20 adb shell sync >/dev/null 2>&1 || true # a kill right after an install loses the installed app
  timeout 20 adb emu kill >/dev/null 2>&1 || true
  for _ in $(seq 30); do running || break; sleep 1; done
  if running; then kill -9 "$(cat "$pidfile")"; fi
  rm -f "$pidfile" "$avd"/*.lock
}
start() {
  if running; then echo "android-emu: $serial already runs"; return 0; fi
  [ -d "$ANDROID_HOME/$image" ] || { echo "android-emu: no system image at $ANDROID_HOME/$image" >&2; exit 2; }
  mkdir -p "$avd"
  printf 'avd.ini.encoding=UTF-8\npath=%s\ntarget=android\n' "$avd" >"$home/avd/$name.ini"
  [ -f "$avd/config.ini" ] || cat >"$avd/config.ini" <<INI
AvdId=$name
PlayStore.enabled=false
abi.type=x86_64
avd.ini.displayname=$name
disk.dataPartition.size=6G
fastboot.forceColdBoot=yes
hw.audioInput=no
hw.audioOutput=no
hw.camera.back=none
hw.camera.front=none
hw.cpu.arch=x86_64
hw.dPad=$dpad
hw.gpu.enabled=yes
hw.gpu.mode=swiftshader_indirect
hw.keyboard=yes
hw.lcd.density=$dpi
hw.lcd.height=$h
hw.lcd.width=$w
hw.mainKeys=no
hw.ramSize=${PARITY_EMU_RAM_MB:-3072}
image.sysdir.1=$image/
showDeviceFrame=no
tag.id=$tag
vm.heapSize=384
INI
  nohup emulator -avd "$name" -port "$port" -no-window -no-audio -no-boot-anim -no-snapshot -no-metrics -gpu swiftshader_indirect \
    -cores "${PARITY_EMU_CORES:-4}" -memory "${PARITY_EMU_RAM_MB:-3072}" >"$home/$name.log" 2>&1 </dev/null &
  echo $! >"$pidfile"
  for _ in $(seq 120); do
    if [ "$(timeout 10 adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; then
      # The emulator rounds an odd panel width up (719 becomes 720): pin the size the references use.
      adb shell wm size "${w}x$h" >/dev/null; adb shell wm density "$dpi" >/dev/null
      echo "android-emu: $serial booted"; return 0
    fi
    running || break
    sleep 3
  done
  echo "android-emu: $serial did not boot (log: $home/$name.log)" >&2; tail -n 20 "$home/$name.log" >&2; exit 1
}
case $action in
  start) start ;;
  stop) stop ;;
  restart) stop; start ;;
  *) echo "action must be start, restart or stop" >&2; exit 2 ;;
esac
