import Foundation
import NetworkExtension
import PhoneProbeCore

/// An observer, not a VPN provider. The user activates a separate authorized
/// LocalDevVPN tunnel. Fail closed unless this exact peer routes through utun.
/// The original authenticated DeviceHub pairing and input gates remain intact.
@MainActor
final class AnoExternalConnection {
    static let devicePeer = "10.7.0.1"

    var status: NEVPNStatus {
        guard let route = try? ConnectionRoute(mode: .localVPN, peer: Self.devicePeer),
              VPNRouteCheck.status(for: route) == .tunnel else { return .disconnected }
        return .connected
    }
}
