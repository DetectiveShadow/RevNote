#!/bin/zsh
# Builds RevNote for a connected iPhone with a free (Personal Team) Apple ID and installs it.
# Free teams can't sign iCloud or push, so this build stores data on the phone only.
# Usage: scripts/run-on-iphone.sh [device-udid]
set -euo pipefail
cd "$(dirname "$0")/.."
TEAM="${REVNOTE_TEAM:-Q4FZHQ279P}"
BUNDLE="${REVNOTE_BUNDLE_ID:-com.jonathancour.revnote}"
UDID="${1:-$(xcrun devicectl list devices 2>/dev/null | awk '/physical/ && /available/ {for(i=1;i<=NF;i++) if ($i ~ /^[0-9A-F]{8}-[0-9A-F]{16}$/) {print $i; exit}}')}"
[[ -n "$UDID" ]] || { echo "No connected iPhone found. Plug it in, unlock it and trust this Mac."; exit 1; }
xcodebuild -project RevNote.xcodeproj -scheme RevNote -configuration Debug \
  -destination "id=$UDID" -derivedDataPath build/device -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM" PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE" \
  CODE_SIGN_ENTITLEMENTS=Config/RevNote-PersonalTeam.entitlements CODE_SIGN_STYLE=Automatic \
  build | grep -E "error:|warning:|BUILD" || true
APP=build/device/Build/Products/Debug-iphoneos/RevNote.app
[[ -d "$APP" ]] || { echo "Build failed."; exit 1; }
xcrun devicectl device install app --device "$UDID" "$APP"
xcrun devicectl device process launch --device "$UDID" "$BUNDLE" || echo "Installed. Open RevNote on the phone (you may need to trust the developer first)."
