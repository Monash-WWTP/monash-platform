#!/usr/bin/env bash
# Install and open a release APK on a connected emulator; submits nothing.
set -euo pipefail
package=au.edu.monash.citizenflood; mkdir -p smoke
adb install "$1"; adb logcat -c
adb shell monkey -p "$package" -c android.intent.category.LAUNCHER 1 >/dev/null
sleep 25
adb exec-out screencap -p > smoke/launch.png
adb shell uiautomator dump /sdcard/ui.xml >/dev/null && adb pull /sdcard/ui.xml smoke/ui.xml >/dev/null
adb logcat -d > smoke/logcat.txt
adb shell pidof "$package"
! grep -E "FATAL EXCEPTION|E/flutter|E flutter" smoke/logcat.txt
