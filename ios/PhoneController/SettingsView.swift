import SwiftUI

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(Link.self) private var link
    @Environment(Engine.self) private var engine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section {
                    Toggle("Tilt to steer", isOn: $store.layout.steering.enabled)
                    if store.layout.steering.enabled {
                        WheelPreview()
                        HStack(spacing: 8) {
                            ForEach(Steering.presets) { p in
                                let on = store.layout.steering.matches(p)
                                Button { store.layout.steering.apply(p) } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(p.name).font(.subheadline.weight(.semibold))
                                        Text(p.note).font(.caption2).foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 8).padding(.horizontal, 10)
                                    .background(on ? Color.orange.opacity(0.18) : Color.secondary.opacity(0.12), in: .rect(cornerRadius: 10))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? Color.orange : .clear, lineWidth: 1.5))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        VStack(alignment: .leading) {
                            HStack {
                                Text("Sensitivity")
                                Spacer()
                                Text("Full turn at \(Int(store.layout.steering.fullLock))° tilt").foregroundStyle(.orange).monospacedDigit()
                            }
                            Slider(value: $store.layout.steering.level, in: 1...10) {
                                Text("Sensitivity")
                            } minimumValueLabel: { Text("Calm").font(.caption) } maximumValueLabel: { Text("Twitchy").font(.caption) }
                        }
                        VStack(alignment: .leading) {
                            Text("Response near center")
                            Picker("Response near center", selection: curveBinding) {
                                Text("Gentle").tag(1.8)
                                Text("Even").tag(1.0)
                                Text("Quick").tag(0.6)
                            }
                            .pickerStyle(.segmented)
                            Text(curveNote).font(.caption).foregroundStyle(.secondary)
                        }
                        slider("Ignore small wobbles", $store.layout.steering.deadzone, 0...12, String(format: "%.1f°", store.layout.steering.deadzone))
                        slider("Smoothing", $store.layout.steering.smoothing, 0...0.9, "\(Int(store.layout.steering.smoothing * 100))%")
                        Button("Set current angle as straight ahead") { engine.recenter() }
                    }
                } header: {
                    Text("Steering")
                } footer: {
                    Text("Hold the phone like a steering wheel and tilt it to try your settings. The game ignores tilting while this screen is open.")
                }

                if store.layout.steering.enabled {
                    Section {
                        keyPicker("Steer left key", $store.layout.steering.left)
                        keyPicker("Steer right key", $store.layout.steering.right)
                        Picker("Key presses", selection: $store.layout.steering.mode) {
                            ForEach(SteerMode.allCases) { Text($0.title).tag($0) }
                        }
                        Toggle("Reverse direction", isOn: $store.layout.steering.invert)
                    } header: {
                        Text("Steering keys")
                    } footer: {
                        Text("Games only see a steer key as on or off. Smooth taps it faster the further you tilt; choose Simple if the car wobbles.")
                    }
                }

                Section("Computer") {
                    LabeledContent("Status", value: statusText)
                    if let name = link.connectedName { LabeledContent("Connected to", value: name) }
                    Button("Connect to a different computer or code") {
                        link.disconnect()
                        store.target = nil
                        store.skippedSetup = false
                        dismiss()
                    }
                }

                Section("Feel") {
                    Toggle("Vibrate on press", isOn: $store.haptics)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .onAppear { engine.tuning = true }
        .onDisappear { engine.tuning = false }
    }

    /// Snaps the stored curve to the nearest of the three choices so the picker always shows one.
    private var curveBinding: Binding<Double> {
        Binding(
            get: { [1.8, 1.0, 0.6].min { abs($0 - store.layout.steering.curve) < abs($1 - store.layout.steering.curve) } ?? 1 },
            set: { store.layout.steering.curve = $0 }
        )
    }

    private var curveNote: String {
        switch curveBinding.wrappedValue {
        case 1.8: return "Small tilts barely steer, so it's easy to hold a straight line."
        case 0.6: return "Even a small tilt turns hard. Good for tight corners."
        default: return "Steering grows evenly as you tilt."
        }
    }

    private var statusText: String {
        switch link.status {
        case .connected: return link.latencyMs.map { "Connected · \(Int($0.rounded())) ms" } ?? "Connected"
        case .connecting: return "Connecting…"
        case .searching: return "Looking for the computer…"
        case .wrongCode: return "Wrong pairing code"
        case .blocked: return "Local Network access is off"
        case .idle: return "Not connected"
        }
    }

    private func keyPicker(_ title: String, _ selection: Binding<String>) -> some View {
        Picker(title, selection: selection) {
            ForEach(Keys.groups, id: \.title) { group in
                Section(group.title) {
                    ForEach(group.keys) { Text($0.display).tag($0.id) }
                }
            }
        }
        .pickerStyle(.navigationLink)
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ shown: String) -> some View {
        VStack(alignment: .leading) {
            HStack { Text(title); Spacer(); Text(shown).foregroundStyle(.secondary).monospacedDigit() }
            Slider(value: value, in: range)
        }
    }
}

/// Live steering wheel that turns with the phone, plus how hard the game would steer.
private struct WheelPreview: View {
    @Environment(Engine.self) private var engine

    var body: some View {
        let v = engine.steer
        HStack(spacing: 16) {
            Image(systemName: "steeringwheel")
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(abs(v) >= 0.95 ? Color.orange : Color.primary)
                .rotationEffect(.degrees(max(-160, min(160, engine.wheelAngle))))
                .animation(.linear(duration: 0.05), value: engine.wheelAngle)
                .frame(width: 70, height: 70)
            VStack(alignment: .leading, spacing: 8) {
                Text(readout(v)).font(.title3.weight(.semibold)).monospacedDigit()
                GeometryReader { g in
                    let half = g.size.width / 2
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.secondary.opacity(0.2))
                        Rectangle().fill(Color.orange)
                            .frame(width: half * abs(v))
                            .offset(x: v < 0 ? half * (1 + v) : half)
                        Rectangle().fill(Color.secondary).frame(width: 1).offset(x: half)
                    }
                    .clipShape(Capsule())
                }
                .frame(height: 6)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func readout(_ v: Double) -> String {
        let pct = Int((abs(v) * 100).rounded())
        if pct == 0 { return "Straight" }
        return v < 0 ? "Left \(pct)%" : "Right \(pct)%"
    }
}
