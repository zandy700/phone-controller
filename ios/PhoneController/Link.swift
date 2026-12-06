import Foundation
import Network
import Observation
import QuartzCore

/// Finds the Mac helper on the local network and exchanges small UDP messages with it.
@Observable
final class Link {
    enum Status: Equatable {
        case idle, searching, connecting, connected, wrongCode, blocked
    }

    var status: Status = .idle
    var latencyMs: Double?
    var macs: [String] = []          // Macs found running the helper
    var connectedName: String?
    var code = ""

    private var browser: NWBrowser?
    private var found: [String: NWEndpoint] = [:]
    private var conn: NWConnection?
    private var target: MacTarget?
    private var lastPong: CFTimeInterval = 0
    private var lastPing: CFTimeInterval = 0
    private var retryAt: CFTimeInterval = 0

    static let port: NWEndpoint.Port = 8443

    func startBrowsing() {
        guard browser == nil else { return }
        let b = NWBrowser(for: .bonjour(type: "_phonectl._udp", domain: nil), using: NWParameters())
        b.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self else { return }
            var map: [String: NWEndpoint] = [:]
            for r in results {
                if case let .service(name, _, _, _) = r.endpoint { map[name] = r.endpoint }
            }
            self.found = map
            self.macs = map.keys.sorted()
            // The Mac we were waiting for just appeared.
            if case .service(let name)? = self.target, self.conn == nil, self.lookup(name) != nil { self.open() }
        }
        b.stateUpdateHandler = { [weak self] state in
            if case .waiting = state { self?.status = .blocked }   // Local Network access is off
            if case .failed = state { self?.browser = nil }
        }
        b.start(queue: .main)
        browser = b
    }

    func connect(to target: MacTarget) {
        self.target = target
        latencyMs = nil
        open()
    }

    func disconnect() {
        target = nil
        conn?.cancel()
        conn = nil
        status = .idle
    }

    /// The saved Mac by name. When two copies of the helper once ran, macOS named
    /// one "Mac (2)"; if that copy is gone, fall back to the same Mac without the number.
    private func lookup(_ name: String) -> NWEndpoint? {
        if let ep = found[name] { return ep }
        let base = Self.baseName(name)
        return found.first { Self.baseName($0.key) == base }?.value
    }

    private static func baseName(_ name: String) -> String {
        name.replacingOccurrences(of: #" \(\d+\)$"#, with: "", options: .regularExpression)
    }

    private func endpoint() -> NWEndpoint? {
        switch target {
        case .service(let name)?: return lookup(name)
        case .host(let host)?:
            return .hostPort(host: NWEndpoint.Host(host.trimmingCharacters(in: .whitespaces)), port: Link.port)
        case nil: return nil
        }
    }

    private func open() {
        conn?.cancel()
        conn = nil
        guard let ep = endpoint() else { status = target == nil ? .idle : .searching; return }
        let c = NWConnection(to: ep, using: .udp)
        c.stateUpdateHandler = { [weak self, weak c] state in
            guard let self, let c, c === self.conn else { return }
            if case .failed = state { self.conn = nil; self.status = .connecting }
        }
        c.start(queue: .main)
        conn = c
        if status != .wrongCode { status = .connecting }
        receive(on: c)
        sendPing()
    }

    private func receive(on c: NWConnection) {
        c.receiveMessage { [weak self, weak c] data, _, _, error in
            guard let self, let c, c === self.conn else { return }
            if let data, let msg = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                self.handle(msg)
            }
            if error == nil { self.receive(on: c) }
        }
    }

    private func handle(_ msg: [String: Any]) {
        switch msg["t"] as? String {
        case "p":
            let now = CACurrentMediaTime()
            if let id = msg["id"] as? Double {
                let ms = (now - id) * 1000
                latencyMs = latencyMs.map { $0 * 0.7 + ms * 0.3 } ?? ms
            }
            connectedName = msg["name"] as? String
            if let os = msg["os"] as? String, (os == "win") != Keys.windows {
                Keys.windows = os == "win"
                UserDefaults.standard.set(Keys.windows, forKey: "hostIsWindows")
            }
            lastPong = now
            status = .connected
        case "bad":
            status = .wrongCode
        default:
            break
        }
    }

    func send(_ message: [String: Any]) {
        guard let conn else { return }
        var m = message
        m["code"] = code
        guard let data = try? JSONSerialization.data(withJSONObject: m) else { return }
        conn.send(content: data, completion: .idempotent)
    }

    private func sendPing() {
        lastPing = CACurrentMediaTime()
        send(["t": "p", "id": lastPing])
    }

    /// Called every frame by the engine: keeps the connection checked and revived.
    func heartbeat() {
        let now = CACurrentMediaTime()
        guard target != nil else { return }
        if conn == nil {
            if now > retryAt { retryAt = now + 1; open() }
            return
        }
        if now - lastPing > 0.5 { sendPing() }
        if status == .connected && now - lastPong > 2 { status = .connecting }
        // No answer for a while: start a fresh connection (the Mac may have restarted).
        if status == .connecting && now - lastPong > 4 && now > retryAt {
            retryAt = now + 3
            open()
        }
    }
}
