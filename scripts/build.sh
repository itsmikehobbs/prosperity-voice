#!/bin/bash
# Build Prosperity Voice. Usage:
#   scripts/build.sh            build + fast self-test
#   scripts/build.sh --install  build, full self-test, install to /Applications, relaunch
#   scripts/build.sh --install --fast  same, with the fast self-test (used by scripts/install.sh)
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
APP="build/Prosperity Voice.app"
BIN="$APP/Contents/MacOS/ProsperityVoice"
SDK=$(xcrun --sdk macosx --show-sdk-path)

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/icon.iconset

# Two builds from the same code:
#   newer Macs (Apple Silicon, macOS 27+): Apple's speech engine and Apple Intelligence.
#   older Macs (Intel, or macOS 13.3 to 26): Whisper for speech, no Apple cleanup.
# PV_ENGINE=whisper forces the older-Mac build; PV_ARCH=x86_64 builds it for Intel (both for testing).
ARCH=${PV_ARCH:-$(uname -m)}
MAJOR=$(sw_vers -productVersion | cut -d. -f1)
if [ "${PV_ENGINE:-}" = "whisper" ] || [ "$ARCH" != "arm64" ] || [ "$MAJOR" -lt 27 ]; then LEGACY=1; else LEGACY=0; fi

cp Resources/Info.plist "$APP/Contents/Info.plist"

if [ "$LEGACY" = 1 ]; then
  # whisper.cpp's own prebuilt Mac framework (Intel + Apple Silicon, macOS 13.3+), pinned and checked.
  WHISPER_TAG=b5454   # the build of whisper.cpp v1.9.5, same version as the Android app
  WHISPER_SHA=e57f8c48933000acabc13bb913fbe82805d483a2deff692cc6738836bd92393b
  WDIR="build/whisper/$WHISPER_TAG"
  FW="$WDIR/build-apple/whisper.xcframework/macos-arm64_x86_64"
  if [ ! -d "$FW/whisper.framework" ]; then
    echo "==> Downloading the Whisper speech engine (65 MB)"
    mkdir -p "$WDIR"
    curl -fL --retry 3 -o "$WDIR/whisper.zip" \
      "https://github.com/ggml-org/whisper.cpp/releases/download/$WHISPER_TAG/whisper-$WHISPER_TAG-xcframework.zip"
    echo "$WHISPER_SHA  $WDIR/whisper.zip" | shasum -a 256 -c - >/dev/null \
      || { echo "ERROR: the Whisper download didn't match its checksum." >&2; rm -f "$WDIR/whisper.zip"; exit 1; }
    unzip -q -o "$WDIR/whisper.zip" -d "$WDIR"
    rm -f "$WDIR/whisper.zip"
  fi
  echo "==> Compiling (older-Mac build: Whisper, $ARCH)"
  swiftc -O -swift-version 5 -target "$ARCH-apple-macos13.3" -sdk "$SDK" -D LEGACY \
    -F "$FW" -framework whisper -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    -module-name ProsperityVoice Sources/*.swift -o "$BIN"
  mkdir -p "$APP/Contents/Frameworks"
  ditto "$FW/whisper.framework" "$APP/Contents/Frameworks/whisper.framework"
  plutil -replace LSMinimumSystemVersion -string 13.3 "$APP/Contents/Info.plist"
else
  echo "==> Compiling"
  swiftc -O -swift-version 5 -target arm64-apple-macos27.0 -sdk "$SDK" \
    -module-name ProsperityVoice Sources/*.swift -o "$BIN"
fi

echo "==> Icon"
if [ ! -f build/AppIcon.icns ]; then
  swift scripts/make-icon.swift build/icon-1024.png
  for s in 16 32 128 256 512; do
    sips -z $s $s build/icon-1024.png --out build/icon.iconset/icon_${s}x${s}.png >/dev/null
    sips -z $((s*2)) $((s*2)) build/icon-1024.png --out build/icon.iconset/icon_${s}x${s}@2x.png >/dev/null
  done
  iconutil -c icns build/icon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

echo "==> Signing"
[ -f .signing/pv.keychain-db ] || scripts/make-signing-identity.sh
security unlock-keychain -p "$(cat .signing/keychain-password)" "$ROOT/.signing/pv.keychain-db"
if [ "$LEGACY" = 1 ]; then
  codesign --force --sign "Prosperity Voice Local Signing" --keychain "$ROOT/.signing/pv.keychain-db" \
    "$APP/Contents/Frameworks/whisper.framework"
fi
codesign --force --sign "Prosperity Voice Local Signing" --keychain "$ROOT/.signing/pv.keychain-db" \
  --identifier tv.mikehobbs.prosperityvoice "$APP"
codesign --verify --strict "$APP"
codesign -dr - "$APP" 2>&1 | grep designated

if [ "${1:-}" = "--install" ]; then
  if [ "${2:-}" = "--fast" ] && [ "$LEGACY" = 0 ]; then
    echo "==> Self-test (fast)"
    "$BIN" --selftest --fast
  else
    # The older-Mac build always runs the speech test: it downloads the speech model (about 150 MB, once).
    echo "==> Self-test (full)"
    "$BIN" --selftest
  fi
  echo "==> Installing to /Applications"
  osascript -e 'tell application id "tv.mikehobbs.prosperityvoice" to quit' 2>/dev/null || true
  sleep 1
  pkill -x ProsperityVoice 2>/dev/null || true
  rm -rf "/Applications/Prosperity Voice.app"
  ditto "$APP" "/Applications/Prosperity Voice.app"
  /System/Library/CoreServices/pbs -update
  open "/Applications/Prosperity Voice.app"
  echo "Installed and launched."
else
  echo "==> Self-test (fast)"
  "$BIN" --selftest --fast
fi
