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

# The pid file outlives a killed container and its pid can be reused: the process must still be this AVD's emulator.
running() { [ -f "$pidfile" ] && tr '\0' ' ' 2>/dev/null <"/proc/$(cat "$pidfile")/cmdline" | grep -q -- "-avd $name "; }
stop() {
  running || { rm -f "$pidfile"; return 0; }
  timeout 20 adb shell sync >/dev/null 2>&1 || true # a kill right after an install loses the installed app
  timeout 20 adb emu kill >/dev/null 2>&1 || true
  for _ in $(seq 30); do running || break; sleep 1; done
  if running; then kill -9 "$(cat "$pidfile")"; fi
  rm -f "$pidfile" "$avd"/*.lock
}
start() {
  : "${ANDROID_HOME:?android-emu: set ANDROID_HOME to an SDK with a system image}"
  if running; then echo "android-emu: $serial already runs"; else launch; fi
  wait_boot
}
launch() {
  local n=0 # adb can list a stopped emulator for a few seconds
  while [ "$(timeout 10 adb get-state 2>/dev/null)" = device ]; do
    n=$((n + 1)); [ $n -lt 10 ] || { echo "android-emu: another emulator already uses $serial" >&2; exit 2; }; sleep 1
  done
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
  # Keep the previous log: it is the only evidence of why an emulator process exited.
  [ ! -s "$home/$name.log" ] || mv "$home/$name.log" "$home/$name.previous.log"
  nohup emulator -avd "$name" -port "$port" -no-window -no-audio -no-boot-anim -no-snapshot -no-metrics -gpu swiftshader_indirect \
    -cores "${PARITY_EMU_CORES:-4}" -memory "${PARITY_EMU_RAM_MB:-3072}" >"$home/$name.log" 2>&1 </dev/null &
  echo $! >"$pidfile"
  for _ in $(seq 20); do running && return 0; sleep 0.5; done # until the new process has replaced the shell
}
wait_boot() {
  for _ in $(seq 120); do
    running || break
    if [ "$(timeout 10 adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; then
      # The emulator rounds an odd panel width up (719 becomes 720): pin the size the references use.
      adb shell wm size "${w}x$h" >/dev/null; adb shell wm density "$dpi" >/dev/null
      echo "android-emu: $serial booted"; return 0
    fi
    sleep 3
  done
  echo "android-emu: $serial did not boot (log: $home/$name.log)" >&2; tail -n 20 "$home/$name.log" >&2; stop; exit 1
}
case $action in
  start) start ;;
  stop) stop ;;
  restart) stop; start ;;
  *) echo "action must be start, restart or stop" >&2; exit 2 ;;
esac
