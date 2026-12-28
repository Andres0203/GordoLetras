#!/bin/bash
# Builds a universal (arm64 + x86_64) GordoLetras.app and a diagnostic DMG.
# The app is ad-hoc signed and NOT notarized.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="0.1.0"
BUILD="${BUILD_NUMBER:-0}"
COMMIT="${GIT_COMMIT:-$(git rev-parse --short HEAD)}"
OUT=dist
APP="$OUT/GordoLetras.app"
ICON=Branding/AppIcon.icns
PORTRAIT=Branding/LaunchPortrait.png
for asset in "$ICON" "$PORTRAIT"; do
    if [[ ! -s "$asset" ]]; then
        printf 'Falta el recurso de identidad: %s\n' "$asset" >&2
        exit 1
    fi
done

rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$APP/Contents/Resources"
cp "$ICON" "$PORTRAIT" "$APP/Contents/Resources/"

BINS=()
for arch in arm64 x86_64; do
    triple="$arch-apple-macosx13.0"
    swift build -c release --triple "$triple" --scratch-path ".build/$arch"
    BINS+=("$(swift build -c release --triple "$triple" --scratch-path ".build/$arch" --show-bin-path)")
done

lipo -create "${BINS[0]}/GordoLetras" "${BINS[1]}/GordoLetras" -output "$APP/Contents/MacOS/GordoLetras"
lipo -create "${BINS[0]}/libCLibLTC.dylib" "${BINS[1]}/libCLibLTC.dylib" \
    -output "$APP/Contents/Frameworks/libCLibLTC.dylib"
install_name_tool -add_rpath @executable_path/../Frameworks "$APP/Contents/MacOS/GordoLetras"

# The library must be linked dynamically (LGPL).
otool -L "$APP/Contents/MacOS/GordoLetras" | grep -q '@rpath/libCLibLTC.dylib'

cp ThirdParty/libltc/COPYING ThirdParty/libltc/COPYING.LESSER ThirdParty/libltc/README.md "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>GordoLetras</string>
  <key>CFBundleIdentifier</key><string>io.github.andres0203.gordoletras</string>
  <key>CFBundleName</key><string>GordoLetras</string>
  <key>CFBundleIconFile</key><string>AppIcon.icns</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD ($COMMIT)</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSMicrophoneUsageDescription</key>
  <string>GordoLetras lee el código de tiempo LTC por una entrada de audio.</string>
</dict></plist>
PLIST
plutil -lint "$APP/Contents/Info.plist"

cp docs/AYUDA.md "$APP/Contents/Resources/"

codesign --force --sign - "$APP/Contents/Frameworks/libCLibLTC.dylib"
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
lipo -info "$APP/Contents/MacOS/GordoLetras"

STAGE="$OUT/dmg"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp docs/INSTALL.md "$STAGE/LEEME.md"
cp "$ICON" "$STAGE/.VolumeIcon.icns"

# Set the custom volume icon on the actual disk image before compressing it.
WRITABLE="$OUT/volume.dmg"
MOUNT="$PWD/$OUT/volume"
hdiutil create -volname "GordoLetras $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDRW "$WRITABLE"
mkdir "$MOUNT"
hdiutil attach "$WRITABLE" -mountpoint "$MOUNT" -nobrowse
trap 'hdiutil detach "$MOUNT"' EXIT
xcrun SetFile -a C "$MOUNT"
hdiutil detach "$MOUNT"
trap - EXIT
hdiutil convert "$WRITABLE" -format UDZO -o "$OUT/GordoLetras-$VERSION-$COMMIT-diagnostic.dmg"
hdiutil verify "$OUT/GordoLetras-$VERSION-$COMMIT-diagnostic.dmg"
rmdir "$MOUNT"
rm -rf "$STAGE" "$WRITABLE"
