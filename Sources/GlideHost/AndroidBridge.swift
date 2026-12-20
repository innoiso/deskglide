import Foundation
import Network

/// The phone listens only on an abstract UNIX socket. The selected, already
/// authorized ADB transport forwards that socket to a temporary loopback port.
final class AndroidBridge {
    struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    let port: NWEndpoint.Port
    let hello: Data
    private let adb: URL
    private let serial: String

    private init(_ adb: URL, _ serial: String, port: NWEndpoint.Port, key: String) {
        self.adb = adb
        self.serial = serial
        self.port = port
        self.hello = Data("DG1 \(key)\n".utf8)
    }

    private static func run(_ adb: URL, _ args: [String]) throws -> String {
        let p = Process()
        let out = Pipe()
        p.executableURL = adb
        p.arguments = args
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        try p.run()
        let deadline = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 6, execute: deadline)
        defer { deadline.cancel() }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0, data.count < 65536, let text = String(data: data, encoding: .utf8) else {
            throw Failure("In the Android debug build, start the camera, choose Try buttons, then ADB link.")
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func connect() throws -> AndroidBridge {
        let paths = [
            NSHomeDirectory() + "/Library/Android/sdk/platform-tools/adb", "/opt/homebrew/bin/adb",
            "/usr/local/bin/adb",
        ]
        guard let path = paths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw Failure("Install Android SDK platform-tools to use ADB.")
        }
        let adb = URL(fileURLWithPath: path)
        let serial = try selectedSerial(
            from: run(adb, ["devices", "-l"]), preferred: ProcessInfo.processInfo.environment["ANDROID_SERIAL"])
        return try connect(adb: adb, serial: serial)
    }

    static func selectedSerial(from devices: String, preferred: String?) throws -> String {
        let phones = devices.split(whereSeparator: \.isNewline).filter { row in
            let parts = row.split(whereSeparator: \.isWhitespace)
            return parts.count >= 2 && parts[1] == "device" && !parts[0].hasPrefix("emulator-")
        }
        let candidates = phones.filter { row in
            guard let preferred else { return true }
            return row.split(whereSeparator: \.isWhitespace).first.map(String.init) == preferred
        }
        guard candidates.count == 1, let id = candidates[0].split(whereSeparator: \.isWhitespace).first else {
            throw Failure("Connect one authorized Pixel by USB or wireless ADB.")
        }
        return String(id)
    }

    private static func connect(adb: URL, serial: String) throws -> AndroidBridge {
        let offer = try run(
            adb, ["-s", serial, "shell", "run-as", "com.innoiso.deskglide", "cat", "files/deskglide-link"])
        let fields = offer.components(separatedBy: " ")
        let allowed = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
        guard fields.count == 2, fields[0].hasPrefix("deskglide-"), fields[0].count == 53,
            fields[1].count == 43, fields.allSatisfy({ $0.unicodeScalars.allSatisfy(allowed.contains) })
        else {
            throw Failure("Invalid ADB pairing. Tap ADB link again.")
        }
        let value = try run(adb, ["-s", serial, "forward", "tcp:0", "localabstract:" + fields[0]])
        guard let raw = UInt16(value), raw != 0, let port = NWEndpoint.Port(rawValue: raw) else {
            throw Failure("Could not create the local ADB tunnel.")
        }
        return AndroidBridge(adb, serial, port: port, key: fields[1])
    }

    deinit {
        let args = ["-s", serial, "forward", "--remove", "tcp:\(port.rawValue)"]
        let adb = self.adb
        DispatchQueue.global().async { _ = try? AndroidBridge.run(adb, args) }
    }
}
