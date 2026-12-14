#!/usr/bin/env bash
# Install and open a release APK on a connected emulator; submits nothing.
set -euo pipefail
package=au.edu.monash.citizenflood; mkdir -p smoke
shot() { # save a screenshot and its accessibility tree
  adb exec-out screencap -p > "smoke/$1.png"
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null && adb pull /sdcard/ui.xml "smoke/$1.xml" >/dev/null
}
tap() { # tap the control with this accessibility label on the last saved screen
  python3 - "$1" "smoke/$2.xml" <<'PY' | xargs adb shell input tap
import re, sys, xml.etree.ElementTree as ET
node = next(n for n in ET.parse(sys.argv[2]).iter() if n.get("content-desc", "").startswith(sys.argv[1]))
x1, y1, x2, y2 = map(int, re.findall(r"\d+", node.get("bounds")))
print((x1 + x2) // 2, (y1 + y2) // 2)
PY
  sleep 5
}
# The slow emulator's own launcher may hang; its dialog must not cover the app.
adb shell settings put global hide_error_dialogs 1
adb shell settings put global sysui_demo_allowed 1
adb shell am broadcast -a com.android.systemui.demo -e command notifications -e visible false >/dev/null
adb install "$1"; adb logcat -c
adb shell monkey -p "$package" -c android.intent.category.LAUNCHER 1 >/dev/null
sleep 30
shot launch
tap "New report" launch
shot report
adb logcat -d > smoke/logcat.txt
adb shell pidof "$package"
! grep -E "FATAL EXCEPTION|E/flutter|E flutter" smoke/logcat.txt
