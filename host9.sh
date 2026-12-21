set -eu
app=ua.entaytion.entinygram
"$ANDROID_HOME/emulator/emulator" -accel-check
adb shell getprop ro.product.cpu.abilist
bt="$ANDROID_HOME/build-tools/35.0.0"
mkdir -p assets
unzip -p host.apk assets/countries.txt >assets/countries.txt
sed -i '1i999;ZZ;Telegram Test;XXX XXXX' assets/countries.txt
zip -q -d host.apk 'META-INF/*.SF' 'META-INF/*.RSA' 'META-INF/*.DSA' 'META-INF/*.EC' 'META-INF/MANIFEST.MF' || true
zip -q host.apk assets/countries.txt
"$bt/zipalign" -P 16 -f 4 host.apk qa.apk
keytool -genkeypair -alias qa -keyalg RSA -keystore qa.jks -storepass testonly -keypass testonly -dname CN=PR9Test -validity 1
"$bt/apksigner" sign --ks qa.jks --ks-pass pass:testonly qa.apk
"$bt/apksigner" verify qa.apk
unzip -p qa.apk assets/countries.txt | grep '^999;'
adb install --no-streaming qa.apk
adb shell svc wifi disable
adb shell svc data disable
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
def backend(ns):return any(n.get('class')=='android.widget.CheckBox' and n.get('checked')=='true' and n.get('package')==app for n in ns)
if not backend(ns):
 assert click(ns,'test backend')
 ns=nodes()
print('Backend selection',[(n.get('class'),n.get('checked'),n.get('selected'),n.get('bounds')) for n in ns if label(n)=='Test Backend' or n.get('checkable')=='true'])
assert backend(ns),'No confirmed Test Backend selection'
import os
number=os.environ.get('TG_TEST_PHONE','').strip().lstrip('+')
if not number:
 raise SystemExit('BLOCKED: TG_TEST_PHONE missing. Only a pre-registered test DC account may be used. No login requested.')
if not re.fullmatch(r'99966[123][0-9]{4}',number):
 raise SystemExit('Expected a reserved Telegram test number')
fields=[n for n in ns if n.get('class')=='android.widget.EditText' and n.get('package')==app]
assert len(fields)==2
tap(fields[0])
key('KEYCODE_MOVE_END')
for _ in range(4):key('KEYCODE_DEL')
for digit in number[:3]:key('KEYCODE_'+digit)
ns=nodes()
fields=[n for n in ns if n.get('class')=='android.widget.EditText' and n.get('package')==app]
tap(fields[1])
for digit in number[3:]:key('KEYCODE_'+digit)
ns=nodes()
assert backend(ns)
values=[re.sub(r'\D','',n.get('text','')) for n in ns if n.get('class')=='android.widget.EditText' and n.get('package')==app]
print('Test UI length',list(map(len,values)), 'matches reserved number', ''.join(values)==number)
print('Test UI country matched',any('Telegram Test' in label(n) for n in ns))
assert values==[number[:3],number[3:]]
assert not any('invalid country code' in label(n).lower() for n in ns)
print('PASS reserved country accepted on test backend')
assert click(ns,'done')
subprocess.run(['adb','shell','svc','wifi','enable'])
subprocess.run(['adb','shell','svc','data','enable'])
time.sleep(8)
sent=False
for i in range(20):
 try:ns=nodes()
 except (e.ParseError,subprocess.CalledProcessError):continue
 names=[label(n).lower() for n in ns if n.get('package')==app]
 known=['yes','edit','continue','next','done','enter code','verification code','phone verification','your phone number','first name','first name (required)','last name','start messaging','ok','allow','chats','open navigation menu','new message','search','settings','plugins','your name','profile info','not now','skip','agree','sign up']
 print('Test UI',sum(n.get('class')=='android.widget.EditText' for n in ns),i,[k for k in known if k in names],len(ns))
 deny=next((n for n in ns if n.get('resource-id','').endswith((':id/permission_deny_button',':id/permission_deny_and_dont_ask_again_button'))),None)
 if deny is not None:tap(deny);continue
 print('Test UI hints',[word for word in ('calls','allow','permissions','sms','phone','telegram','code','privacy','terms','password','country','number','network','invalid','limit','too many','waiting','connection','error','connecting','name','sign up','contacts','logged','proxy','welcome') if any(word in k for k in names)])
 if 'continue' in names and not any('terms' in k or 'privacy policy' in k for k in names):click(ns,'continue');continue
 if 'yes' in names and 'edit' in names:click(ns,'yes');continue
 if any(k in names for k in ('chats','open navigation menu','new message','search')):print('Test home visible');break
 if any('first name' in k for k in names):
  if os.getenv('TG_SANDBOX_SIGNUP')!='1' or not sent:raise SystemExit('BLOCKED: test account not registered')
  print('Test UI registration offered')
  tap(next(n for n in ns if n.get('class')=='android.widget.EditText'))
  enter('ProxyQA')
  click(ns,'done','next')
  os.environ.pop('TG_SANDBOX_SIGNUP')
  continue
 if 'enter code' in names:
  boxes=[n for n in ns if n.get('package')==app and n.get('class')=='android.widget.EditText']
  print('Test UI code field lengths',[len(n.get('text','')) for n in boxes], 'sent',sent)
  if sent:raise SystemExit('BLOCKED: test login did not advance. No retry.')
  if len(boxes)!=5:continue
  sockets=subprocess.check_output(['ss','-Htnp']).decode()
  peers=[l.split()[4].rsplit(':',1)[0] for l in sockets.splitlines() if 'qemu' in l or 'emulator' in l]
  test=[ip for ip in peers if ip in ('149.154.175.40','149.154.167.40','149.154.175.117')]
  print('Test UI network',len(peers),'test DCs',test,'other Telegram',[ip for ip in peers if ip.startswith(('149.154.','91.108.')) and ip not in test])
  if ('149.154.175.40','149.154.167.40','149.154.175.117')[int(number[5])-1] not in test:raise SystemExit('No confirmed Telegram test DC connection')
  sent=True
  digits=[n for n in ns if n.get('package')==app and (label(n).strip()=='2' or label(n).startswith('2 '))]
  print("Test UI keypad",[(n.get('class'),n.get('bounds'),n.get('clickable')) for n in ns if n.get('package')==app and (n.get('clickable')=='true' or n.get('class')=='android.widget.EditText')])
  print('Test UI keypad matches',len(digits))
  keys=[n for n in ns if n.get('class')=='android.view.View' and n.get('clickable')=='true' and n.get('package')==app]
  assert len(keys)==10
  expected=number[5]
  assert any(number in re.sub(r'\D','',k) for k in names),'Test number mismatch'
  target=next((n for n in keys if label(n).strip().startswith(expected)),keys[int(expected)-1])
  time.sleep(2)
  for j in range(5):
   tap(target)
   time.sleep(0.35)
   if j==0 or j==3:
    partial=nodes()
    entered="".join(n.get("text","") for n in partial if n.get("class")=="android.widget.EditText")
    print("Test UI digits match test DC", entered==expected*(j+1))
    assert entered==expected*(j+1)
    print("Test UI partial",[(len(n.get('text','')),n.get('focused')) for n in partial if n.get('class')=='android.widget.EditText'])
  for delay in ((0.1,0.6) if os.getenv('TG_SANDBOX_SIGNUP')=='1' else ()):
   time.sleep(delay)
   img=subprocess.check_output(['adb','exec-out','screencap','-p'])
   words=subprocess.run(['tesseract','stdin','stdout','--psm','11'],input=img,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL).stdout.decode(errors='ignore').lower()
   print('Test UI notice',[x for x in ('wrong code','invalid code','expired','too many','enter code','first name','try again') if x in words])
  check=subprocess.check_output(['adb','shell','dumpsys','window','windows']).decode(errors='replace')
  print('Test UI validation notice', 'Toast' in check)
  time.sleep(5)
  continue
 if 'your phone number' in names and i>=19:break
 if click(ns,'not now','skip','later'):continue
 if any('invalid' in k or 'too many' in k for k in names):
  raise SystemExit('Test login refused')
PY
adb logcat -d |grep -Eo 'PHONE_CODE_INVALID|PHONE_CODE_EXPIRED|PHONE_NUMBER_INVALID|FLOOD_WAIT|SESSION_PASSWORD_NEEDED|PHONE_NUMBER_UNOCCUPIED|AUTH_RESTART|API_ID_INVALID|PHONE_NUMBER_BANNED' |sort -u || true
adb shell dumpsys connectivity | grep 'Active default network' |head -1 || true
adb shell pidof "$app" || true
adb logcat -b crash -d | grep -E 'FATAL EXCEPTION|signal [0-9]|Exception:' | cut -c1-120 | head -4 || true
adb shell am start -W -a android.intent.action.VIEW -d 'tg://entinyPlugins/' -p "$app"
sleep 5
adb shell uiautomator dump /sdcard/ui.xml
adb exec-out cat /sdcard/ui.xml | python3 -c 'import sys,xml.etree.ElementTree as e
a=[n.get("text","").lower() for n in e.fromstring(sys.stdin.read()).iter("node")]
print("Plugin settings:",[s for s in ["plugins","developer mode","inugram","repositories","your phone number","start messaging","enable plugins"] if s in a])
print("Test UI plugin controls",[s for s in a if s in ("install","download","inugram","plugins","settings","download engine","plugin engines","developer mode","contacts","continue","not now","agree","terms of service","enter code")])
assert "plugins" in a or "inugram" in a'
