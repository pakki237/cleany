#!/bin/bash
# Builds build/Cleany.app. Pass "debug" for a development build.
set -euo pipefail
cd "$(dirname "$0")/.."
config="${1:-release}"
app="build/Cleany.app"

swift build -c "$config" --product Cleany
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c "$config" --show-bin-path)/Cleany" "$app/Contents/MacOS/Cleany"

swift Scripts/make-icon.swift build/Cleany.iconset
iconutil -c icns build/Cleany.iconset -o "$app/Contents/Resources/Cleany.icns"

cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>app.cleany.mac</string>
  <key>CFBundleName</key><string>Cleany</string>
  <key>CFBundleExecutable</key><string>Cleany</string>
  <key>CFBundleIconFile</key><string>Cleany</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>3.1</string>
  <key>CFBundleVersion</key><string>4</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSDesktopFolderUsageDescription</key><string>Cleany measures your Desktop to show what is using space.</string>
  <key>NSDocumentsFolderUsageDescription</key><string>Cleany measures your Documents to show what is using space.</string>
  <key>NSDownloadsFolderUsageDescription</key><string>Cleany measures your Downloads to show what is using space.</string>
</dict></plist>
PLIST

codesign --force --sign - "$app"
echo "Built $PWD/$app"
