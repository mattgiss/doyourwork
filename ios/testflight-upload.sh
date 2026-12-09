#!/bin/bash
# Archive the iPhone app, upload it to TestFlight, and fill in that build's "What to Test" from
# "Next build" in TESTING-NOTES.md.
#
#   ios/testflight-upload.sh
#
# Reads ASC_KEY_ID, ASC_ISSUER_ID and TEAM_ID from the environment or from
# ~/.appstoreconnect/doyourwork-upload.env (kept off the repo), and uses the App Store Connect
# key at ~/.appstoreconnect/private_keys/AuthKey_$ASC_KEY_ID.p8. The key is only ever passed
# by path: to xcodebuild, and to tools/testflight-notes.swift, which signs its API requests with it.
set -euo pipefail
cd "$(dirname "$0")"
CONFIG="$HOME/.appstoreconnect/doyourwork-upload.env"
[ -f "$CONFIG" ] && source "$CONFIG"
: "${ASC_KEY_ID:?set ASC_KEY_ID, or put it in $CONFIG}"
: "${ASC_ISSUER_ID:?set ASC_ISSUER_ID, or put it in $CONFIG}"
: "${TEAM_ID:?set TEAM_ID, or put it in $CONFIG}"
KEY="$HOME/.appstoreconnect/private_keys/AuthKey_$ASC_KEY_ID.p8"
[ -f "$KEY" ] || { echo "No App Store Connect key at $KEY" >&2; exit 1; }
AUTH=(-allowProvisioningUpdates -authenticationKeyPath "$KEY" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")

# Check the notes before spending ten minutes on an archive.
swift tools/testflight-notes.swift --key "$KEY" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID" --notes ../TESTING-NOTES.md --dry-run >/dev/null

BUILD=$(date -u +%Y%m%d%H%M)
ARCHIVE="build/DOYOURWORK-$BUILD.xcarchive"
xcodebuild archive -project DOYOURWORK.xcodeproj -scheme DOYOURWORK -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" "${AUTH[@]}" \
  DEVELOPMENT_TEAM="$TEAM_ID" CURRENT_PROJECT_VERSION="$BUILD" -quiet

OPTIONS=$(mktemp -t ExportOptions).plist
cat > "$OPTIONS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST
if ! xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "build/export-$BUILD" \
     -exportOptionsPlist "$OPTIONS" "${AUTH[@]}" 2>&1 | tee "build/export-$BUILD.log" | grep -E "error:|EXPORT"; then :; fi
grep -q "EXPORT SUCCEEDED" "build/export-$BUILD.log" || {
  echo "Upload failed. Upload $ARCHIVE from Xcode's Organizer (Distribute App, App Store Connect, Upload)." >&2
  exit 1
}
echo "Uploaded build $BUILD."

swift tools/testflight-notes.swift --key "$KEY" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID" \
  --build "$BUILD" --notes ../TESTING-NOTES.md || {
  echo "Couldn't set What to Test. Paste \"Next build\" from TESTING-NOTES.md into build $BUILD in TestFlight." >&2
  exit 1
}
