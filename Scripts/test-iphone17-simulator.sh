#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
LAB="$PWD/.build/iphone17-lab"
mkdir -p "$LAB"
git rev-parse HEAD > "$LAB/source-commit.txt"
xcodebuild -version > "$LAB/xcode-version.txt"
# Match the physical phone model exactly; never silently substitute another.
xcrun simctl list devices available -j > "$LAB/devices.json"
DEVICE=$(python3 - "$LAB/devices.json" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
matches=[(r,x) for r,xs in d["devices"].items() for x in xs if "iOS" in r and x.get("isAvailable") and x["name"]=="iPhone 17 Pro Max"]
if not matches: raise SystemExit("Exact iPhone 17 Pro Max simulator not available")
print(sorted(matches,key=lambda p:p[0],reverse=True)[0][1]["udid"])
PY
)
xcrun simctl boot "$DEVICE" || xcrun simctl list devices booted | grep -F "$DEVICE"
xcrun simctl bootstatus "$DEVICE" -b
xcodebuild -project CellUseDemo.xcodeproj -scheme CellUseDemo -skipMacroValidation \
  -configuration Debug -destination "platform=iOS Simulator,id=$DEVICE" \
  -derivedDataPath .build/SimulatorData CODE_SIGNING_ALLOWED=NO build | tee "$LAB/simulator-build.log"
APP="$PWD/.build/SimulatorData/Build/Products/Debug-iphonesimulator/CellUseDemo.app"
test -d "$APP"
BUNDLE=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Info.plist")
printf 'Simulator: iPhone 17 Pro Max\nBundle version: %s\n' "$VERSION" > "$LAB/result.txt"
xcrun simctl install "$DEVICE" "$APP"
LAUNCH=$(xcrun simctl launch --terminate-running-process "$DEVICE" "$BUNDLE")
printf '%s\n' "$LAUNCH" >> "$LAB/result.txt"
PID=$(printf '%s\n' "$LAUNCH" | awk '{print $NF}')
sleep 8
kill -0 "$PID"
xcrun simctl io "$DEVICE" screenshot "$LAB/launch.png"
printf 'Simulator app launched and still running after eight seconds.\n' >> "$LAB/result.txt"
printf 'Not verified: physical Developer Mode, device pairing, actual local VPN, secure DeviceHub transport or live screen/touch.\n' >> "$LAB/result.txt"
# Exercise the upstream bounded first-frame geometry retry unit test on the host.
cargo test --manifest-path .build/devicehub/Rust/Cargo.toml --package device-hub-ffi --locked first_frame_geometry_retry_never_publishes_an_unverified_display -- --nocapture | tee "$LAB/link01-test.log"
grep -Eq '1 passed; 0 failed' "$LAB/link01-test.log"
printf 'Upstream bounded first-frame geometry retry unit test passed.\n' >> "$LAB/result.txt"
