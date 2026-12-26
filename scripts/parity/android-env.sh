# Sourced by every Android parity script: puts the SDK's adb and emulator first on PATH. The SDK is $ANDROID_HOME, else $ANDROID_SDK_ROOT,
# else /opt/android-sdk (container images), else ~/Android/Sdk (Android Studio's default). When none has adb, the one on PATH is used.
for _sdk in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" /opt/android-sdk "$HOME/Android/Sdk"; do
  if [ -n "$_sdk" ] && [ -x "$_sdk/platform-tools/adb" ]; then
    export ANDROID_HOME="$_sdk" PATH="$_sdk/platform-tools:$_sdk/emulator:$PATH"; break
  fi
done
unset _sdk
[ -n "${ANDROID_HOME:-}" ] && [ ! -x "$ANDROID_HOME/platform-tools/adb" ] && unset ANDROID_HOME # the node drivers then use adb from PATH
command -v adb >/dev/null || { echo "adb not found: set ANDROID_HOME or put platform-tools on PATH" >&2; exit 2; }
