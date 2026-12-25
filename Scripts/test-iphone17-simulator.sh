#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
LAB="$PWD/.build/iphone17-lab"
mkdir -p "$LAB"
git rev-parse HEAD > "$LAB/source-commit.txt"
xcodebuild -version > "$LAB/xcode-version.txt"
uname -m | grep -Fx arm64
# Verify Xcode 27 before the lab build.
grep -E '^Xcode 27(\.|$)' "$LAB/xcode-version.txt" >/dev/null
# Locate or create the exact hardware profile on a compatible installed runtime.
xcrun simctl list -j > "$LAB/simctl-inventory.json"
SDK=$(xcrun --sdk iphonesimulator --show-sdk-version)
DEVICE=$(python3 - "$LAB/simctl-inventory.json" "$SDK" <<'PY'
import json, subprocess, sys
d=json.load(open(sys.argv[1]))
def ver(x):
    return tuple(int(p) for p in x.split("."))
sdk=ver(sys.argv[2])
expected="iPhone 17 Pro Max"
types=[t for t in d["devicetypes"] if t.get("name")==expected]
if len(types)!=1:
    raise SystemExit("Exact iPhone 17 Pro Max device type not installed")
typeid=types[0]["identifier"]
runtimes=[]
for r in d["runtimes"]:
    if not r.get("isAvailable") or "iOS-" not in r["identifier"]: continue
    v=ver(r["version"])
    if v < (27,0) or v[:2] > sdk[:2]: continue
    supported=r.get("supportedDeviceTypes")
    if supported and not any(t.get("identifier")==typeid for t in supported): continue
    runtimes.append(r)
if not runtimes:
    raise SystemExit("No installed compatible iOS 27 runtime for the exact model")
for r in sorted(runtimes,key=lambda x: ver(x["version"]), reverse=True):
    for device in d["devices"].get(r["identifier"],[]):
        if device.get("isAvailable") and device.get("deviceTypeIdentifier")==typeid:
            print(device["udid"]); sys.exit(0)
for r in sorted(runtimes,key=lambda x: ver(x["version"]), reverse=True):
    result=subprocess.run(["xcrun","simctl","create",expected,typeid,r["identifier"]],capture_output=True,text=True)
    if result.returncode==0:
        print(result.stdout.strip()); sys.exit(0)
    print("Exact-model creation failed for",r["version"],result.stderr.strip(),file=sys.stderr)
raise SystemExit("Could not create exact-model simulator on any compatible iOS 27 runtime")
PY
)
printf 'Exact model selected: %s\n' "$DEVICE" | tee "$LAB/device.txt"
# Compile before booting to keep simulator background work out of the compiler.
# Reuse a single SwiftPM checkout directory and explicitly target arm64.
mkdir -p .build/SimulatorData/SourcePackages
xcodebuild -resolvePackageDependencies -project CellUseDemo.xcodeproj -scheme CellUseDemo \
  -derivedDataPath .build/SimulatorData \
  -clonedSourcePackagesDirPath .build/SimulatorData/SourcePackages | tee "$LAB/packages.log"
xcodebuild -project CellUseDemo.xcodeproj -scheme CellUseDemo -skipMacroValidation \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .build/SimulatorData \
  -clonedSourcePackagesDirPath .build/SimulatorData/SourcePackages \
  -resultBundlePath "$LAB/simulator-build.xcresult" \
  ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build | tee "$LAB/simulator-build.log"
# The exact model is known; boot/install only after the generic simulator binary exists.
xcrun simctl boot "$DEVICE" || xcrun simctl list devices booted | grep -F "$DEVICE"
xcrun simctl bootstatus "$DEVICE" -b
APP="$PWD/.build/SimulatorData/Build/Products/Debug-iphonesimulator/CellUseDemo.app"
test -d "$APP"
BUNDLE=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Info.plist")
printf 'Simulator: iPhone 17 Pro Max\nBundle version: %s\n' "$VERSION" > "$LAB/result.txt"
xcrun simctl install "$DEVICE" "$APP"
LAUNCH=$(xcrun simctl launch --terminate-running-process "$DEVICE" "$BUNDLE")
printf '%s\n' "$LAUNCH" >> "$LAB/result.txt"
PID=$(printf '%s\n' "$LAUNCH" | awk '{print $NF}')
[[ "$PID" =~ ^[0-9]+$ ]]
sleep 8
kill -0 "$PID"
xcrun simctl io "$DEVICE" screenshot "$LAB/launch.png"
printf 'Simulator app launched and still running after eight seconds.\n' >> "$LAB/result.txt"
printf 'Not verified: physical Developer Mode, device pairing, actual local VPN, secure DeviceHub transport or live screen/touch.\n' >> "$LAB/result.txt"
# Native first-frame regression runs separately on Linux, even if simulator provisioning fails.
