set -eu
app=ua.entaytion.entinygram
"$ANDROID_HOME/emulator/emulator" -accel-check
adb shell getprop ro.product.cpu.abilist
curl -fsSL https://raw.githubusercontent.com/DrKLO/Telegram/master/TMessagesProj/src/main/java/org/telegram/ui/LoginActivity.java -o /tmp/LoginActivity.java && grep -nE 'countryState|[Ii]nvalidCountry|WrongCountry|999|testBackend|countries.txt|CodeInvalid|WrongNumber|CountryCodeInvalid' /tmp/LoginActivity.java | head -70 || true
unzip -p host.apk assets/countries.txt | grep -E '^999|;Test' || true
unzip -p host.apk assets/countries.txt | head -4
unzip -l host.apk | grep -i countr | head -12
grep -niE 'country.*(wrong|invalid)|wrong.*country|invalid.*country|country.*error|error.*country' /tmp/LoginActivity.java | head -24
curl -fsSL https://raw.githubusercontent.com/DrKLO/Telegram/master/TMessagesProj/src/main/res/values/strings.xml | grep -i 'invalid country code' || true
