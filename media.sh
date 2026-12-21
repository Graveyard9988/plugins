set -eu
export PATH="$ANDROID_HOME/build-tools/35.0.0:$PATH"
ffmpeg -v error -f lavfi -i testsrc2=s=320x240:r=10 -f lavfi -i sine=frequency=440:sample_rate=16000 -t 3.032 -c:v libx264 -bf 0 -c:a aac input.mp4
cat >Check.java <<'JAVA'
import android.media.*;
import java.nio.*;
public class Check {
 public static void main(String[] args)throws Exception{
  MediaExtractor e=new MediaExtractor();e.setDataSource("/data/local/tmp/input.mp4");
  MediaMuxer m=new MediaMuxer("/data/local/tmp/out.mp4",0);
  for(int i=0;i<2;i++){m.addTrack(e.getTrackFormat(i));e.selectTrack(i);}
  m.start();ByteBuffer b=ByteBuffer.allocateDirect(1000000);
  MediaCodec.BufferInfo info=new MediaCodec.BufferInfo();
  while(e.getSampleTrackIndex()>=0){
   long t=e.getSampleTime();
   if(t>=0 && t<3032000){info.set(0,e.readSampleData(b,0),t,e.getSampleFlags());m.writeSampleData(e.getSampleTrackIndex(),b,info);}
   e.advance();
  }
  for(int i=0;i<2;i++){info.set(0,0,3032000,4);m.writeSampleData(i,ByteBuffer.allocateDirect(1),info);}
  m.stop();m.release();e.release();System.exit(0);
 }
}
JAVA
jar=$ANDROID_HOME/platforms/android-35/android.jar
javac -source 8 -target 8 -cp "$jar" Check.java
d8 --min-api 26 --lib "$jar" --output check.jar Check.class
adb push input.mp4 check.jar /data/local/tmp/
adb shell CLASSPATH=/data/local/tmp/check.jar app_process / Check
adb pull /data/local/tmp/out.mp4
ffmpeg -v error -xerror -i out.mp4 -map 0:a -map 0:v -f null -
ffprobe -v error -show_streams -of json out.mp4|python3 -c 'import json,sys
s=json.load(sys.stdin)["streams"]
print("MP4 durations",[t["duration"] for t in s])
assert len(s)==2 and all(abs(float(t["duration"])-3.032)<.002 for t in s)'
