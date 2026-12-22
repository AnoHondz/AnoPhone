#if canImport(Darwin)
import Darwin
import Foundation

/// Test only the standard virtual peer. Never inspect another provider's profile.
/// An ordinary default VPN route is insufficient. Require the expected local
/// tunnel address and a round trip to this process's own ephemeral UDP port.
/// This is a routing check only. Native pairing and peer verification still apply.
enum ExistingLocalRoute {
    static func interfaceIndex() -> UInt32? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let head else { return nil }
        defer { freeifaddrs(head) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = head
        while let entry = cursor {
            defer { cursor = entry.pointee.ifa_next }
            let item = entry.pointee
            guard let addr = item.ifa_addr, addr.pointee.sa_family == AF_INET,
                  item.ifa_flags & UInt32(IFF_UP) != 0,
                  String(cString:item.ifa_name).hasPrefix("utun") else { continue }
            let ip = addr.withMemoryRebound(to:sockaddr_in.self, capacity:1) { $0.pointee.sin_addr.s_addr }
            if ip == inet_addr(TunnelConfiguration.standard.interfaceAddress) {
                let index = if_nametoindex(item.ifa_name)
                if index != 0 { return index }
            }
        }
        return nil
    }

    static func verify() async -> UInt32? {
        guard let index = interfaceIndex(), !Task.isCancelled else { return nil }
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var bound = index
        let size = socklen_t(MemoryLayout<sockaddr_in>.size)
        guard setsockopt(fd, IPPROTO_IP, IP_BOUND_IF, &bound, socklen_t(MemoryLayout.size(ofValue:bound))) == 0,
              fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else { return nil }
        var endpoint = sockaddr_in()
        endpoint.sin_len = UInt8(size)
        endpoint.sin_family = sa_family_t(AF_INET)
        endpoint.sin_addr.s_addr = inet_addr(TunnelConfiguration.standard.interfaceAddress)
        var length = size
        let prepared = withUnsafeMutablePointer(to:&endpoint) { ptr in
            ptr.withMemoryRebound(to:sockaddr.self,capacity:1) {
                bind(fd,$0,size) == 0 && getsockname(fd,$0,&length) == 0
            }
        }
        guard prepared, endpoint.sin_port != 0 else { return nil }
        endpoint.sin_addr.s_addr = inet_addr(TunnelConfiguration.standard.deviceAddress)
        let connected = withUnsafePointer(to:&endpoint) { ptr in
            ptr.withMemoryRebound(to:sockaddr.self,capacity:1) { Darwin.connect(fd,$0,size) }
        }
        guard connected == 0 else { return nil }
        let nonce = Array(UUID().uuidString.utf8)
        guard nonce.withUnsafeBytes({ send(fd,$0.baseAddress, $0.count,0) }) == nonce.count else { return nil }
        var reply = [UInt8](repeating:0,count:nonce.count+1)
        for _ in 0..<20 {
            do { try await Task.sleep(for:.milliseconds(15)) } catch { return nil }
            let count = reply.withUnsafeMutableBytes { recv(fd,$0.baseAddress,$0.count,0) }
            if count < 0 && errno == EAGAIN { continue }
            guard count == nonce.count, reply.prefix(count).elementsEqual(nonce),
                  interfaceIndex() == index else { return nil }
            return index
        }
        return nil
    }
}
#endif
