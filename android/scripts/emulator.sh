#!/usr/bin/env bash
# Always use a new AVD. Never change display settings on an attached device.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${ANDROID_HOME:?Set ANDROID_HOME first}"
export PATH="$ANDROID_HOME/emulator:$ANDROID_HOME/platform-tools:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"
arch=x86_64
if [[ "$(uname -m)" == arm64 ]]; then arch=arm64-v8a; fi
# No Play Services dependencies. Use the plain Android image so Google setup
# and account dialogs cannot steal focus from system key events on cold boot.
image="system-images;android-35;default;$arch"
sdkmanager --sdk_root="$ANDROID_HOME" --install emulator platform-tools "$image"
export ANDROID_AVD_HOME
ANDROID_AVD_HOME=$(mktemp -d)
port=5584
if adb devices | grep -q "^emulator-$port"; then echo "Emulator port $port already occupied"; exit 1; fi
echo no | avdmanager create avd --name turniere --package "$image" --device pixel_6
mkdir -p captures
emulator -avd turniere -port "$port" -no-window -no-audio -no-snapshot -no-boot-anim -gpu swiftshader_indirect >captures/emulator.log 2>&1 &
pid=$!
cleanup() {
  kill "$pid" 2>/dev/null || true
  wait "$pid" || true
  avdmanager delete avd -n turniere || true
  rmdir "$ANDROID_AVD_HOME" || true
}
trap cleanup EXIT
export ANDROID_SERIAL="emulator-$port"
for i in {1..180}; do
    if ! kill -0 "$pid"; then tail -40 captures/emulator.log; exit 1; fi
    if [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == 1 ]]; then break; fi
    sleep 2
done
[[ "$(adb shell getprop sys.boot_completed | tr -d '\r')" == 1 ]]
adb shell svc power stayon true
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard
adb shell input keyevent KEYCODE_HOME
# Wait for the launcher as well as boot_completed before resizing the display.
for i in {1..60}; do
    if adb shell dumpsys window | grep -iE 'mCurrentFocus=.*launcher' >/dev/null; then break; fi
    sleep 1
done
adb shell dumpsys window | grep -iE 'mCurrentFocus=.*launcher'
for scale in window_animation_scale transition_animation_scale; do
    adb shell settings put global "$scale" 0
done
# Keep Compose motion enabled so screen changes run through their real transitions.
adb shell settings put global animator_duration_scale 1
adb install -r -t app/build/outputs/apk/debug/app-debug.apk
adb install -r -t app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk
for device in phone tablet; do
    if [[ "$device" == phone ]]; then
        adb shell wm size 1080x1920
        adb shell wm density 420
    else
        adb shell wm size 1440x2560
        adb shell wm density 280
    fi
    adb shell settings put system accelerometer_rotation 0
    adb shell settings put system user_rotation 0
    for lang in en de; do
        options=()
        expected=10
        if [[ "$lang" == de ]]; then
            options=(-e class 're.turnie.CompanionTest#storeListing')
            expected=1
        fi
        adb shell pm clear re.turnie.debug
        log="captures/$device-$lang.log"
        if ! adb shell am instrument -w -e locale "$lang" ${options[@]+"${options[@]}"} re.turnie.debug.test/androidx.test.runner.AndroidJUnitRunner | tee "$log" ||
            ! grep -Eq "OK \\($expected tests?\\)" "$log"; then
            adb shell dumpsys window > "captures/$device-$lang-windows.log"
            adb logcat -d -t 1500 > "captures/$device-$lang-logcat.log"
            exit 1
        fi
        mkdir -p "captures/$device/$lang"
        for scene in 01-team 02-groups 03-playoffs 04-matches-dark; do
            adb exec-out run-as re.turnie.debug cat "files/listing/$lang/$scene.png" > "captures/$device/$lang/$scene.png"
        done
    done
done
java -Djava.awt.headless=true scripts/PlayGraphics.java
python3 scripts/package.py
