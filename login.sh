set -eu
app=ua.entaytion.entinygram
"$ANDROID_HOME/emulator/emulator" -accel-check
adb shell getprop ro.product.cpu.abilist
export PATH="$ANDROID_HOME/build-tools/35.0.0:$PATH"
unzip -o host.apk assets/countries.txt
printf "\n999;FT;Test Network;XXX XXXX\n" >>assets/countries.txt
zip -d host.apk "META-INF/*.RSA" "META-INF/*.SF" "META-INF/MANIFEST.MF" || true
zip -q host.apk assets/countries.txt
zipalign -f 4 host.apk lab.apk
apksigner sign --ks probe/key.jks --ks-pass pass:android lab.apk
adb shell svc wifi disable
adb shell svc data disable
adb install --no-streaming lab.apk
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
def click(ns,*labels):
 for n in ns:
  if label(n).lower() in labels:
   tap(n);return True
 return False
def key(k):subprocess.run(['adb','shell','input','keyevent',k],check=True)
def enter(t):subprocess.run(['adb','shell','input','text',t],check=True)
def backend(ns):return any(n.get('checked')=='true' and n.get('package')==app for n in ns)
if not backend(ns):
 assert click(ns,'test backend')
 ns=nodes()
print('Backend selection',[(n.get('class'),n.get('checked'),n.get('selected'),n.get('bounds')) for n in ns if label(n)=='Test Backend' or n.get('checkable')=='true'])
assert backend(ns),'No confirmed Test Backend selection'
import secrets
fields=[n for n in ns if n.get('class')=='android.widget.EditText' and n.get('package')==app]
assert len(fields)==2
tap(fields[0])
key('KEYCODE_MOVE_END')
for _ in range(4):key('KEYCODE_DEL')
number='999663'+str(1000+secrets.randbelow(9000))
for digit in number:key('KEYCODE_'+digit)
ns=nodes()
assert backend(ns)
values=[re.sub(r'\D','',n.get('text','')) for n in ns if n.get('class')=='android.widget.EditText' and n.get('package')==app]
print('Test UI length',list(map(len,values)), 'matches reserved number', ''.join(values)==number)
assert ''.join(values)==number
assert click(ns,'done')
subprocess.run(["adb","shell","svc","wifi","enable"],check=True)
subprocess.run(["adb","shell","svc","data","enable"],check=True)
sent=False
for i in range(23):
 ns=nodes()
 names=[label(n).lower() for n in ns if n.get('package')==app]
 known=['yes','edit','continue','next','done','enter code','verification code','phone verification','your phone number','first name','first name (required)','last name','start messaging','ok','allow','chats','open navigation menu','new message','search','settings','plugins','your name','profile info','not now','skip','agree','sign up']
 print('Test UI',i,[k for k in known if k in names],len(ns))
 deny=next((n for n in ns if n.get('resource-id','').endswith((':id/permission_deny_button',':id/permission_deny_and_dont_ask_again_button'))),None)
 if deny is not None:tap(deny);continue
 print('Test UI hints',[word for word in ('calls','allow','permissions','sms','phone','telegram','code','privacy','terms','password','country','number','network','invalid','limit','too many','waiting','connection','error','connecting','name','sign up','contacts','logged','proxy','welcome') if any(word in k for k in names)])
 if 'continue' in names and not any('terms' in k or 'privacy policy' in k for k in names):click(ns,'continue');continue
 if 'yes' in names and 'edit' in names:click(ns,'yes');continue
 if any(k in names for k in ('chats','open navigation menu','new message','search')):print('Test home visible');break
 if any('first name' in k for k in names):
  print('Test registration page')
  enter('RecorderQA')
  click(ns,'done','next','continue')
  continue
 if sent and "enter code" in names:print("lengths",[len(n.get("text","")) for n in ns if n.get("class")=="android.widget.EditText"],[k for k in ("wrong","invalid","expired","incorrect","try again","limit") if any(k in s for s in names)])
 if sent and any("wrong" in k for k in names):break
 if not sent and "enter code" in names:
  fields=[n for n in ns if n.get("class")=="android.widget.EditText"]
  print("Code fields",len(fields))
  table=subprocess.check_output(["adb","shell","ss -nt"],text=True)
  print("Test DC observed",[(dc,ip in table) for dc,ip in enumerate(["149.154.175.40","149.154.167.40","149.154.175.117"],1)])
  sent=True
  assert len(fields)==5
  assert any(number in re.sub(r"\D","",s) for s in names),"Displayed test number mismatch"
  assert "149.154.175.117" in table
  time.sleep(2)
  for i in range(4):key("KEYCODE_3");time.sleep(0.4)
  partial=nodes()
  digits=[n.get("text","") for n in partial if n.get("class")=="android.widget.EditText"]
  print("matching prefix",digits==["3"]*4+[""],[len(v) for v in digits])
  assert digits==["3"]*4+[""]
  key("KEYCODE_3")
  continue
 if 'your phone number' in names and i>=20:break
 if click(ns,'not now','skip','later'):continue
 if "ok" in names:print("Dialog error", [v for v in ("invalid","limit","banned","expired","error","network") if any(v in k for k in names)]);break
PY
adb logcat -d | grep -Eo "PHONE_CODE_INVALID|PHONE_CODE_EXPIRED|FLOOD_WAIT|SESSION_PASSWORD_NEEDED|PHONE_NUMBER_UNOCCUPIED|AUTH_RESTART|API_ID_INVALID" |sort -u || true
adb shell am start -W -a android.intent.action.VIEW -d 'tg://entinyPlugins/' -p "$app"
sleep 5
adb shell uiautomator dump /sdcard/ui.xml
adb exec-out cat /sdcard/ui.xml | python3 -c 'import sys,xml.etree.ElementTree as e
a=[n.get("text","").lower() for n in e.fromstring(sys.stdin.read()).iter("node")]
print("Plugin settings:",[s for s in ["plugins","developer mode","inugram","repositories","your phone number","start messaging","enable plugins"] if s in a])
assert "plugins" in a or "inugram" in a'
