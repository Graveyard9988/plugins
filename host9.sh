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
adb shell am start -W -a android.intent.action.VIEW -d 'tg://socks?server=127.0.0.1\&port=1080' -p "$app"
sleep 5
adb shell uiautomator dump /sdcard/ui.xml && adb shell cat /sdcard/ui.xml | grep -oE '(text|content-desc)="[^"]+"' | head -60
adb logcat -b crash -d | tail -30
