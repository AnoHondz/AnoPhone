# Developer Mode discovery check

Use an unlocked physical iPhone with English system language, Wi-Fi on,
Developer Mode already enabled, and a fresh install of the app. Start
with Settings at the top level. Stop other Skydive pairing sessions.

From this directory, with the app already installed, run

```sh
xcodegen generate
xcodebuild -project DiscoveryCheck.xcodeproj -scheme PhoneChecks \
  -destination "platform=iOS,id=$DEVICE_ID" -parallel-testing-enabled NO \
  PROBE_TEAM="$TEAM_ID" PROBE_BUNDLE_ID="$APP_BUNDLE_ID" test
```

The test allows local network access, retries discovery, checks for the
pairing row in Settings, cancels, and checks withdrawal. It never toggles
Developer Mode, taps the pairing row, or configures a VPN.

## Separate first-use test

Xcode UI testing requires Developer Mode. To test the hidden switch, use
a TestFlight build on an iPhone that has never paired with a development
computer. Verify the switch is absent first. Follow the [setup guide](../../Docs/setup.md)
and record whether the switch appears before VPN setup. After the user
enables it and restarts, check that a new pairing code works. Record any
later developer image error separately. Keep passcodes and pairing data private.
