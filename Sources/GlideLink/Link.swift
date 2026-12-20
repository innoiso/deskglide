import Foundation
import GlideCore
import Network
import Security

/// One-use QR payload. Only the service label is advertised over Bonjour.
public struct Pairing {
    public static let type = "_deskglide._tcp"
    public let name: String
    private let key: Data
    public private(set) var route: PairingRoute?
    public var code: String {
        let body = "\(name).\(key.base64EncodedString())"
        guard let route else { return "DG1." + body }
        return "DG2.\(body):\(route.port):\(route.addresses.joined(separator: ","))"
    }
    public var endpoint: NWEndpoint {
        route?.endpoint ?? .service(name: name, type: Self.type, domain: "local.", interface: nil)
    }

    public func routed(_ route: PairingRoute?) -> Pairing {
        var copy = self
        copy.route = route
        return copy
    }

    public init() {
        var rng = SystemRandomNumberGenerator()
        name = "Glide-" + UUID().uuidString.prefix(8).lowercased()
        key = Data((0..<32).map { _ in UInt8.random(in: 0...255, using: &rng) })
    }

    public init?(code: String) {
        guard code.utf8.count <= 128 else { return nil }
        let fields = code.components(separatedBy: ":")
        let items = fields[0].split(separator: ".", omittingEmptySubsequences: false)
        guard items.count == 3, items[1].hasPrefix("Glide-"),
            items[1].utf8.count == 14,
            items[1].dropFirst(6).utf8.allSatisfy({ "0123456789abcdef".utf8.contains($0) }),
            let bytes = Data(base64Encoded: String(items[2])), bytes.count == 32,
            bytes.base64EncodedString() == items[2]
        else { return nil }
        if items[0] == "DG2" {
            guard fields.count == 3, let number = UInt16(fields[1]), String(number) == fields[1],
                let hint = PairingRoute(port: number, addresses: fields[2].components(separatedBy: ","))
            else { return nil }
            route = hint
        } else if items[0] != "DG1" || fields.count != 1 {
            return nil
        }
        name = String(items[1])
        key = bytes
    }

    public func parameters() -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let options = tls.securityProtocolOptions
        let psk = key.withUnsafeBytes { DispatchData(bytes: $0) }
        let identity = Data(name.utf8).withUnsafeBytes { DispatchData(bytes: $0) }
        sec_protocol_options_add_pre_shared_key(options, psk as __DispatchData, identity as __DispatchData)
        sec_protocol_options_set_min_tls_protocol_version(options, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(options, .TLSv12)
        // The same authenticated PSK suite on client and server, no certificate fallback.
        sec_protocol_options_append_tls_ciphersuite(options, tls_ciphersuite_t(rawValue: 0x00A8)!)
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        let params = NWParameters(tls: tls, tcp: tcp)
        params.acceptLocalOnly = true
        params.prohibitedInterfaceTypes = [.cellular]
        return params
    }
}

public enum LinkError: LocalizedError {
    case closed, timeout, overloaded, authentication, network
    public var errorDescription: String? {
        switch self {
        case .closed: return "Link closed. Pair again to reconnect."
        case .timeout: return "No response. Check the connection and Local Network access."
        case .overloaded: return "Link too slow. Stopped to avoid delayed input."
        case .authentication: return "Pairing failed. Scan a new code."
        case .network: return "Network unavailable. Check Wi-Fi and Local Network access."
        }
    }
}

/// A short, ordered, bounded message stream. All callbacks and use are on the main queue.
public final class Channel<Incoming: Decodable> {
    private let connection: NWConnection
    private let requirePSK: Bool
    private var lines = Lines<Incoming>()
    private var pending = 0
    private var ended = false
    public private(set) var ready = false
    public var opened: () -> Void = {}
    public var received: (Incoming) throws -> Void = { _ in }
    public var closed: (Error) -> Void = { _ in }

    public init(_ connection: NWConnection, requirePSK: Bool = true) {
        self.connection = connection
        self.requirePSK = requirePSK
    }

    public func start(timeout: TimeInterval = 8) {
        connection.stateUpdateHandler = { [weak self] state in
            guard let self, !self.ended else { return }
            switch state {
            case .ready:
                if self.requirePSK {
                    guard
                        let tls = self.connection.metadata(definition: NWProtocolTLS.definition)
                            as? NWProtocolTLS.Metadata,
                        sec_protocol_metadata_get_negotiated_tls_ciphersuite(tls.securityProtocolMetadata).rawValue
                            == 0x00A8
                    else {
                        self.close(LinkError.authentication)
                        return
                    }
                }
                self.ready = true
                self.opened()
                self.read()
            case .failed(let error):
                if case .tls = error {
                    self.close(LinkError.authentication)
                } else {
                    self.close(LinkError.network)
                }
            case .waiting:
                if self.ready { self.close(LinkError.network) }
            case .cancelled: self.close()
            default: break
            }
        }
        connection.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in
            if self?.ready == false { self?.close(LinkError.timeout) }
        }
    }

    public func send(_ value: some Encodable) {
        do { try sendBytes(encodeLine(value)) } catch { close(error) }
    }

    public func sendBytes(_ data: Data) throws {
        guard ready, !ended, pending < 12, data.count <= 321 else { throw LinkError.overloaded }
        pending += 1
        connection.send(
            content: data,
            completion: .contentProcessed { [weak self] error in
                guard let self else { return }
                self.pending -= 1
                if error != nil { self.close(LinkError.network) }
            })
    }

    private func read() {
        guard ready, !ended else { return }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, eof, error in
            guard let self, !self.ended else { return }
            // Do not act on queued input from a peer that has already gone away.
            guard error == nil, !eof, let data, !data.isEmpty else {
                self.close()
                return
            }
            do {
                for item in try self.lines.decode(data) {
                    if self.ended { return }
                    try self.received(item)
                }
                self.read()
            } catch { self.close(error) }
        }
    }

    public func close(_ error: Error = LinkError.closed) {
        guard !ended else { return }
        ended = true
        ready = false
        connection.stateUpdateHandler = nil
        connection.cancel()
        let callback = closed
        opened = {}
        received = { _ in }
        closed = { _ in }
        callback(error)
    }

    deinit { connection.cancel() }
}
