#!/bin/bash
# Builds Mutify.app next to this script. Usage: ./build.sh [--install]  (--install copies it to /Applications)
set -euo pipefail
cd "$(dirname "$0")"
APP=build/Mutify.app
rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/AppIcon.iconset

swiftc -O Sources/main.swift -o "$APP/Contents/MacOS/Mutify"
"$APP/Contents/MacOS/Mutify" --selftest

swift icon/draw_icon.swift build/icon_1024.png
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon_1024.png --out build/AppIcon.iconset/icon_${s}x${s}.png >/dev/null
  sips -z $((s*2)) $((s*2)) build/icon_1024.png --out build/AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Mutify</string>
  <key>CFBundleDisplayName</key><string>Mutify</string>
  <key>CFBundleIdentifier</key><string>app.mutify.Mutify</string>
  <key>CFBundleExecutable</key><string>Mutify</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Mutify watches what Spotify is playing and turns its volume down during ads.</string>
</dict></plist>
PLIST

# Designated requirement = bundle id only, so rebuilt copies keep their Accessibility/Automation grants.
codesign --force --sign - -r='designated => identifier "app.mutify.Mutify"' "$APP"
echo "Built $APP"
if [[ "${1:-}" == "--install" ]]; then
  rm -rf /Applications/Mutify.app && cp -R "$APP" /Applications/ && echo "Installed to /Applications/Mutify.app"
fi
