import Testing
@testable import CellUseTunnel

@Suite @MainActor
struct VPNRoutePolicyTests {
    @Test func ordinaryRouteDoesNotAskOrAuthorizeANewTunnel() async throws {
        let result = try await VPNRoutePolicy.authorize([]) {
            Issue.record("Unexpected VPN prompt")
            return true
        }
        #expect(result.permits([]))
        #expect(!result.permits([4]))
    }

    @Test func keepCancelsBeforeSwitch() async {
        do {
            _ = try await VPNRoutePolicy.authorize([7]) { false }
            Issue.record("Keep should not authorize a VPN start")
        } catch {
            #expect(error is CancellationError)
        }
    }

    @Test func switchingOnlyCoversObservedInterfaces() async throws {
        var prompts = 0
        let result = try await VPNRoutePolicy.authorize([3, 4]) { prompts += 1; return true }
        #expect(prompts == 1)
        #expect(result.permits([3, 4]))
        #expect(result.permits([4]))
        #expect(!result.permits([3, 4, 5]))
        #expect(!result.permits([6]))
    }

    @Test func cancelledPromptCannotAuthorize() async {
        let task = Task {
            try await VPNRoutePolicy.authorize([3]) {
                withUnsafeCurrentTask { $0?.cancel() }
                return true
            }
        }
        do {
            _ = try await task.value
            Issue.record("Expected cancellation")
        } catch {
            #expect(error is CancellationError)
        }
    }

    #if canImport(Darwin)
    @Test func ignoresOrdinaryAndLinkLocalInterfaces() {
        let ipv4: [UInt8] = [10, 0, 0, 2]
        for name in ["en0", "pdp_ip0", "lo0", "awdl0"] {
            #expect(!ExistingLocalRoute.candidate(name:name, up:true, address:ipv4))
        }
        #expect(!ExistingLocalRoute.candidate(name:"utun1", up:false, address:ipv4))
        #expect(!ExistingLocalRoute.candidate(name:"utun1", up:true, address:[169,254,1,1]))
        #expect(!ExistingLocalRoute.candidate(name:"utun2", up:true, address:[0xfe,0x80] + Array(repeating:0, count:14)))
        #expect(ExistingLocalRoute.candidate(name:"utun5", up:true, address:ipv4))
        #expect(ExistingLocalRoute.candidate(name:"ipsec0", up:true, address:[0xfd] + Array(repeating:0, count:15)))
    }
    #endif
}
