#!/bin/sh
# Builds build/Tsuzuki.app (release, ad-hoc signed).
set -eu
cd "$(dirname "$0")/.."
swift build -c release
APP=build/Tsuzuki.app
# the version comes from the latest release tag (v0.1.0 -> 0.1.0), so app and release always agree
VERSION=$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//')
VERSION=${VERSION:-0.0.0}
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/Tsuzuki" "$APP/Contents/MacOS/Tsuzuki"
# accent color (purple controls) from the asset catalog, Liquid Glass app icon from AppIcon.icon
mkdir -p "$APP/Contents/Resources"
xcrun actool Resources/AppIcon.icon Resources/Assets.xcassets --compile "$APP/Contents/Resources" --platform macosx \
  --minimum-deployment-target 26.0 --accent-color AccentColor --app-icon AppIcon \
  --output-partial-info-plist /dev/null > /dev/null
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Tsuzuki</string>
  <key>CFBundleDisplayName</key><string>Tsuzuki</string>
  <key>CFBundleIdentifier</key><string>dev.tsuzuki.app</string>
  <key>CFBundleExecutable</key><string>Tsuzuki</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.entertainment</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAccentColorName</key><string>AccentColor</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIconName</key><string>AppIcon</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $APP"
