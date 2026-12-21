set -euo pipefail
"$ANDROID_HOME/emulator/emulator" -accel-check
mkdir -p harness/{src,classes,dex}
cd harness
cat > AndroidManifest.xml <<'EOF'
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="test.prnine">
<uses-sdk android:minSdkVersion="26" android:targetSdkVersion="30"/>
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>
<uses-permission android:name="android.permission.INTERNET"/>
<queries><package android:name="ua.entaytion.entinygram"/></queries>
<application android:theme="@android:style/Theme.Material.Light">
<activity android:name=".Main" android:exported="true"/>
<service android:name=".Local" android:permission="android.permission.BIND_VPN_SERVICE" android:exported="false"><intent-filter><action android:name="android.net.VpnService"/></intent-filter></service>
</application></manifest>
EOF
cat > src/Local.java <<'EOF'
package test.prnine;
import android.net.VpnService;
import android.os.ParcelFileDescriptor;
public class Local extends VpnService {
 ParcelFileDescriptor fd;
 public int onStartCommand(android.content.Intent i,int flags,int id) {
  try {
   fd=new Builder().setSession("PR9 isolated test").addAllowedApplication(getPackageName()).addAddress("192.0.2.10",32).addRoute("0.0.0.0",0).establish();
   android.util.Log.i("PR9","TUN created="+(fd!=null));
  }catch(Exception e){android.util.Log.e("PR9","VPN failure",e);}
  return START_NOT_STICKY;
 }
 public void onDestroy(){try{if(fd!=null)fd.close();}catch(Exception ignored){} super.onDestroy();}
}
EOF
cat > src/UserConfig.java <<'EOF'
package org.telegram.messenger;
public class UserConfig {public static final int MAX_ACCOUNT_COUNT=3;}
EOF
cat > src/ConnectionsManager.java <<'EOF'
package org.telegram.tgnet;
import org.telegram.utils.proxy.ProxySettings;
public class ConnectionsManager {
 public static final String[] routes=new String[3];
 public static synchronized void native_setProxySettings(int i,String h,int p,String u,String v,String s){routes[i]=h;}
 public static synchronized void setProxySettings(boolean b,ProxySettings p){java.util.Arrays.fill(routes,b?p.getAddress():"");}
}
EOF
cat > src/ProxySettings.java <<'EOF'
package org.telegram.utils.proxy;
public class ProxySettings {
 String h;
 public String getAddress(){return h;}
 public static ProxySettings fromSharedPreferences(android.content.SharedPreferences p){ProxySettings s=new ProxySettings();s.h=p.getString("proxy_ip","");return s;}
}
EOF
cat > src/Main.java <<'EOF'
package test.prnine;
import android.app.Activity;
import android.content.*;
import android.net.VpnService;
import android.util.Log;
import eg.proxy.Manager;
import org.telegram.tgnet.ConnectionsManager;
public class Main extends Activity {
 Manager m;
 void check(String state,String host)throws Exception{
  for(int i=0;i<20&&!m.state().equals(state);i++)Thread.sleep(500);
  if(!m.state().equals(state))throw new AssertionError("expected "+state+" got "+m.state());
  synchronized(ConnectionsManager.class){for(String h:ConnectionsManager.routes)if(!host.equals(h))throw new AssertionError("unexpected route "+h);}
  Log.i("PR9","PASS "+state+" three simulated accounts, route="+host);
 }
 public void onCreate(android.os.Bundle b){
  super.onCreate(b);
  try{
   SharedPreferences p=getSharedPreferences("mainconfig",0);
   if(getIntent().getBooleanExtra("reload",false)){
    if(p.getBoolean("proxy_enabled",false)&&"192.0.2.4".equals(p.getString("proxy_ip","")))Log.i("PR9","PASS reload");
    return;
   }
   p.edit().putBoolean("proxy_enabled",true).putString("proxy_ip","192.0.2.4").commit();
   m=new Manager(this);
   m.pause(true);
   m.select("socks5","192.0.2.3",1080,"","","");
   check("Active","192.0.2.3");
   Intent ask=VpnService.prepare(this);
   if(ask!=null)startActivityForResult(ask,5);else test();
  }catch(Throwable t){Log.e("PR9","setup failed",t);}
 }
 protected void onActivityResult(int code,int result,Intent data){if(result==RESULT_OK)test();else Log.e("PR9","VPN permission missing");}
 void test(){
  Intent i=new Intent(this,Local.class);
  startService(i);
  new Thread(()->{try{
   check("Paused for VPN","");
   stopService(i);
   check("Active","192.0.2.3");
   m.close();check("Off","192.0.2.4");
   Log.i("PR9","PASS cycle");
  }catch(Throwable t){Log.e("PR9","cycle failed",t);}finally{stopService(i);}}).start();
 }
}
EOF
bt="$ANDROID_HOME/build-tools/35.0.0"
jar="$ANDROID_HOME/platforms/android-35/android.jar"
javac -source 8 -target 8 -cp "$jar" -d classes src/*.java ../plugins/features/proxy-tools/native/*.java
"$bt/d8" --lib "$jar" --min-api 26 --output dex $(find classes -name '*.class')
"$bt/aapt2" link -I "$jar" --manifest AndroidManifest.xml -o probe.apk
zip -j probe.apk dex/classes.dex
keytool -genkeypair -alias test -keyalg RSA -keystore temp.jks -storepass testonly -keypass testonly -dname CN=Test -validity 1
"$bt/apksigner" sign --ks temp.jks --ks-pass pass:testonly probe.apk
adb install probe.apk
adb shell am start -W -n test.prnine/.Main
sleep 3
adb shell uiautomator dump /sdcard/vpn.xml
adb exec-out cat /sdcard/vpn.xml | python3 -c 'import xml.etree.ElementTree as e,sys,re,subprocess
r=e.fromstring(sys.stdin.read())
for n in r.iter("node"):
 if n.get("package")=="com.android.vpndialogs" and n.get("resource-id")=="android:id/button1":
  x,y,a,b=map(int,re.findall(r"\d+",n.get("bounds")))
  subprocess.run(["adb","shell","input","tap",str((x+a)//2),str((y+b)//2)],check=True)'
sleep 24
adb shell am force-stop test.prnine
adb shell am start -W -n test.prnine/.Main --ez reload true
sleep 2
adb logcat -d -s PR9 AndroidRuntime | tail -70
adb logcat -d -s PR9 >result
grep 'PASS cycle' result
grep 'PASS reload' result

cd ..
set -eu
app=ua.entaytion.entinygram
"$ANDROID_HOME/emulator/emulator" -accel-check
adb shell getprop ro.product.cpu.abilist
adb install --no-streaming host.apk
adb shell input keyevent 82
timeout 75 adb shell am start -W -n "$app"/org.telegram.ui.LaunchActivity
sleep 15
adb shell pidof "$app" || { adb logcat -b crash -d | tail -60; exit 1; }
adb shell dumpsys activity activities | grep mResumedActivity || true
adb shell am broadcast -a desu.inugram.plugins.DEV -p "$app" --es cmd ping
timeout 60 adb shell am start -W -a android.intent.action.VIEW -d 'tg://socks?server=127.0.0.1\&port=1080' -p "$app"
sleep 5
adb shell uiautomator dump /sdcard/ui.xml && adb shell cat /sdcard/ui.xml | grep -oE '(text|content-desc)="[^"]+"' | head -60
adb logcat -b crash -d | tail -30
