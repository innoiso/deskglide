import GlideCore
import GlideHost
import GlideLink
import Network
import XCTest

final class LinkTests: XCTestCase {
    func testEncryptedLoopbackCarriesCameraAndGestures() throws { try pair(matching: true) }
    func testWrongSecretRejected() throws { try pair(matching: false) }

    private func pair(matching: Bool) throws {
        let key = Pairing()
        let parts = key.code.split(separator: ".")
        let wrong =
            String(parts[0]) + "." + String(parts[1]) + "." + String(Pairing().code.split(separator: ".")[2])
        let scanned = try XCTUnwrap(Pairing(code: matching ? key.code : wrong))
        let listener = try NWListener(using: key.parameters(), on: .any)
        let done = expectation(description: "Authenticated exchange")
        var phone: Channel<Ticket>?
        var mac: Channel<Packet>?
        var completed = false
        var accepted = false
        let sink = Sink()
        let host = Host(output: sink, previewOnly: true)
        func finish() {
            guard !completed else { return }
            completed = true
            done.fulfill()
        }
        listener.newConnectionHandler = { c in
            let peer = Channel<Packet>(c)
            mac = peer
            peer.opened = {
                accepted = true
                XCTAssertTrue(matching)
                host.connect(at: 10)
                if let ticket = try? host.tick(at: 10) { mac?.send(ticket) }
            }
            peer.received = { packet in
                try host.receive(packet, at: 10.01)
                if packet.n == 4 { finish() }
            }
            peer.closed = { _ in if !matching { finish() } }
            peer.start(timeout: 4)
        }
        listener.stateUpdateHandler = { state in
            if case .ready = state, let port = listener.port {
                let client = Channel<Ticket>(
                    NWConnection(host: "127.0.0.1", port: port, using: scanned.parameters()))
                phone = client
                client.received = { t in
                    XCTAssertFalse(t.armed)
                    phone?.send(
                        Packet(
                            .frame, n: 1, ticket: t.ticket, delta: Vector(11, -4), count: 23, fps: 30,
                            confidence: 87))
                    phone?.send(Packet(.left, n: 2, ticket: t.ticket))
                    phone?.send(Packet(.drag, n: 3, ticket: t.ticket))
                    phone?.send(Packet(.up, n: 4, ticket: t.ticket))
                }
                client.closed = { error in
                    if matching && !completed { XCTFail("Premature close: \(error)") }
                    finish()
                }
                client.start(timeout: 4)
            }
        }
        listener.start(queue: .main)
        wait(for: [done], timeout: 7)
        XCTAssertEqual(accepted, matching)
        if matching {
            XCTAssertEqual(host.received, 4)
            XCTAssertTrue(host.position.x > 500)
            XCTAssertEqual(host.lastAction, "Dropped")
        }
        XCTAssertEqual(sink.actions, [])
        phone?.close()
        mac?.close()
        listener.cancel()
        listener.newConnectionHandler = nil
        listener.stateUpdateHandler = nil
    }
}
