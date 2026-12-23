#!/usr/bin/env bash
# Ry Optimizer - build the APK without Gradle (aapt2 + javac + d8 + apksigner)
# Usage (Git Bash / Linux):  bash android/build.sh   (RY_DEBUG=1 for a debuggable build)
# Needs: Android SDK (platform android-36, build-tools 36), JDK 17.
# Signing key: android/keystore.jks (DO NOT lose it: app updates need the same key).
set -euo pipefail
cd "$(dirname "$0")"
ROOT=$(cd .. && pwd)
SDK=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/d/Android/Sdk}}
BT=$(ls -d "$SDK"/build-tools/* | sort -V | tail -n 1)
JAR="$SDK/platforms/android-36/android.jar"
VER=$(sed -n 's/^version=v//p' "$ROOT/module.prop")
CODE=$(sed -n 's/^versionCode=//p' "$ROOT/module.prop")
OUT=build
python -c "import shutil; shutil.rmtree('build', ignore_errors=True)"
mkdir -p "$OUT/classes" "$OUT/assets/webroot" "$OUT/dex" "$OUT/gen"

cp -r "$ROOT/webroot/." "$OUT/assets/webroot/"

"$BT/aapt2" compile --dir res -o "$OUT/res.zip"
"$BT/aapt2" link -o "$OUT/base.apk" -I "$JAR" --manifest AndroidManifest.xml \
  -A "$OUT/assets" --min-sdk-version 29 --target-sdk-version 36 \
  --version-code "$CODE" --version-name "$VER" ${RY_DEBUG:+--debug-mode} --java "$OUT/gen" "$OUT/res.zip"

javac -nowarn -source 11 -target 11 -encoding UTF-8 -classpath "$JAR" \
  -d "$OUT/classes" $(find src "$OUT/gen" -name '*.java') 2>&1 | grep -v 'bootstrap class path\|^1 warning\|^warning' || true
test -f "$OUT/classes/com/ryhandd/ryoptimizer/MainActivity.class" || { echo "javac failed"; exit 1; }
D8="$BT/d8"; [ -f "$D8.bat" ] && D8="$D8.bat"
"$D8" --release --min-api 29 --lib "$JAR" --output "$OUT/dex" "$OUT"/classes/com/ryhandd/ryoptimizer/*.class

# Rebuild the APK with classes.dex. resources.arsc must be stored uncompressed (targetSdk 30+).
python - "$OUT/base.apk" "$OUT/dex/classes.dex" "$OUT/full.apk" <<'PY'
import sys, zipfile
src, dex, dst = sys.argv[1:4]
with zipfile.ZipFile(src) as zi, zipfile.ZipFile(dst, 'w') as zo:
    for e in zi.infolist():
        data = zi.read(e.filename)
        ct = zipfile.ZIP_STORED if e.filename == 'resources.arsc' or e.filename.endswith('.png') else zipfile.ZIP_DEFLATED
        zo.writestr(zipfile.ZipInfo(e.filename, date_time=(2026, 1, 1, 0, 0, 0)), data, compress_type=ct)
    zo.write(dex, 'classes.dex', compress_type=zipfile.ZIP_DEFLATED)
PY

"$BT/zipalign" -f -p 4 "$OUT/full.apk" "$OUT/aligned.apk"
KS=keystore.jks
if [ ! -f "$KS" ]; then
  keytool -genkeypair -keystore "$KS" -storepass ryoptimizer -keypass ryoptimizer -alias ry \
    -keyalg RSA -keysize 2048 -validity 36500 -dname "CN=Ryhandd, O=Ry Optimizer" >/dev/null 2>&1
fi
SIGN="$BT/apksigner"; [ -f "$SIGN.bat" ] && SIGN="$SIGN.bat"
"$SIGN" sign --ks "$KS" --ks-pass pass:ryoptimizer --ks-key-alias ry \
  --out "$ROOT/RyOptimizer.apk" "$OUT/aligned.apk"
python - "$ROOT" <<'PY'
import os, sys, glob
for f in glob.glob(os.path.join(sys.argv[1], '*.idsig')): os.remove(f)
PY
ls -l "$ROOT/RyOptimizer.apk"
