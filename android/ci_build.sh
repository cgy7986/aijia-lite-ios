#!/usr/bin/env bash
# 爱家 Lite（Android）本地/CI 构建脚本：aapt2 + javac + d8 + zipalign + apksigner
# 产物：android/AiJiaLite-android.apk（已签名）与 android/build.log
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$(pwd)"

log() { echo "[build-apk] $*"; }

# ---------- 定位 Android SDK ----------
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [ -z "$SDK" ] || [ ! -d "$SDK" ]; then
  for d in /usr/local/lib/android/sdk "$HOME/Android/Sdk" /opt/android-sdk /opt/android; do
    if [ -d "$d" ]; then SDK="$d"; break; fi
  done
fi
if [ -z "$SDK" ] || [ ! -d "$SDK" ]; then
  echo "ERROR: 未找到 Android SDK（ANDROID_HOME=$SDK）" >&2
  exit 1
fi
log "SDK=$SDK"

BT_DIR="$(ls -d "$SDK"/build-tools/*/ 2>/dev/null | grep -v -- '-rc' | sort -V | tail -n 1 || true)"
if [ -z "$BT_DIR" ]; then
  echo "ERROR: 未找到 build-tools" >&2
  exit 1
fi
BT="${BT_DIR%/}"
AAPT2="$BT/aapt2"
ZIPALIGN="$BT/zipalign"
D8_JAR="$BT/lib/d8.jar"
APKSIGNER_JAR="$BT/lib/apksigner.jar"

JAR=""
for v in 34 33 35 36 32 31 30; do
  if [ -f "$SDK/platforms/android-$v/android.jar" ]; then
    JAR="$SDK/platforms/android-$v/android.jar"
    break
  fi
done
if [ -z "$JAR" ]; then
  JAR="$(ls "$SDK"/platforms/android-*/android.jar 2>/dev/null | grep -v -- '-ext' | sort -V | tail -n 1 || true)"
fi
if [ -z "$JAR" ] || [ ! -f "$JAR" ]; then
  echo "ERROR: 未找到 platforms/android-*/android.jar" >&2
  exit 1
fi
log "build-tools=$(basename "$BT") platform-jar=$JAR"

for tool in "$AAPT2" "$ZIPALIGN" "$D8_JAR" "$APKSIGNER_JAR"; do
  if [ ! -e "$tool" ]; then
    echo "ERROR: 缺少构建组件 $tool" >&2
    exit 1
  fi
done

WORK="$ROOT/build/android"
rm -rf "$WORK"
mkdir -p "$WORK/classes" "$WORK/dex" "$WORK/gen"

# ---------- 1) 编译并链接资源 ----------
log "aapt2 compile"
"$AAPT2" compile --dir app/src/main/res -o "$WORK/res.zip"
log "aapt2 link"
"$AAPT2" link -o "$WORK/base.apk" -I "$JAR" \
  --manifest app/src/main/AndroidManifest.xml \
  --java "$WORK/gen" \
  "$WORK/res.zip"

# ---------- 2) javac（无第三方依赖，仅 android.jar + org.json） ----------
log "javac"
find app/src/main/java -name '*.java' > "$WORK/sources.txt"
javac --release 8 -encoding UTF-8 -cp "$JAR" -d "$WORK/classes" @"$WORK/sources.txt"

# ---------- 3) d8 -> classes.dex ----------
log "d8"
find "$WORK/classes" -name '*.class' > "$WORK/classes.txt"
java -cp "$D8_JAR" com.android.tools.r8.D8 --release --min-api 26 --lib "$JAR" \
  --output "$WORK/dex" @"$WORK/classes.txt"
ls -l "$WORK/dex/classes.dex"

# ---------- 4) 追加 classes.dex（保持 resources.arsc 原样） ----------
python3 - "$WORK/base.apk" "$WORK/dex/classes.dex" "$WORK/unsigned.apk" <<'PY'
import shutil, sys, zipfile
base, dex, out = sys.argv[1], sys.argv[2], sys.argv[3]
shutil.copyfile(base, out)
with zipfile.ZipFile(out, 'a', zipfile.ZIP_DEFLATED) as z:
    z.write(dex, 'classes.dex')
print('packaged', out)
PY

# ---------- 5) zipalign ----------
log "zipalign"
"$ZIPALIGN" -f -p 4 "$WORK/unsigned.apk" "$WORK/aligned.apk"

# ---------- 6) apksigner（v1 + v2） ----------
OUT="$ROOT/AiJiaLite-android.apk"
rm -f "$OUT"
log "apksigner"
java -jar "$APKSIGNER_JAR" sign \
  --ks "$ROOT/aijialite.p12" --ks-type PKCS12 --ks-key-alias aijialite \
  --ks-pass pass:aijialite --key-pass pass:aijialite \
  --v1-signing-enabled true --v2-signing-enabled true \
  --min-sdk-version 26 \
  --out "$OUT" "$WORK/aligned.apk"

# ---------- 7) 复核 ----------
log "verify: badging"
"$AAPT2" dump badging "$OUT" | grep -E "^(package|sdkVersion|targetSdkVersion|application-label|uses-permission)" || true
log "verify: signature"
java -jar "$APKSIGNER_JAR" verify --verbose --print-certs "$OUT" | grep -E "Verified using|Signer #1 certificate DN|Signer #1 certificate SHA-256" || true
log "output: $OUT ($(stat -c%s "$OUT" 2>/dev/null || wc -c < "$OUT") bytes)"
sha256sum "$OUT" || shasum -a 256 "$OUT"
log "done"
