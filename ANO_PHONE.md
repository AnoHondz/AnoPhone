# AnoPhone — personal iPhone assistant

Local working branch: ano/personal. Upstream: JuanQuenga/skydive-ios; base: anandx/skydive-ios (newer setup, orientation and recovery). Preserve the upstream source, copyright, and third-party notices. This is an independent local derivative, not an OpenAI or Apple app.

## First milestone (local source, not an installed build)
- Personal display name and greeting, own proposed bundle identifier, blank analytics token, feedback disabled by default. No account or device secrets are embedded.
- Retain the upstream setup, screen/microphone permission disclosures, access checks, local VPN, pause/stop, Dynamic Island behavior, and device geometry rather than adding a second control engine.
- iPhone 17 Pro Max: verify native SwiftUI layout at actual device size, safe areas and larger text sizes; test portrait and landscape before changing gesture mapping.
- Current TestFlight beta on phone reports LINK-01 (saved pairing, no first frame); first goal is to verify that setup, image capture, safe input, and stopping work before adding routines.

## Repositories and integration boundaries
- [Original SkyDive](https://github.com/JuanQuenga/skydive-ios): record upstream changes; selectively merge tested fixes only.
- [SkyPhone fork](https://github.com/anandx/skydive-ios): selected base with improved setup/recovery.
- [DeviceHub iOS](https://github.com/JaviSoto/device-hub-ios) and [WebRTC Swift package](https://github.com/stasel/WebRTC): already integrated and pinned upstream; review updates rather than duplicate.
- Evaluate [swift-dependencies](https://github.com/pointfreeco/swift-dependencies) for testable providers if custom routines need independent services. Do not add a runtime dependency until it has a clear use and compatible license/version.
- Native iOS App Intents/Shortcuts for explicit user-triggered local actions; add scoped project links or APIs only after selecting actions. No automatic messaging, purchases, private account access, or device-wide background control.
- Preserve ordinary Apple permission gates. Never bypass ChatGPT account eligibility, signing or OS security. Store credentials in Keychain, not source.

## Build and test path
A Windows workstation can edit the project. Xcode 27 on macOS is needed for native build/test. TestFlight distribution requires an Apple Developer Program team; personal free Apple ID installation is limited by capability and signing support. The upstream external-tunnel demo describes a free-account route, but this branch has not been built or verified for that path. Do not change app entitlements or OAuth callback handling just to force an installation. Do not attempt co-install alongside the existing beta until URL scheme conflicts and signed identifiers have been reviewed.

No GitHub deployment, account login, paid service, driver change, signing or installation is performed by this milestone.

## New native command center
User-triggered focus timer with local notification, persisted locally; direct user-selected workspace links and reusable read-only voice routine suggestions copied to a local expiring clipboard. The view does not initiate screen sharing, agent commands, network requests of its own, or actions in other apps without the user's link tap. Opens from the idle home page, not during a live session. Native build/device test pending.

Local typed commands are intentionally allow-listed (start/stop focus, open approved workspace links); all other text is rejected. Swift test harness: swiftc Examples/CellUseDemo/AnoRoutine.swift Tests/AnoPhone/AnoRoutineTests.swift -o /tmp/ano-routine-tests && /tmp/ano-routine-tests (Mac/Linux Swift 6). Native SwiftUI and signed-device tests remain required.

## External VPN experimental build
This separate branch follows the design of the public Apache-licensed first change in upstream draft PR [JuanQuenga#14 (6818619)](https://github.com/JuanQuenga/skydive-ios/commit/68186193da9f4cf412cc801b7af66f9157be5545), adapted for the newer fork. It does not use or statically link the later AGPL relay. Preserves the same authenticated peer, account eligibility checks, Developer Mode and fresh-frame controls. No embedded packet-tunnel extension or time-sensitive notification capability is requested. Instead, the app checks the exact LocalDevVPN route, refuses to connect without it, and never creates, enables or manages a VPN profile. Use the separate LocalDevVPN app only if you choose to trust it, opt in to its normal iOS prompts, and manually disconnect it afterwards. No input tests against a physical phone are claimed. Signing with a normal Apple ID and actual device operation are unverified.
