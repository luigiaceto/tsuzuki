#!/bin/sh
# Builds build/Tsuzuki.app (release, ad-hoc signed).
set -eu
cd "$(dirname "$0")/.."
swift build -c release
APP=build/Tsuzuki.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/Tsuzuki" "$APP/Contents/MacOS/Tsuzuki"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Tsuzuki</string>
  <key>CFBundleDisplayName</key><string>Tsuzuki</string>
  <key>CFBundleIdentifier</key><string>dev.tsuzuki.app</string>
  <key>CFBundleExecutable</key><string>Tsuzuki</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.entertainment</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $APP"
