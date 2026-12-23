#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Exercise the actual local check cleanup with deterministic route ownership.
cat > "$tmp/check.swift" <<'SWIFT'
import Foundation
enum SkyPhoneAnalytics { static func tapCheck(_ outcome: String) {} }
@MainActor final class Fixture {
    enum Phase { case active }
    var phase = Phase.active
    var running = true, passed = false, interrupted = false, status = ""
    var target = 0
    var model: Fixture { self }
    var localConnection: Fixture { self }
    var vpnChoice: Fixture { self }
    var agentRun: Fixture? { nil }
    var latestFrame: Fixture? { self }
    var metadata: Fixture { self }
    var receivedAt: Date { .distantFuture }
    var active = false, pairing = false, closing = false, testing = false
    var manualStartGeneration: UInt64 = 12
    var selfTapPassed = false, startsProfile = false, cancelled = false
    var message = "", lastSelfTapBlocker: String?
    var disconnected = false, stopped = false
    func confirm() async -> Bool { !cancelled }
    func restorePhone(confirmSwitch: () async -> Bool) async throws {
        guard await confirmSwitch() else { throw CancellationError() }
        if startsProfile { manualStartGeneration += 1 }
    }
    var challenge = "01234567"
    var checks = 0, submitted = 0, misses = 0
    var replaceChallenge = false
    func runSelfTap(target: Int) {
        checks += 1
        if checks <= misses {
            lastSelfTapBlocker = "markerNotFound"
            if replaceChallenge { challenge = "76543210" }
            return
        }
        submitted += 1
        if misses > 0 { selfTapPassed = true }
        lastSelfTapBlocker = selfTapPassed ? nil : "unverified"
    }
    func cancelSelfTap() {}
    func stop() async { stopped = true }
    func clearVPNWarning() {}
    func disconnect() { disconnected = true }

    static func run() async {
        for fresh in [true, false] {
            for success in [true, false] {
                let f = Fixture()
                f.startsProfile = fresh
                f.selfTapPassed = success
                await f.check()
                precondition(f.passed == success && f.stopped)
                precondition(f.disconnected == (fresh && !success))
            }
        }
        for missing in 1...3 {
            let f = Fixture()
            f.misses = missing
            await f.check()
            precondition(f.checks == min(3,missing+1))
            precondition(f.passed == (missing < 3))
            precondition(f.submitted == (missing < 3 ? 1 : 0))
            if missing == 3 { precondition(f.status.contains("No tap was sent")) }
        }
        let changed = Fixture()
        changed.misses = 1
        changed.replaceChallenge = true
        await changed.check()
        precondition(changed.checks == 1 && changed.submitted == 0 && !changed.passed)
        let noAck = Fixture()
        await noAck.check()
        precondition(noAck.checks == 1 && noAck.submitted == 1 && !noAck.passed)
        let cancel = Fixture()
        cancel.cancelled = true
        await cancel.check()
        precondition(!cancel.passed && !cancel.disconnected)
    }
SWIFT
sed -n '/^    private func check() async {/,/^    }$/p' Examples/CellUseDemo/GlideHome.swift >> "$tmp/check.swift"
cat >> "$tmp/check.swift" <<'SWIFT'
}
@main struct Main {
    static func main() async {
        await Fixture.run()
        print("VPN continuity checks passed")
    }
}
SWIFT
swiftc -swift-version 6 -parse-as-library "$tmp/check.swift" -o "$tmp/check"
"$tmp/check"

# Finishing setup must never initiate a test tap or start sharing.
python3 - <<'PY'
from pathlib import Path
home = Path("Examples/CellUseDemo/GlideHome.swift").read_text()
setup = Path("Examples/CellUseDemo/PhoneSetup.swift").read_text()
sheet = home.split('.sheet(isPresented:$setup',1)[1].split('.sheet(',1)[0]
assert 'PhoneSetup(' in sheet and 'PhoneTapCheck(' not in sheet and 'startSession()' not in sheet
assert 'onFirstReady' not in setup and 'SetupTapPanel' not in home
assert 'case .tapCheck: PhoneTapCheck(model: model)' in home
PY
