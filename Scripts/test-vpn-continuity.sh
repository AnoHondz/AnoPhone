#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Exercise the actual local check cleanup with deterministic route ownership.
cat > "$tmp/ready.swift" <<'SWIFT'
import Foundation
enum Phase { case active, inactive }
enum Stage { case finding, ready }
enum Step { case ready }
enum Event { case step(Step) }
struct Setup {
    var firstSetup = true, returning = false
    var phase = Phase.active
    var stage = Stage.finding
    var onFirstReady: (() -> Void)?
    var journey: Setup { self }
    func record(_ event: Event) {}
SWIFT
sed -n '/^    private func finishReady() {/,/^    }$/p' Examples/CellUseDemo/PhoneSetup.swift | sed 's/private func/mutating func/' >> "$tmp/ready.swift"
cat >> "$tmp/ready.swift" <<'SWIFT'
}
var runs = 0
for first in [false, true] {
    for phase in [Phase.inactive, .active] {
        var setup = Setup(firstSetup:first, phase:phase, onFirstReady:{ runs += 1 })
        setup.finishReady()
        setup.finishReady()
        precondition(setup.returning && setup.stage == .ready)
        precondition(runs == (first && phase == .active ? 1 : 0))
    }
}
SWIFT
swift "$tmp/ready.swift"
cat > "$tmp/check.swift" <<'SWIFT'
import Foundation
@MainActor enum SkyPhoneAnalytics {
    static var setupEvents: [String] = []
    static func tapCheck(_ outcome: String, onboarding: Bool) {
        if onboarding { setupEvents.append(outcome) }
    }
}
@MainActor final class Fixture {
    enum Phase { case active }
    var phase = Phase.active
    var running = true, passed = false, interrupted = false, status = ""
    var finishSetup: ((Bool) -> Void)?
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
        precondition(SkyPhoneAnalytics.setupEvents.isEmpty)
        let setup = Fixture()
        setup.finishSetup = { _ in fatalError("A local check must not request a session") }
        await setup.check()
        precondition(setup.submitted == 1 && !setup.passed && !setup.disconnected)
        setup.running = true
        setup.selfTapPassed = true
        await setup.check()
        precondition(setup.submitted == 2 && setup.passed && !setup.disconnected)
        let interrupted = Fixture()
        interrupted.finishSetup = setup.finishSetup
        interrupted.interrupted = true
        await interrupted.check()
        precondition(interrupted.submitted == 0 && !interrupted.passed)
        precondition(SkyPhoneAnalytics.setupEvents == ["started","failed","started","verified","started","interrupted"])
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
