import SwiftUI
import Observation

// MARK: - Keyboard keys the Mac helper understands

struct KeyOption: Identifiable, Hashable {
    let id: String        // name sent to the Mac
    let display: String   // what the button shows
}

enum Keys {
    /// True when the helper says it runs on Windows, so keys read Alt / Win / Enter.
    nonisolated(unsafe) static var windows = UserDefaults.standard.bool(forKey: "hostIsWindows")

    static var groups: [(title: String, keys: [KeyOption])] { [
        ("Letters", "abcdefghijklmnopqrstuvwxyz".map { KeyOption(id: String($0), display: String($0).uppercased()) }),
        ("Numbers", "1234567890".map { KeyOption(id: String($0), display: String($0)) }),
        ("Arrows", [
            KeyOption(id: "up", display: "↑"), KeyOption(id: "down", display: "↓"),
            KeyOption(id: "left", display: "←"), KeyOption(id: "right", display: "→"),
        ]),
        ("Special", [
            KeyOption(id: "space", display: "Space"), KeyOption(id: "return", display: windows ? "Enter" : "Return"),
            KeyOption(id: "escape", display: "Esc"), KeyOption(id: "tab", display: "Tab"),
            KeyOption(id: "backspace", display: windows ? "Backspace" : "Delete"), KeyOption(id: "shift", display: "Shift"),
            KeyOption(id: "control", display: "Ctrl"), KeyOption(id: "option", display: windows ? "Alt" : "Option"),
            KeyOption(id: "command", display: windows ? "Win" : "Cmd"),
        ]),
        ("Symbols", ["-", "=", "[", "]", ";", "'", ",", ".", "/", "`", "\\"].map { KeyOption(id: $0, display: $0) }),
        ("Function keys", (1...12).map { KeyOption(id: "f\($0)", display: "F\($0)") }),
    ] }

    static var all: [KeyOption] { groups.flatMap(\.keys) }
    private static var lookup: [String: String] { Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0.display) }) }
    /// A button's key can be a combo, stored as "control+shift+a".
    static func parts(_ key: String) -> [String] { key.split(separator: "+").map(String.init) }

    /// Joins keys into a combo, modifiers first (Ctrl, Option, Shift, Cmd), like Mac menus write them.
    static func combo(_ keys: [String]) -> String {
        let mods = modifiers.filter(keys.contains)
        return (mods + keys.filter { !modifiers.contains($0) }).joined(separator: "+")
    }

    static let modifiers = ["control", "option", "shift", "command"]

    static func display(_ key: String) -> String {
        parts(key).map { lookup[$0] ?? $0.uppercased() }.joined(separator: "+")
    }
}

// MARK: - Layout

enum ButtonShape: String, Codable, CaseIterable, Identifiable {
    case rounded, circle
    var id: String { rawValue }
    var title: String { self == .rounded ? "Rectangle" : "Circle" }
}

/// One on-screen button. Position and size are fractions of the screen (0…1),
/// so a layout looks the same on any iPhone. x/y is the button's center.
struct ControlButton: Identifiable, Codable, Equatable {
    var id = UUID()
    var label: String
    var key: String
    var x: Double
    var y: Double
    var w: Double
    var h: Double
    var color: Int = 0
    var shape: ButtonShape = .rounded
}

enum SteerMode: String, Codable, CaseIterable, Identifiable {
    case pwm, hold
    var id: String { rawValue }
    var title: String { self == .pwm ? "Smooth" : "Simple" }
}

struct Steering: Codable, Equatable {
    var enabled = true
    var left = "a"
    var right = "d"
    var fullLock = 30.0     // degrees of tilt for a full turn
    var deadzone = 3.0      // degrees ignored around center
    var smoothing = 0.35
    var mode: SteerMode = .pwm
    var invert = false
    var curve = 1.0         // >1 gentle near center, <1 quick near center
}

extension Steering {
    /// Older saved layouts have no `curve`, so every field falls back to its default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Steering()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        left = try c.decodeIfPresent(String.self, forKey: .left) ?? d.left
        right = try c.decodeIfPresent(String.self, forKey: .right) ?? d.right
        fullLock = try c.decodeIfPresent(Double.self, forKey: .fullLock) ?? d.fullLock
        deadzone = try c.decodeIfPresent(Double.self, forKey: .deadzone) ?? d.deadzone
        smoothing = try c.decodeIfPresent(Double.self, forKey: .smoothing) ?? d.smoothing
        mode = try c.decodeIfPresent(SteerMode.self, forKey: .mode) ?? d.mode
        invert = try c.decodeIfPresent(Bool.self, forKey: .invert) ?? d.invert
        curve = try c.decodeIfPresent(Double.self, forKey: .curve) ?? d.curve
    }

    /// Sensitivity 1 (calm) to 10 (twitchy), stored as the tilt needed for a full turn.
    var level: Double {
        get { min(10, max(1, (64 - fullLock) / 5)) }
        set { fullLock = (64 - 5 * newValue).rounded() }
    }

    struct Preset: Identifiable {
        let name, note: String
        let fullLock, deadzone, smoothing, curve: Double
        var id: String { name }
    }

    static let presets = [
        Preset(name: "Relaxed", note: "Big tilts, gentle", fullLock: 45, deadzone: 4, smoothing: 0.5, curve: 1.8),
        Preset(name: "Balanced", note: "The default", fullLock: 30, deadzone: 3, smoothing: 0.35, curve: 1),
        Preset(name: "Twitchy", note: "Small tilts, fast", fullLock: 18, deadzone: 1.5, smoothing: 0.15, curve: 0.6),
    ]

    func matches(_ p: Preset) -> Bool {
        abs(fullLock - p.fullLock) < 0.5 && abs(deadzone - p.deadzone) < 0.05
            && abs(smoothing - p.smoothing) < 0.01 && abs(curve - p.curve) < 0.01
    }

    mutating func apply(_ p: Preset) {
        fullLock = p.fullLock; deadzone = p.deadzone; smoothing = p.smoothing; curve = p.curve
    }
}

struct Layout: Codable, Equatable {
    var buttons: [ControlButton]
    var steering = Steering()

    static var racing: Layout {
        Layout(buttons: [
            ControlButton(label: "Handbrake", key: "space", x: 0.14, y: 0.24, w: 0.22, h: 0.30, color: 3),
            ControlButton(label: "Brake", key: "s", x: 0.14, y: 0.70, w: 0.22, h: 0.50, color: 1),
            ControlButton(label: "Nitro", key: "shift", x: 0.86, y: 0.24, w: 0.22, h: 0.30, color: 2),
            ControlButton(label: "Gas", key: "w", x: 0.86, y: 0.70, w: 0.22, h: 0.50, color: 0),
            ControlButton(label: "Camera", key: "c", x: 0.39, y: 0.86, w: 0.10, h: 0.18, color: 6),
            ControlButton(label: "Reset", key: "r", x: 0.50, y: 0.86, w: 0.10, h: 0.18, color: 6),
            ControlButton(label: "Pause", key: "escape", x: 0.61, y: 0.86, w: 0.10, h: 0.18, color: 6),
        ])
    }
}

enum Palette {
    static let colors: [Color] = [
        Color(red: 0.20, green: 0.83, blue: 0.60),  // green
        Color(red: 0.97, green: 0.44, blue: 0.44),  // red
        Color(red: 0.22, green: 0.74, blue: 0.97),  // blue
        Color(red: 0.98, green: 0.75, blue: 0.14),  // amber
        Color(red: 0.66, green: 0.55, blue: 0.98),  // purple
        Color(red: 0.96, green: 0.45, blue: 0.71),  // pink
        Color(red: 0.62, green: 0.66, blue: 0.72),  // gray
        Color(red: 0.95, green: 0.95, blue: 0.97),  // white
    ]
    static func color(_ i: Int) -> Color { colors[((i % colors.count) + colors.count) % colors.count] }
    static let background = Color(red: 0.043, green: 0.051, blue: 0.063)
}

/// Which Mac to talk to: one found automatically on the network, or a typed address.
enum MacTarget: Codable, Equatable {
    case service(String)
    case host(String)

    var title: String {
        switch self {
        case .service(let name): return name
        case .host(let host): return host
        }
    }
}

// MARK: - Saved settings

@Observable
final class Store {
    var layout: Layout { didSet { save("layout", layout) } }
    var target: MacTarget? { didSet { save("target", target) } }
    var code: String { didSet { UserDefaults.standard.set(code, forKey: "code") } }
    var haptics: Bool { didSet { UserDefaults.standard.set(haptics, forKey: "haptics") } }
    var skippedSetup = false

    init() {
        layout = Store.load("layout") ?? .racing
        target = Store.load("target")
        code = UserDefaults.standard.string(forKey: "code") ?? ""
        haptics = UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true
    }

    var showsController: Bool { target != nil || skippedSetup }

    func index(of id: UUID) -> Int? { layout.buttons.firstIndex { $0.id == id } }

    private func save<T: Encodable>(_ key: String, _ value: T) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static func load<T: Decodable>(_ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
