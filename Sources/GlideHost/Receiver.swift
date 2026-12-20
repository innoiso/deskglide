import Foundation
import GlideCore
import GlideLink
import Network

public final class Receiver {
    public let host: Host
    public var changed: () -> Void = {}
    public var failed: (String) -> Void = { _ in }
    public private(set) var pairing: Pairing?
    public private(set) var expiresAt = 0.0
    public private(set) var status = "Ready to pair"
    public private(set) var label = ""
    var listeningPort: UInt16? { listener?.port?.rawValue }
    private var listener: NWListener?
    private var attempts: [ObjectIdentifier: Channel<Packet>] = [:]
    private var active: Channel<Packet>?
    private var timer: DispatchSourceTimer?
    private var bridge: AndroidBridge?
    private var session = UUID()
    public var now: Double { ProcessInfo.processInfo.systemUptime }
    public init(host: Host) { self.host = host }

    public func pairPhone() {
        stop()
        expiresAt = now + 180
        label = "Phone"
        status = "Preparing secure pairing…"
        let offer = Pairing()
        do {
            let listener = try NWListener(using: offer.parameters())
            self.listener = listener
            listener.service = NWListener.Service(name: offer.name, type: Pairing.type)
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                guard let self, let listener, self.listener === listener else { return }
                switch state {
                case .ready:
                    self.pairing = offer.routed(listener.port.flatMap { PairingRoute.local(port: $0.rawValue) })
                    self.status = "Scan this code in DeskGlide"
                    self.changed()
                case .waiting:
                    self.status = "Allow Local Network access to pair."
                    self.changed()
                case .failed: self.problem("Pairing unavailable. Check Local Network access.")
                default: break
                }
            }
            listener.newConnectionHandler = { [weak self, weak listener] connection in
                guard let self, let listener, self.listener === listener, self.attempts.count < 4 else {
                    connection.cancel()
                    return
                }
                self.accept(Channel<Packet>(connection))
            }
            listener.start(queue: .main)
            let token = session
            DispatchQueue.main.asyncAfter(deadline: .now() + 180) { [weak self] in
                guard let self, self.session == token, self.active == nil else { return }
                self.problem("Pairing expired. Request a new code.")
            }
            changed()
        } catch { problem("Could not open the local receiver.") }
    }

    public func pairAndroid() {
        stop()
        label = "Pixel"
        status = "Looking for DeskGlide over ADB…"
        let token = session
        changed()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try AndroidBridge.connect() }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.session == token else { return }
                do {
                    let tunnel = try result.get()
                    self.bridge = tunnel
                    let tcp = NWProtocolTCP.Options()
                    tcp.noDelay = true
                    let c = NWConnection(
                        host: "127.0.0.1", port: tunnel.port, using: NWParameters(tls: nil, tcp: tcp))
                    self.accept(Channel<Packet>(c, requirePSK: false), hello: tunnel.hello)
                } catch { self.problem(error.localizedDescription) }
            }
        }
    }

    private func accept(_ channel: Channel<Packet>, hello: Data? = nil) {
        let key = ObjectIdentifier(channel)
        attempts[key] = channel
        channel.opened = { [weak self, weak channel] in
            guard let self, let channel, self.active == nil else {
                channel?.close()
                return
            }
            if let hello {
                do { try channel.sendBytes(hello) } catch {
                    self.problem("ADB pairing failed.")
                    return
                }
            }
            self.attempts[key] = nil
            self.active = channel
            self.cancelOffers()
            self.host.connect(at: self.now)
            self.status = "Connected · preview only"
            self.heartbeat()
            let timer = DispatchSource.makeTimerSource(queue: .main)
            timer.schedule(deadline: .now() + 0.10, repeating: 0.10)
            timer.setEventHandler { [weak self] in self?.heartbeat() }
            timer.resume()
            self.timer = timer
            self.changed()
        }
        channel.received = { [weak self, weak channel] packet in
            guard let self, let channel, self.active === channel else { return }
            try self.host.receive(packet, at: self.now)
            self.changed()
        }
        channel.closed = { [weak self, weak channel] error in
            guard let self, let channel else { return }
            self.attempts[key] = nil
            if self.active === channel || self.bridge != nil { self.problem(error.localizedDescription) }
        }
        channel.start()
    }

    private func cancelOffers() {
        listener?.cancel()
        listener = nil
        pairing = nil
        expiresAt = 0
        let others = Array(attempts.values)
        attempts.removeAll()
        for c in others {
            c.closed = { _ in }
            c.close()
        }
    }

    private func heartbeat() {
        guard let active else { return }
        do {
            let ticket = try host.tick(at: now)
            status = host.armed ? "Mac control on" : "Connected · preview only"
            active.send(ticket)
            changed()
        } catch { problem("Phone input timed out. Pair again.") }
    }

    @discardableResult public func enable() -> Bool {
        guard host.arm(at: now) else { return false }
        heartbeat()
        return host.armed
    }

    public func preview() {
        host.disarm()
        heartbeat()
    }

    private func problem(_ message: String) {
        stop(message)
        failed(message)
    }

    public func stop(_ message: String = "Ready to pair") {
        session = UUID()
        host.disconnect()
        timer?.cancel()
        timer = nil
        active?.closed = { _ in }
        active?.close()
        active = nil
        cancelOffers()
        bridge = nil
        status = message
        label = ""
        changed()
    }
}
