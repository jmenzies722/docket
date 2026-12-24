#!/bin/bash
# Builds Docket and puts it on your iPhone, over the cable or the same Wi-Fi. Your list and settings on the phone stay.
set -euo pipefail; cd "$(dirname "$0")"
list=$(mktemp); trap 'rm -f "$list"' EXIT; xcrun devicectl list devices --json-output "$list" >/dev/null
id=${1:-$(python3 -I -c 'import json,sys
for d in json.load(open(sys.argv[1]))["result"]["devices"]:
    h=d.get("hardwareProperties",{})
    if h.get("reality")=="physical" and h.get("deviceType")=="iPhone": print(h["udid"]); break' "$list")}
[ -n "$id" ] || { echo "No iPhone found. Unlock it, and connect it with a cable or the same Wi-Fi."; exit 1; }
# The team on your Apple Development certificate. DOCKET_BUNDLE_ID gives the app a name of your own, which Apple may ask for.
team=${DEVELOPMENT_TEAM:-$(security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject -nameopt multiline | sed -n 's/.*organizationalUnitName *= //p' | head -1)}
[ -n "$team" ] || { echo "Sign in to Xcode with your Apple account first: Xcode, Settings, Accounts."; exit 1; }
xcodegen generate -q
xcodebuild build -project Docket.xcodeproj -scheme Docket -configuration Release -destination 'generic/platform=iOS' -derivedDataPath build -allowProvisioningUpdates DEVELOPMENT_TEAM="$team" PRODUCT_BUNDLE_IDENTIFIER="${DOCKET_BUNDLE_ID:-app.docketlist.ios}" -quiet
app=build/Build/Products/Release-iphoneos/Docket.app; xcrun devicectl device install app --device "$id" "$app" >/dev/null
echo "Docket is on your iPhone. It opens until $(security cms -D -i "$app/embedded.mobileprovision" 2>/dev/null | plutil -extract ExpirationDate raw -)."
