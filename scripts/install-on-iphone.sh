#!/bin/bash
# Builds the app (Release) and installs it on a connected iPhone, over cable or Wi-Fi.
# The app is not launched.
#
# Usage: scripts/install-on-iphone.sh [device-udid]
#
# Without a UDID, the first paired, connected physical iPhone is used.
# Signing uses the team from Config/Local.xcconfig (see README); Xcode must be
# signed in to that Apple account so automatic signing can create profiles.
set -euo pipefail

cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

if [ ! -f Config/Local.xcconfig ]; then
    echo "error: Config/Local.xcconfig is missing. Copy Config/Local.xcconfig.example and set your team ID." >&2
    exit 1
fi

device="${1:-}"
if [ -z "$device" ]; then
    devices_json="$(mktemp)"
    trap 'rm -f "$devices_json"' EXIT
    xcrun devicectl list devices --quiet --json-output "$devices_json" >/dev/null
    device="$(python3 -I - "$devices_json" <<'EOF'
import json, sys
devices = json.load(open(sys.argv[1]))["result"]["devices"]
for d in devices:
    hw, conn = d.get("hardwareProperties", {}), d.get("connectionProperties", {})
    if (hw.get("reality") == "physical" and hw.get("platform") == "iOS"
            and conn.get("pairingState") == "paired" and conn.get("tunnelState") == "connected"):
        print(hw["udid"])
        break
EOF
)"
    if [ -z "$device" ]; then
        echo "error: No connected iPhone found. Unlock it and make sure it is on the same Wi-Fi as this Mac." >&2
        exit 1
    fi
fi

derived_data="build/DerivedData"
echo "Building for device $device..."
xcodebuild build \
    -project Universal.xcodeproj \
    -scheme Universal \
    -configuration Release \
    -destination "id=$device" \
    -derivedDataPath "$derived_data" \
    -allowProvisioningUpdates \
    -quiet

app="$derived_data/Build/Products/Release-iphoneos/Universal.app"
echo "Installing $app..."
xcrun devicectl device install app --device "$device" "$app"
echo "Installed. Open the app on your iPhone."
