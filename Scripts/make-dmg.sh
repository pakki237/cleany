#!/bin/bash
# Builds build/Cleany.dmg, with a shortcut for dragging the app to Applications.
set -euo pipefail
cd "$(dirname "$0")/.."
./Scripts/build-app.sh release
folder="$(mktemp -d)"
trap 'rm -rf "$folder"' EXIT
ditto build/Cleany.app "$folder/Cleany.app"
ln -s /Applications "$folder/Applications"
hdiutil create -volname Cleany -srcfolder "$folder" -format UDZO -ov build/Cleany.dmg
