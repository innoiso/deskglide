import Darwin
import Foundation
import Network

/// QR route hints let two devices on a shared home LAN pair without multicast.
/// They are never treated as DNS names. Bonjour is still used on other networks.
public struct PairingRoute: Equatable {
    public let port: UInt16
    public let addresses: [String]

    public init?(port: UInt16, addresses: [String]) {
        guard port >= 1024, (1...3).contains(addresses.count),
            Set(addresses).count == addresses.count,
            addresses.allSatisfy({ Self.privateIP($0) })
        else { return nil }
        self.port = port
        self.addresses = addresses
    }

    static func privateIP(_ text: String) -> Bool {
        guard let address = IPv4Address(text), String(describing: address) == text else { return false }
        let a = address.rawValue
        return a[0] == 10 || (a[0] == 192 && a[1] == 168) || (a[0] == 172 && (16...31).contains(Int(a[1])))
            || (a[0] == 169 && a[1] == 254)
    }

    static func interfaces() -> [(ip: String, mask: Data)] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(first) }
        var list: [(String, Data)] = []
        var next: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = next?.pointee {
            next = entry.ifa_next
            let name = String(cString: entry.ifa_name)
            guard name.hasPrefix("en") || name.hasPrefix("bridge"),
                entry.ifa_flags & UInt32(IFF_UP) != 0,
                let raw = entry.ifa_addr, raw.pointee.sa_family == AF_INET,
                let mask = entry.ifa_netmask
            else { continue }
            var ip = raw.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
            var bits = mask.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
            var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            guard inet_ntop(AF_INET, &ip, &buf, socklen_t(buf.count)) != nil else { continue }
            let address = String(cString: buf)
            if privateIP(address) && !list.contains(where: { $0.0 == address }) {
                list.append((address, Data(bytes: &bits, count: 4)))
            }
        }
        return list
    }

    public static func local(port: UInt16) -> PairingRoute? {
        PairingRoute(port: port, addresses: Array(interfaces().prefix(3).map(\.ip)))
    }

    var endpoint: NWEndpoint? {
        for (local, mask) in Self.interfaces() {
            guard let src = IPv4Address(local) else { continue }
            for text in addresses where text != local {
                guard let dest = IPv4Address(text) else { continue }
                if (0..<4).allSatisfy({ (src.rawValue[$0] & mask[$0]) == (dest.rawValue[$0] & mask[$0]) }),
                    let number = NWEndpoint.Port(rawValue: port)
                {
                    return .hostPort(host: .ipv4(dest), port: number)
                }
            }
        }
        return nil
    }
}
