#!/bin/bash
# Builds Ferah.app into ./build. Pass --install to copy it into /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Ferah.app"
ICONSET="build/AppIcon.iconset"

echo "▸ Derleniyor"
swift build -c release --arch arm64 --arch x86_64 2>&1 | grep -vE "^\[|Compiling|Write|Emitting" || true
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Ferah"
[ -f "$BIN" ] || { echo "Derleme başarısız"; exit 1; }

echo "▸ Simge oluşturuluyor"
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
swift scripts/make-icon.swift build/icon-1024.png >/dev/null
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d build/icon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o build/AppIcon.icns

echo "▸ Paketleniyor"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Ferah"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
printf "APPL????" > "$APP/Contents/PkgInfo"
codesign --force --deep --sign - --timestamp=none "$APP"
echo "✓ $APP"

if [[ "${1:-}" == "--install" ]]; then
  echo "▸ /Applications klasörüne kuruluyor"
  pkill -x Ferah 2>/dev/null || true
  rm -rf /Applications/Ferah.app
  cp -R "$APP" /Applications/Ferah.app
  echo "✓ /Applications/Ferah.app"
fi
