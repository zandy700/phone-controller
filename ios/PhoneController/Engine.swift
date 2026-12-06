import CoreMotion
import Observation
import QuartzCore
import UIKit

/// Reads tilt from the phone's motion sensors and turns it into a steering amount.
final class Tilt {
    private let motion = CMMotionManager()
    private(set) var rawAngle: Double?
    private var center: Double?
    private var smooth = 0.0
    private(set) var tooFlat = false

    var available: Bool { motion.isDeviceMotionAvailable }

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 60
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let g = data?.gravity else { return }
            // Phone lying flat: there's no "wheel angle" to read.
            if hypot(g.x, g.y) < 0.3 { self.tooFlat = true; return }
            self.tooFlat = false
            // Angle of gravity across the screen. Turning the phone like a wheel
            // changes it the same way whichever way round the phone is held.
            let angle = atan2(g.y, g.x) * 180 / .pi
            self.rawAngle = angle
            if self.center == nil { self.center = angle }
        }
    }

    func recenter() {
        center = rawAngle
        smooth = 0
    }

    /// Returns steering from -1 (full left) to 1 (full right), plus the wheel angle in degrees.
    func value(_ s: Steering) -> (steer: Double, angle: Double) {
        guard let raw = rawAngle, let center else { return (0, 0) }
        var rel = (raw - center + 540).truncatingRemainder(dividingBy: 360) - 180
        if s.invert { rel = -rel }
        let a = abs(rel), dz = s.deadzone, maxA = max(s.fullLock, dz + 1)
        let amount = a <= dz ? 0 : min(1, (a - dz) / (maxA - dz))
        let target = (rel < 0 ? -1 : 1) * pow(amount, s.curve > 0 ? s.curve : 1)
        smooth += (target - smooth) * (1 - s.smoothing)
        if abs(smooth) < 0.01 { smooth = 0 }
        return (smooth, rel)
    }
}

/// Runs 60 times a second: collects held buttons and tilt, and sends them to the Mac.
@Observable
final class Engine {
    let store: Store
    let link: Link
    @ObservationIgnored let tilt = Tilt()

    var pressed: Set<UUID> = []
    var steer = 0.0
    var wheelAngle = 0.0
    var editing = false { didSet { if editing { pressed = [] } } }
    var active = true
    /// True while the Steering screen is open: tilt is previewed but nothing reaches the game.
    var tuning = false

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var seq = 0
    @ObservationIgnored private var lastSignature = ""
    @ObservationIgnored private var lastSent: CFTimeInterval = 0
    @ObservationIgnored private let clientID = String(UUID().uuidString.prefix(8))
    @ObservationIgnored private let haptic = UIImpactFeedbackGenerator(style: .medium)

    init(store: Store, link: Link) {
        self.store = store
        self.link = link
    }

    func start() {
        guard timer == nil else { return }
        tilt.start()
        haptic.prepare()
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func setPressed(_ ids: Set<UUID>) {
        guard ids != pressed else { return }
        if store.haptics && !ids.subtracting(pressed).isEmpty { haptic.impactOccurred(intensity: 0.7) }
        pressed = ids
        tick()
    }

    func recenter() { tilt.recenter() }

    private func tick() {
        let layout = store.layout
        let steering = layout.steering
        if steering.enabled {
            let (v, angle) = tilt.value(steering)
            if abs(v - steer) > 0.004 { steer = v }
            if abs(angle - wheelAngle) > 0.5 { wheelAngle = angle }
        } else if steer != 0 {
            steer = 0
        }

        let live = active && !editing && !tuning
        var keys: [String] = []
        if live {
            for b in layout.buttons where pressed.contains(b.id) { keys += Keys.parts(b.key) }
        }
        let v = live && steering.enabled ? (steer * 1000).rounded() / 1000 : 0
        keys = Array(Set(keys)).sorted()

        let signature = "\(keys)|\(v)|\(steering.left)|\(steering.right)|\(steering.mode.rawValue)"
        let now = CACurrentMediaTime()
        if signature != lastSignature || now - lastSent > 0.1 {   // changes right away, plus a heartbeat
            lastSignature = signature
            lastSent = now
            seq += 1
            link.send([
                "t": "st", "c": clientID, "n": seq, "v": v,
                "L": steering.left, "R": steering.right, "m": steering.mode.rawValue, "k": keys,
            ])
        }
        link.heartbeat()
    }
}
