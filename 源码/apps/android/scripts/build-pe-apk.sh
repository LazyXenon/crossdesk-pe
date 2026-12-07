#!/usr/bin/env bash
set -euo pipefail
SOURCE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd -P)"
PROJECT="$(dirname -- "$SOURCE")"
WORK="${CROSSDESK_ANDROID_WORK:-$HOME/crossdesk-pe-build}"
DIST="${1:-$PROJECT/dist}"
export PATH="$HOME/.local/bin:$PATH"
export ANDROID_HOME="${ANDROID_HOME:-/opt/android-sdk}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export JAVA_HOME="${JAVA_HOME:-/usr/lib/jvm/java-17-openjdk-amd64}"
export CROSSDESK_PE_SOURCE_EXPORT=1
if [ "$(id -u)" = 0 ]; then export XMAKE_ROOT=y; fi
BUILD_TOOLS="$ANDROID_HOME/build-tools/36.0.0"
NDK="$ANDROID_HOME/ndk/28.2.13676358/toolchains/llvm/prebuilt/linux-x86_64/bin"
missing=0
need() { if ! "$@" >/dev/null 2>&1; then printf '[缺] %s\n' "$*" >&2; missing=1; fi; }
has() { command -v "$1"; }
for tool in bash python3 xmake cmake ninja meson gawk pkg-config gcc make perl curl unzip tar; do need has "$tool"; done
need bash -c 'meson --version | awk -F. "{exit ! (\$1 > 1 || (\$1 == 1 && \$2 >= 4))}"'
need "$NDK/clang" --version
need "$JAVA_HOME/bin/java" -version
need test -f "$ANDROID_HOME/platforms/android-36.1/android.jar"
need test -x "$BUILD_TOOLS/zipalign"
need test -x "$BUILD_TOOLS/aapt2"
need test -f "$BUILD_TOOLS/lib/apksigner.jar"
need test -f "$ANDROID_HOME/licenses/android-sdk-license"
if [ "$missing" != 0 ]; then echo '请按 02-客户端编译.md 第 4 节手动补齐。' >&2; exit 1; fi
if [ "${1:-}" = --check ]; then exit 0; fi
settings=$(python3 - "$PROJECT/服务器配置.json" "$PROJECT" <<'PY'
import json, pathlib, re, sys
with open(sys.argv[1], encoding='utf-8-sig') as file:
    cfg = json.load(file)
host, port, version = (cfg[k] for k in ('域名', '端口', '版本'))
if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9.-]{0,252}', host): raise SystemExit('域名格式错误')
if type(port) is not int or not 1 <= port <= 65535: raise SystemExit('端口格式错误')
if not re.fullmatch(r'\d{1,5}(\.\d{1,5}){2}pe', version): raise SystemExit('版本格式错误')
ca = pathlib.Path(cfg['根证书'])
if ca.is_absolute() or '..' in ca.parts or '\n' in str(ca) or '\\' in str(ca): raise SystemExit('根证书请使用项目内相对路径，目录用 / 分隔')
print(host); print(port); print(version); print((pathlib.Path(sys.argv[2]) / ca).resolve(strict=True))
PY
)
mapfile -t fields <<< "$settings"
HOST="${fields[0]}" PORT="${fields[1]}" VERSION="${fields[2]}" CA="${fields[3]}"
KS="${CROSSDESK_PE_KEYSTORE:?请设置项目外的签名文件路径，见 02 教程第 5 节}"
[ -f "$KS" ] || { echo '找不到签名文件，见 02 教程第 5 节' >&2; exit 1; }
ALIAS="${CROSSDESK_PE_KEY_ALIAS:-crossdesk-pe}"
mkdir -p "$WORK" "$DIST"
tar -C "$SOURCE" --exclude=.git --exclude=.native --exclude=.gradle --exclude=.xmake --exclude=build --exclude='*.jks' --exclude='*.keystore' --exclude='*.key' --exclude='*.pfx' \
    -cf - apps/android apps/desktop/src apps/ios/CrossDeskMobile/Resources libs deps scripts LICENSE PRIVACY.md upstream.json \
  | tar -C "$WORK" -xf -
cd "$WORK/apps/android"
python3 scripts/build_native.py
bash ./gradlew :app:assembleRelease -x buildMiniRtc --console=plain \
    "-PcrossdeskPeHost=$HOST" "-PcrossdeskPePort=$PORT" "-PcrossdeskPeRootCa=$CA" \
    "-PcrossdeskVersionName=$VERSION" "-PcrossdeskVersionCode=$(date +%y%m%d)"
UNSIGNED="$WORK/apps/android/app/build/outputs/apk/release/app-release-unsigned.apk"
python3 - "$UNSIGNED" "$CA" <<'PY'
import pathlib, sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as apk:
    for asset in ('assets/PRIVACY.md','assets/ThirdPartyLicenses.json','assets/SourceMetadata.json','lib/arm64-v8a/libcrossdesk_android.so'):
        assert apk.getinfo(asset).file_size > 0, asset
    assert apk.read('assets/pe-root-ca.pem') == pathlib.Path(sys.argv[2]).read_bytes(), 'Root CA mismatch'
PY
ALIGNED="$WORK/pe-aligned.apk"
TARGET="$DIST/CrossDesk-$VERSION-arm64.apk"
"$BUILD_TOOLS/zipalign" -f -P 16 4 "$UNSIGNED" "$ALIGNED"
pass_args=()
if [ -n "${CROSSDESK_PE_STORE_PASS:-}" ]; then pass_args+=(--ks-pass env:CROSSDESK_PE_STORE_PASS); fi
if [ -n "${CROSSDESK_PE_KEY_PASS:-}" ]; then pass_args+=(--key-pass env:CROSSDESK_PE_KEY_PASS); fi
if [ ${#pass_args[@]} -eq 0 ] && [ ! -t 0 ]; then
    echo '没有签名口令且当前不是交互终端：请先设置 CROSSDESK_PE_STORE_PASS（可选 CROSSDESK_PE_KEY_PASS）再重试。' >&2
    exit 3
fi
"$JAVA_HOME/bin/java" -jar "$BUILD_TOOLS/lib/apksigner.jar" sign \
    --ks "$KS" --ks-key-alias "$ALIAS" "${pass_args[@]}" --v4-signing-enabled false --out "$TARGET" "$ALIGNED"
"$JAVA_HOME/bin/java" -jar "$BUILD_TOOLS/lib/apksigner.jar" verify "$TARGET"
"$BUILD_TOOLS/zipalign" -c -P 16 4 "$TARGET"
printf 'APK: %s\n' "$TARGET"
