#!/bin/sh
# Builds dist/Deskmate.dmg (universal app, Intel + Apple Silicon, hardened runtime).
# Usage: ./release.sh                     -> signs with the local certificate (only works on this Mac)
#       ID="Developer ID Application: Seu Nome (TEAMID)" ./release.sh
#       ID=... PERFIL=deskmate-notary ./release.sh   -> also notarizes and staples
# Notarization profile (once): xcrun notarytool store-credentials deskmate-notary --apple-id <email> --team-id <TEAMID>
set -e
cd "$(dirname "$0")"
ID="${ID:-Deskmate Local}"
APP=dist/Deskmate.app
rm -rf dist build-arm build-x86; mkdir -p $APP/Contents/MacOS $APP/Contents/Resources/Fonts
swiftc -O -target arm64-apple-macos13 Sources/*.swift -o build-arm
swiftc -O -target x86_64-apple-macos13 Sources/*.swift -o build-x86
lipo -create build-arm build-x86 -output $APP/Contents/MacOS/Deskmate; rm build-arm build-x86
cp Resources/Fonts/*.ttf $APP/Contents/Resources/Fonts/; cp Resources/AppIcon.icns $APP/Contents/Resources/
VERSAO="${VERSAO:-1.0}"
cat > $APP/Contents/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Deskmate</string>
<key>CFBundleDisplayName</key><string>Deskmate</string>
<key>CFBundleIdentifier</key><string>app.deskmate.menubar</string>
<key>CFBundleExecutable</key><string>Deskmate</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSAO</string>
<key>CFBundleVersion</key><string>$VERSAO</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>NSBluetoothAlwaysUsageDescription</key><string>Deskmate shows the name and battery of your Bluetooth devices, such as headsets.</string>
<key>NSHumanReadableCopyright</key><string>Independent, unofficial app. Not affiliated with any hardware maker.</string>
</dict></plist>
P
cat > dist/ent.plist <<E
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>com.apple.security.device.bluetooth</key><true/></dict></plist>
E
codesign --force --options runtime --timestamp --entitlements dist/ent.plist --sign "$ID" $APP; rm dist/ent.plist
codesign --verify --strict --verbose=2 $APP
# DMG with a shortcut to /Applications
mkdir -p dist/dmg && cp -R $APP dist/dmg/ && ln -s /Applications dist/dmg/Applications
hdiutil create -volname Deskmate -srcfolder dist/dmg -ov -format UDZO dist/Deskmate.dmg >/dev/null
rm -rf dist/dmg
if [ -n "$PERFIL" ]; then
  codesign --force --sign "$ID" --timestamp dist/Deskmate.dmg
  xcrun notarytool submit dist/Deskmate.dmg --keychain-profile "$PERFIL" --wait
  xcrun stapler staple dist/Deskmate.dmg
  spctl --assess --type open --context context:primary-signature -v dist/Deskmate.dmg
else
  echo "No PERFIL: the DMG is NOT notarized. On another Mac, macOS will block the first launch."
fi
echo "Done: dist/Deskmate.dmg"
