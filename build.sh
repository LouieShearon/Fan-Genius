#!/bin/zsh
# Builds "build/Fan Genius.app" (menu bar app) and build/fangeniusd (root fan service).
set -e
cd "${0:A:h}"
APP="build/Fan Genius.app"
rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Icon/AppIcon.icns "$APP/Contents/Resources/"
SHARED=(Sources/Shared/SMC.swift Sources/Shared/Config.swift)
HDR=(-import-objc-header Sources/Shared/smc_bridge.h)
swiftc -O -target arm64-apple-macos14.0 $HDR $SHARED Sources/Daemon/main.swift -o build/fangeniusd
swiftc -O -target arm64-apple-macos14.0 -parse-as-library $HDR $SHARED Sources/App/App.swift -o "$APP/Contents/MacOS/FanGenius"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Fan Genius</string>
  <key>CFBundleDisplayName</key><string>Fan Genius</string>
  <key>CFBundleIdentifier</key><string>com.fangenius.app</string>
  <key>CFBundleExecutable</key><string>FanGenius</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force -s - build/fangeniusd "$APP"
echo "Built $APP and build/fangeniusd"
