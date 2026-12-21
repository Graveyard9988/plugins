set -eu
app=ua.entaytion.entinygram
"$ANDROID_HOME/emulator/emulator" -accel-check
adb shell getprop ro.product.cpu.abilist
adb install --no-streaming host.apk
adb shell input keyevent 82
adb shell am start -W -n "$app"/org.telegram.ui.LaunchActivity
sleep 15
adb shell pidof "$app" || { adb logcat -b crash -d | tail -60; exit 1; }
adb shell dumpsys activity activities | grep mResumedActivity || true
adb shell am broadcast -a desu.inugram.plugins.DEV -p "$app" --es cmd ping
dump() {
 adb shell uiautomator dump /sdcard/window.xml
 adb exec-out cat /sdcard/window.xml >window.xml
 python3 - <<'PY'
import xml.etree.ElementTree as e
for n in e.parse('window.xml').iter('node'):
 s=n.get('text') or n.get('content-desc')
 if s:print(s[:80],n.get('bounds'))
PY
}
dump
for uri in tg://entinyPlugins/ tg://entinySettings/;do
 adb shell am start -W -a android.intent.action.VIEW -d "$uri" -p "$app"
 sleep 4
 dump || true
done
