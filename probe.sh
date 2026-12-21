set -eu
mkdir -p probe/classes
cd probe
export PATH="$ANDROID_HOME/build-tools/35.0.0:$PATH"
jar=$ANDROID_HOME/platforms/android-35/android.jar
cat >AndroidManifest.xml <<'XML'
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="qa.rec">
<uses-sdk android:minSdkVersion="26" android:targetSdkVersion="30"/>
<uses-permission android:name="android.permission.CAMERA"/>
<uses-permission android:name="android.permission.RECORD_AUDIO"/>
<application android:debuggable="true"><activity android:name=".Main" android:exported="true"/></application></manifest>
XML
cat >Main.java <<'JAVA'
package qa.rec;
import android.app.Activity;
import android.media.MediaRecorder;
import android.view.*;
public class Main extends Activity implements SurfaceHolder.Callback {
 public void onCreate(android.os.Bundle b){
 super.onCreate(b);
 SurfaceView v=new SurfaceView(this);
 v.getHolder().addCallback(this);
 setContentView(v);
 }
 public void surfaceChanged(SurfaceHolder h,int f,int w,int z){}
 public void surfaceDestroyed(SurfaceHolder h){}
 public void surfaceCreated(SurfaceHolder h){
 MediaRecorder m=new MediaRecorder();
 m.setAudioSource(6);m.setVideoSource(1);
 m.setOutputFormat(2);m.setVideoSize(176,144);m.setVideoFrameRate(10);
 m.setVideoEncodingBitRate(1000000);m.setVideoEncoder(2);m.setAudioSamplingRate(16000);m.setAudioEncodingBitRate(48000);m.setAudioEncoder(3);
 m.setOutputFile(getFilesDir()+"/cam.mp4");
 m.setPreviewDisplay(h.getSurface());
 try{m.prepare();m.start();new java.io.File(getFilesDir(),"ready").createNewFile();}catch(Exception e){throw new RuntimeException(e);}
 android.os.Handler handler=new android.os.Handler(); handler.post(new Runnable(){public void run(){if(new java.io.File(getFilesDir(),"finish").exists()){m.stop();m.release();finish();}else handler.postDelayed(this,20);}});
 }
}
JAVA
javac -source 8 -target 8 -classpath "$jar" -d classes Main.java
d8 --min-api 26 --lib "$jar" classes/qa/rec/Main*.class
aapt2 link -I "$jar" --manifest AndroidManifest.xml -o probe.apk
zip probe.apk classes.dex
keytool -genkeypair -keystore key.jks -storepass android -keypass android -alias test -dname CN=Test -keyalg RSA
apksigner sign --ks key.jks --ks-pass pass:android probe.apk
adb install -g probe.apk
pactl info
grep -h libpulse /proc/$(pgrep -fo "^.*qemu-system-x86_64 .*avd")/maps |head || true
ffmpeg -loglevel error -re -f lavfi -i sine=frequency=440:duration=25 -f pulse -device qa tone &
tone=$!
python3 -u - <<'PY' &
import grpc,subprocess,time,os
def var(n):
 return bytes([n]) if n<128 else bytes([128+n%128])+var(n//128)
def field(i,b):return bytes([8*i+2])+var(len(b))+b
def packets():
 p=subprocess.Popen(['parec','-d','qa.monitor','--latency-msec=10','--rate=48000','--channels=1','--format=s16le','--raw'],stdout=subprocess.PIPE)
 try:
  i=0;t=time.monotonic()
  while not os.path.exists("end-input"):
   data=p.stdout.read(960)
   if not data:return
   if i==0:open("flowing","w").close()
   if i%100==0:print("PCM sent ms",i*10,"elapsed",round(time.monotonic()-t,2))
   i+=1
   yield field(1,b'\x08'+var(48000)+b'\x18\x01\x20\x00')+field(3,data)
 finally:p.terminate();p.wait()
with grpc.insecure_channel('127.0.0.1:8554') as ch:
 ch.stream_unary('/android.emulation.control.EmulatorController/injectAudio')(packets(),timeout=30)
 print("PASS injectAudio completed",flush=True)
PY
bridge=$!
for i in {1..120};do test ! -e flowing || break; sleep 0.05;done
test -e flowing
adb shell am start -n qa.rec/.Main
for i in {1..60}; do adb shell run-as qa.rec ls files/ready && break; sleep 0.05; done
sleep 8
touch end-input
wait "$bridge"
adb shell run-as qa.rec touch files/finish
kill "$tone" || true
sleep 5
pactl list short source-outputs
adb logcat -d -b crash |tail -25
adb exec-out run-as qa.rec cat files/cam.mp4 > cam.mp4
ffmpeg -i cam.mp4 -af volumedetect -f null - 2>level; grep volume: level
ffprobe -v error -show_entries stream=codec_name,duration,nb_frames cam.mp4
ffmpeg -v error -xerror -i cam.mp4 -map 0:a -map 0:v -f null -
ffmpeg -loglevel error -i cam.mp4 -ac 1 -ar 8000 -f s16le tone.raw
python3 - <<'PY'
import array,math,cmath
a=array.array('h',open('tone.raw','rb').read())
v=max(abs(sum(x*cmath.exp(-2j*math.pi*440*i/8000) for i,x in enumerate(a[j:j+800])))/400 for j in range(0,len(a)-800,800))
print('440Hz peak',v)
assert v>100
PY
ffprobe -v error -show_streams -of json cam.mp4 | python3 -c 'import json,sys
s=json.load(sys.stdin)["streams"]
a,v=sorted(s,key=lambda t:t["codec_type"])
assert min(float(t["duration"]) for t in s)>4
assert abs(float(a["duration"])-float(v["duration"]))<0.35'
