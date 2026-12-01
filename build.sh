#!/bin/sh
# Builds Deskmate.app (menu bar icon only, no Dock icon).
set -e
cd "$(dirname "$0")"
APP=build/Deskmate.app
rm -rf build; mkdir -p $APP/Contents/MacOS
swiftc -O Sources/*.swift -o $APP/Contents/MacOS/Deskmate
mkdir -p $APP/Contents/Resources/Fonts && cp Resources/Fonts/*.ttf $APP/Contents/Resources/Fonts/
cp Resources/AppIcon.icns $APP/Contents/Resources/
cat > $APP/Contents/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Deskmate</string>
<key>CFBundleDisplayName</key><string>Deskmate</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleIdentifier</key><string>app.deskmate.menubar</string>
<key>CFBundleExecutable</key><string>Deskmate</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
<key>NSBluetoothAlwaysUsageDescription</key><string>Deskmate shows the name and battery of your Bluetooth devices, such as headsets.</string>
</dict></plist>
P
codesign --force --sign "${ID:-Deskmate Local}" $APP # ID = name of the signing certificate in your keychain (or - for an ad-hoc signature)
echo "Done: $APP"
