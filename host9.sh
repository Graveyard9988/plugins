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
python3 - <<'PY'
import xml.etree.ElementTree as e, re, subprocess, time
app='ua.entaytion.entinygram'
def tap(n):
 x,y,a,b=map(int,re.findall(r'\d+',n.get('bounds')))
 subprocess.run(['adb','shell','input','tap',str((x+a)//2),str((y+b)//2)],check=True)
def nodes():
 time.sleep(3)
 subprocess.run(['adb','shell','uiautomator','dump','/sdcard/window.xml'],check=True)
 return list(e.fromstring(subprocess.check_output(['adb','exec-out','cat','/sdcard/window.xml'])).iter('node'))
def label(n):return n.get('text') or n.get('content-desc') or ''
first=list(e.parse('window.xml').iter('node'))
tap(next(n for n in first if n.get('package')==app and label(n)=='Start Messaging'))
for _ in range(8):
 ns=nodes()
 print('Screen:',[label(n)[:65] for n in ns if label(n) and n.get('class')!='android.widget.EditText'][:30])
 if any(label(n).startswith('Please allow Telegram to receive calls') for n in ns):
  tap(next(n for n in ns if label(n)=='Continue'));continue
 deny=next((n for n in ns if n.get('resource-id','').endswith((':id/permission_deny_button',':id/permission_deny_and_dont_ask_again_button'))),None)
 if deny is not None:tap(deny);continue
 skip=next((n for n in ns if n.get('package')==app and label(n).lower() in ('not now','skip','later')),None)
 if skip is not None:tap(skip);continue
 if any(n.get('package')==app and n.get('class')=='android.widget.EditText' for n in ns) and not any(label(n)=='Start Messaging' for n in ns):
  print('PASS Start Messaging opened login form')
  break
else:raise SystemExit('Login form not reached')
PY
adb shell am broadcast -a desu.inugram.plugins.DEV -p "$app" --es cmd ping
adb shell am start -W -a android.intent.action.VIEW -d 'tg://entinyPlugins/' -p "$app"
sleep 3
dump
unzip -p host.apk 'classes*.dex' | strings | grep -Ei 'testbackend|testserver|testaccount|test backend|test server|test dc|testdc' | sort -u | head -25 || true
cat >sink.py <<'PY'
import socket,threading,time
def handle(c):
 with c:
  c.settimeout(8)
  if c.recv(1)==b'\x05':
   print('SOCKS5 hello',flush=True)
   time.sleep(3)
   c.sendall(b'\x05\xff')
with socket.create_server(('127.0.0.1',11080)) as s:
 while True:
  c,_=s.accept()
  threading.Thread(target=handle,args=(c,),daemon=True).start()
PY
python3 sink.py >requests.log 2>sink.err </dev/null &
sink=$!
trap 'kill "$sink" 2>/dev/null || true' EXIT
adb reverse tcp:11080 tcp:11080
adb shell am start -W -a android.intent.action.VIEW -d 'tg://socks?server=127.0.0.1\&port=11080' -p "$app"
sleep 5
dump
python3 - <<'PY'
import xml.etree.ElementTree as e,subprocess,re
for n in e.parse('window.xml').iter('node'):
 if n.get('content-desc')=='Connect Proxy' or n.get('text')=='Connect Proxy':
  x,y,a,b=map(int,re.findall(r'\d+',n.get('bounds')))
  subprocess.run(['adb','shell','input','tap',str((x+a)//2),str((y+b)//2)],check=True)
  break
else:raise Exception('Missing Connect Proxy')
PY
sleep 8
dump || true
echo "Before restart $(wc -l <requests.log)"
adb shell am force-stop "$app"
sleep 5
count=$(wc -l <requests.log)
adb shell am start -W -n "$app"/org.telegram.ui.LaunchActivity
sleep 15
dump || true
echo "After restart $(wc -l <requests.log)"
adb shell pidof "$app"
adb logcat -b crash -d | tail -25
test "$(wc -l <requests.log)" -gt "$count"
echo 'PASS host resumed SOCKS5 after restart'
