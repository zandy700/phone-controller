import SwiftUI

enum Editor {
    static let gridStep = 0.025
    static let minW = 0.06, maxW = 0.9
    static let minH = 0.08, maxH = 0.95

    static func snapped(_ v: Double, _ on: Bool) -> Double {
        on ? (v / gridStep).rounded() * gridStep : v
    }
}

// MARK: - A button you can drag and resize

struct EditableButton: View {
    @Environment(Store.self) private var store
    let button: ControlButton
    let canvas: CGSize
    let selected: Bool
    let snap: Bool
    let onSelect: () -> Void

    @State private var moveStart: CGPoint?
    @State private var sizeStart: (x: Double, y: Double, w: Double, h: Double)?

    var body: some View {
        let w = button.w * canvas.width, h = button.h * canvas.height
        let side = min(w, h)
        let fw = button.shape == .circle ? side : w
        let fh = button.shape == .circle ? side : h

        ButtonFace(button: button, pressed: false, canvas: canvas)
            .overlay {
                RoundedRectangle(cornerRadius: min(22, side * 0.22) + 4, style: .continuous)
                    .stroke(selected ? Color.white : Color.white.opacity(0.25),
                            style: StrokeStyle(lineWidth: selected ? 2 : 1, dash: [6, 4]))
                    .padding(-4)
            }
            .overlay(alignment: .bottomTrailing) {
                if selected {
                    Circle()
                        .fill(.white)
                        .frame(width: 26, height: 26)
                        .overlay(Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 12, weight: .bold)).foregroundStyle(.black))
                        .offset(x: 13, y: 13)
                        .gesture(resizeGesture)
                }
            }
            .frame(width: fw, height: fh)
            .contentShape(Rectangle())
            .position(x: button.x * canvas.width, y: button.y * canvas.height)
            .gesture(moveGesture)
            .onTapGesture(perform: onSelect)
    }

    private func update(_ change: (inout ControlButton) -> Void) {
        guard let i = store.index(of: button.id) else { return }
        change(&store.layout.buttons[i])
    }

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { v in
                if moveStart == nil {
                    moveStart = CGPoint(x: button.x, y: button.y)
                    onSelect()
                }
                guard let s = moveStart else { return }
                let hw = (button.shape == .circle ? min(button.w * canvas.width, button.h * canvas.height) / canvas.width : button.w) / 2
                let hh = (button.shape == .circle ? min(button.w * canvas.width, button.h * canvas.height) / canvas.height : button.h) / 2
                var nx = Editor.snapped(s.x + v.translation.width / canvas.width, snap)
                var ny = Editor.snapped(s.y + v.translation.height / canvas.height, snap)
                nx = min(max(nx, hw), 1 - hw)
                ny = min(max(ny, hh), 1 - hh)
                update { $0.x = nx; $0.y = ny }
            }
            .onEnded { _ in moveStart = nil }
    }

    private var resizeGesture: some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { v in
                if sizeStart == nil { sizeStart = (button.x, button.y, button.w, button.h) }
                guard let s = sizeStart else { return }
                // Grow from the top-left corner: keep that corner where it is.
                let left = s.x - s.w / 2, top = s.y - s.h / 2
                var nw = Editor.snapped(s.w + v.translation.width / canvas.width, snap)
                var nh = Editor.snapped(s.h + v.translation.height / canvas.height, snap)
                nw = min(max(nw, Editor.minW), min(Editor.maxW, 1 - left))
                nh = min(max(nh, Editor.minH), min(Editor.maxH, 1 - top))
                update { $0.w = nw; $0.h = nh; $0.x = left + nw / 2; $0.y = top + nh / 2 }
            }
            .onEnded { _ in sizeStart = nil }
    }
}

// MARK: - Grid

struct GridBackground: View {
    let step: Double
    let visible: Bool

    var body: some View {
        Canvas { ctx, size in
            guard visible else { return }
            var path = Path()
            var x = 0.0
            while x <= 1.0001 {
                path.move(to: CGPoint(x: x * size.width, y: 0))
                path.addLine(to: CGPoint(x: x * size.width, y: size.height))
                x += step * 2
            }
            var y = 0.0
            while y <= 1.0001 {
                path.move(to: CGPoint(x: 0, y: y * size.height))
                path.addLine(to: CGPoint(x: size.width, y: y * size.height))
                y += step * 2
            }
            ctx.stroke(path, with: .color(.white.opacity(0.05)), lineWidth: 1)
            var center = Path()
            center.move(to: CGPoint(x: size.width / 2, y: 0))
            center.addLine(to: CGPoint(x: size.width / 2, y: size.height))
            center.move(to: CGPoint(x: 0, y: size.height / 2))
            center.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            ctx.stroke(center, with: .color(.white.opacity(0.12)), lineWidth: 1)
        }
    }
}

// MARK: - Toolbar shown while editing

struct EditToolbar: View {
    @Environment(Store.self) private var store
    @Environment(Engine.self) private var engine
    @Binding var selected: UUID?
    @Binding var snap: Bool
    @Binding var showSettings: Bool
    @State private var confirmReset = false

    var body: some View {
        HStack(spacing: 8) {
            toolButton("Add", "plus") { addButton() }
            toolButton(snap ? "Snap on" : "Snap off", snap ? "square.grid.3x3.fill" : "square.grid.3x3") { snap.toggle() }
            toolButton("Steering", "steeringwheel") { showSettings = true }
            toolButton("Reset", "arrow.counterclockwise") { confirmReset = true }
            Button {
                selected = nil
                engine.editing = false
            } label: {
                Text("Done").font(.system(size: 14, weight: .bold))
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(Capsule().fill(Palette.color(0)))
                    .foregroundStyle(.black)
            }
        }
        .padding(6)
        .background(Capsule().fill(.black.opacity(0.7)).overlay(Capsule().stroke(.white.opacity(0.1))))
        .confirmationDialog("Start over?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Racing layout", role: .destructive) { selected = nil; store.layout.buttons = Layout.racing.buttons }
            Button("Empty screen", role: .destructive) { selected = nil; store.layout.buttons = [] }
        } message: {
            Text("This replaces all your buttons.")
        }
    }

    private func toolButton(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 36, height: 34)
                .background(Capsule().fill(.white.opacity(0.08)))
        }
        .foregroundStyle(.white)
        .accessibilityLabel(title)
    }

    private func addButton() {
        let n = store.layout.buttons.count
        let b = ControlButton(label: "Button", key: "e",
                              x: 0.5 + Double(n % 3) * 0.04, y: 0.45 + Double(n % 3) * 0.04,
                              w: 0.14, h: 0.24, color: n % Palette.colors.count)
        store.layout.buttons.append(b)
        selected = b.id
    }
}

// MARK: - Panel for changing one button

struct ButtonInspector: View {
    @Environment(Store.self) private var store
    let id: UUID
    @Binding var selected: UUID?
    @State private var pickingKey = false

    var body: some View {
        if let i = store.index(of: id) {
            @Bindable var store = store
            let b = store.layout.buttons[i]
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Edit button").font(.headline)
                        Spacer()
                        Button { selected = nil } label: {
                            Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary)
                        }
                    }

                    row("Name") {
                        TextField("Label", text: $store.layout.buttons[i].label)
                            .textFieldStyle(.roundedBorder)
                    }

                    row("Key to press") {
                        Button { pickingKey = true } label: {
                            HStack {
                                Text(Keys.display(b.key))
                                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                                Spacer()
                                Text("Change").font(.callout)
                                Image(systemName: "chevron.right").font(.caption)
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.08)))
                        }
                        .foregroundStyle(.white)
                    }

                    row("Color") {
                        HStack(spacing: 8) {
                            ForEach(Palette.colors.indices, id: \.self) { c in
                                Circle().fill(Palette.colors[c])
                                    .frame(width: 24, height: 24)
                                    .overlay(Circle().stroke(.white, lineWidth: b.color == c ? 2.5 : 0).padding(-3))
                                    .onTapGesture { store.layout.buttons[i].color = c }
                            }
                        }
                    }

                    row("Shape") {
                        Picker("Shape", selection: $store.layout.buttons[i].shape) {
                            ForEach(ButtonShape.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }

                    row("Width  \(Int(b.w * 100))%") {
                        Slider(value: sizeBinding(i, \.w, \.x), in: Editor.minW...Editor.maxW)
                    }
                    row("Height  \(Int(b.h * 100))%") {
                        Slider(value: sizeBinding(i, \.h, \.y), in: Editor.minH...Editor.maxH)
                    }

                    HStack {
                        Button {
                            var copy = b
                            copy.id = UUID()
                            copy.x = min(1 - copy.w / 2, copy.x + 0.05)
                            copy.y = min(1 - copy.h / 2, copy.y + 0.05)
                            store.layout.buttons.append(copy)
                            selected = copy.id
                        } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                        Spacer()
                        Button(role: .destructive) {
                            selected = nil
                            store.layout.buttons.remove(at: i)
                        } label: { Label("Delete", systemImage: "trash") }
                    }
                    .font(.callout.weight(.semibold))
                }
                .padding(16)
            }
            .background(RoundedRectangle(cornerRadius: 18).fill(Color(white: 0.11)).shadow(radius: 20))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.08)))
            .sheet(isPresented: $pickingKey) {
                KeyPicker(current: b.key) { store.layout.buttons[i].key = $0 }
            }
        }
    }

    /// Size slider that keeps the button on screen.
    private func sizeBinding(_ i: Int, _ size: WritableKeyPath<ControlButton, Double>,
                             _ center: WritableKeyPath<ControlButton, Double>) -> Binding<Double> {
        Binding(
            get: { store.layout.buttons[i][keyPath: size] },
            set: { v in
                var b = store.layout.buttons[i]
                b[keyPath: size] = v
                b[keyPath: center] = min(max(b[keyPath: center], v / 2), 1 - v / 2)
                store.layout.buttons[i] = b
            })
    }

    private func row<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            content()
        }
    }
}

// MARK: - Choosing a keyboard key

struct KeyPicker: View {
    let current: String
    let onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var combo: Bool
    @State private var chosen: [String]

    init(current: String, onPick: @escaping (String) -> Void) {
        self.current = current
        self.onPick = onPick
        let parts = Keys.parts(current)
        _combo = State(initialValue: parts.count > 1)
        _chosen = State(initialValue: parts.count > 1 ? parts : [])
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("Mode", selection: $combo) {
                        Text("One key").tag(false)
                        Text("Combo (keys held together)").tag(true)
                    }
                    .pickerStyle(.segmented)

                    if combo {
                        HStack {
                            Text(chosen.isEmpty ? "Tap the keys to hold together, e.g. Ctrl and Shift"
                                                : Keys.display(Keys.combo(chosen)))
                                .font(chosen.isEmpty ? .callout : .system(size: 20, weight: .bold, design: .monospaced))
                                .foregroundStyle(chosen.isEmpty ? .secondary : Palette.color(0))
                            Spacer()
                            if !chosen.isEmpty {
                                Button("Clear") { chosen = [] }.font(.callout)
                            }
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.06)))
                    }

                    ForEach(Keys.groups, id: \.title) { group in
                        Text(group.title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: group.title == "Special" ? 84 : 52), spacing: 8)], spacing: 8) {
                            ForEach(group.keys) { k in
                                let on = combo ? chosen.contains(k.id) : k.id == current
                                Button { tap(k.id) } label: {
                                    Text(k.display)
                                        .font(.system(size: 17, weight: .semibold, design: .monospaced))
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(RoundedRectangle(cornerRadius: 8)
                                            .fill(on ? Palette.color(0).opacity(0.35) : .white.opacity(0.08)))
                                        .overlay(RoundedRectangle(cornerRadius: 8)
                                            .stroke(on ? Palette.color(0) : .clear, lineWidth: 2))
                                }
                                .foregroundStyle(.white)
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle(!combo ? "Pick a key" : chosen.isEmpty ? "Pick keys" : Keys.display(Keys.combo(chosen)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if combo {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            onPick(Keys.combo(chosen))
                            dismiss()
                        }
                        .disabled(chosen.isEmpty)
                    }
                }
            }
        }
    }

    private func tap(_ id: String) {
        if !combo {
            onPick(id)
            dismiss()
        } else if let i = chosen.firstIndex(of: id) {
            chosen.remove(at: i)
        } else if chosen.count < 4 {
            chosen.append(id)
        }
    }
}
