#!/bin/bash
# Builds Docket.app into build/. "./build.sh install" also puts it in Applications and opens it.
set -euo pipefail; cd "$(dirname "$0")"
xcodegen generate -q
xcodebuild -project DocketMac.xcodeproj -scheme Docket -configuration Release -destination 'generic/platform=macOS' -derivedDataPath build/work -quiet build
rm -rf build/Docket.app; cp -R build/work/Build/Products/Release/Docket.app build/Docket.app
# Signed with your own Apple Development certificate when you have one, so macOS remembers your choices between builds.
id=$(security find-identity -v -p codesigning | sed -nE 's/.*\) ([0-9A-F]{40}) "Apple Development.*/\1/p' | head -1)
codesign --force --options runtime --entitlements Docket.entitlements --sign "${id:--}" build/Docket.app
codesign --verify --strict build/Docket.app && echo "Built build/Docket.app"
if [ "${1:-}" = install ]; then osascript -e 'tell application id "app.docketlist.mac" to quit' 2>/dev/null || true; sleep 1; rm -rf /Applications/Docket.app; cp -R build/Docket.app /Applications/; open /Applications/Docket.app; fi
