import SwiftUI
import UIKit

/// The main screen. In play mode your fingers press buttons; in edit mode you
/// drag, resize, add and change them.
struct ControllerView: View {
    @Environment(Store.self) private var store
    @Environment(Engine.self) private var engine

    @State private var selected: UUID?
    @State private var showSettings = false
    @State private var snap = true

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .top) {
                if engine.editing {
                    GridBackground(step: Editor.gridStep, visible: snap).allowsHitTesting(false)
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture { selected = nil }
                    ForEach(store.layout.buttons) { b in
                        EditableButton(button: b, canvas: size, selected: selected == b.id, snap: snap) {
                            selected = b.id
                        }
                    }
                } else {
                    ForEach(store.layout.buttons) { b in
                        ButtonFace(button: b, pressed: engine.pressed.contains(b.id), canvas: size)
                            .position(x: b.x * size.width, y: b.y * size.height)
                    }
                    .allowsHitTesting(false)
                    TouchSurface(
                        hit: { point in Self.hit(point, buttons: store.layout.buttons, canvas: size) },
                        onChange: { engine.setPressed($0) }
                    )
                }
            }
        }
        .ignoresSafeArea()   // buttons may go anywhere on the glass…
        .overlay(alignment: .top) { controls }   // …but panels stay clear of the Dynamic Island
        .sheet(isPresented: $showSettings) { SettingsView() }
    }

    private var controls: some View {
        GeometryReader { g in
            ZStack(alignment: .top) {
                if engine.editing {
                    EditToolbar(selected: $selected, snap: $snap, showSettings: $showSettings)
                        .padding(.top, 8)
                    if let id = selected, let b = store.layout.buttons.first(where: { $0.id == id }) {
                        HStack {
                            if b.x < 0.5 { Spacer() }
                            ButtonInspector(id: id, selected: $selected)
                                .frame(width: 300)
                                .frame(maxHeight: g.size.height - 60)
                            if b.x >= 0.5 { Spacer() }
                        }
                        .padding(.top, 56)
                    }
                } else {
                    PlayBar(showSettings: $showSettings, editAction: { engine.editing = true })
                        .padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    static func hit(_ p: CGPoint, buttons: [ControlButton], canvas: CGSize) -> UUID? {
        for b in buttons.reversed() {   // top-most first
            let cx = b.x * canvas.width, cy = b.y * canvas.height
            let w = b.w * canvas.width, h = b.h * canvas.height
            if b.shape == .circle {
                if hypot(p.x - cx, p.y - cy) <= min(w, h) / 2 + 6 { return b.id }
            } else if CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h).insetBy(dx: -4, dy: -4).contains(p) {
                return b.id
            }
        }
        return nil
    }
}

// MARK: - How a button looks

struct ButtonFace: View {
    let button: ControlButton
    let pressed: Bool
    let canvas: CGSize

    var body: some View {
        let w = button.w * canvas.width, h = button.h * canvas.height
        let side = min(w, h)
        let fw = button.shape == .circle ? side : w
        let fh = button.shape == .circle ? side : h
        let c = Palette.color(button.color)
        let shape: AnyShape = button.shape == .circle
            ? AnyShape(Circle())
            : AnyShape(RoundedRectangle(cornerRadius: min(22, side * 0.22), style: .continuous))
        let font = min(30, max(11, side * 0.2))

        ZStack {
            shape.fill(c.opacity(pressed ? 0.55 : 0.15))
            shape.stroke(c.opacity(pressed ? 1 : 0.55), lineWidth: pressed ? 3 : 1.5)
            VStack(spacing: 5) {
                if !button.label.isEmpty {
                    Text(button.label)
                        .font(.system(size: font, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                }
                Text(Keys.display(button.key))
                    .font(.system(size: max(10, font * 0.5), weight: .semibold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(.white.opacity(0.08)))
            }
            .foregroundStyle(pressed ? .white : c)
            .padding(6)
        }
        .frame(width: fw, height: fh)
        .scaleEffect(pressed ? 0.96 : 1)
        .shadow(color: pressed ? c.opacity(0.6) : .clear, radius: 14)
        .animation(.easeOut(duration: 0.06), value: pressed)
    }
}

// MARK: - Play mode top bar

struct PlayBar: View {
    @Environment(Store.self) private var store
    @Environment(Link.self) private var link
    @Environment(Engine.self) private var engine
    @Binding var showSettings: Bool
    let editAction: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Circle().fill(statusColor).frame(width: 8, height: 8)
                Text(statusText).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
            }
            if store.layout.steering.enabled {
                SteerMeter(value: engine.steer).frame(width: 90, height: 6)
                Button { engine.recenter() } label: { Image(systemName: "scope") }
            }
            Button(action: editAction) { Image(systemName: "pencil") }
            Button { showSettings = true } label: { Image(systemName: "gearshape") }
        }
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(.white.opacity(0.85))
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Capsule().fill(.black.opacity(0.55)).overlay(Capsule().stroke(.white.opacity(0.08))))
    }

    private var statusColor: Color {
        switch link.status {
        case .connected: return Palette.color(0)
        case .wrongCode, .blocked: return Palette.color(1)
        default: return Palette.color(3)
        }
    }

    private var statusText: String {
        switch link.status {
        case .connected: return link.latencyMs.map { "\(Int($0.rounded())) ms" } ?? "Connected"
        case .wrongCode: return "Wrong code"
        case .blocked: return "Local Network off"
        case .idle: return store.target == nil ? "Not paired" : "Offline"
        case .searching: return "Looking for computer"
        case .connecting: return "Connecting"
        }
    }
}

struct SteerMeter: View {
    let value: Double
    var body: some View {
        GeometryReader { g in
            let half = g.size.width / 2
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12))
                Capsule()
                    .fill(abs(value) >= 0.95 ? Palette.color(3) : .white)
                    .frame(width: max(2, abs(value) * half))
                    .offset(x: value >= 0 ? half : half - abs(value) * half)
                Rectangle().fill(.white.opacity(0.5)).frame(width: 1).offset(x: half)
            }
        }
    }
}

// MARK: - Multi-touch

/// A plain UIKit view, because it reliably tracks several fingers at once.
/// Sliding a finger from one button onto another moves the press with it.
struct TouchSurface: UIViewRepresentable {
    var hit: (CGPoint) -> UUID?
    var onChange: (Set<UUID>) -> Void

    func makeUIView(context: Context) -> TouchView {
        let v = TouchView()
        v.isMultipleTouchEnabled = true
        v.backgroundColor = .clear
        return v
    }

    func updateUIView(_ v: TouchView, context: Context) {
        v.hit = hit
        v.onChange = onChange
    }

    final class TouchView: UIView {
        var hit: ((CGPoint) -> UUID?)?
        var onChange: ((Set<UUID>) -> Void)?
        private var fingers: [UITouch: UUID] = [:]
        private var last: Set<UUID> = []

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { fingers[t] = hit?(t.location(in: self)) }
            emit()
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { fingers[t] = hit?(t.location(in: self)) }
            emit()
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { fingers.removeValue(forKey: t) }
            emit()
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { fingers.removeValue(forKey: t) }
            emit()
        }

        override func willMove(toWindow newWindow: UIWindow?) {
            if newWindow == nil { fingers = [:]; emit() }
        }

        private func emit() {
            let now = Set(fingers.values.compactMap { $0 })
            if now != last {
                last = now
                onChange?(now)
            }
        }
    }
}
