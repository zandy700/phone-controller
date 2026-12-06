import SwiftUI

/// First screen: pick the Mac and enter the pairing code it shows.
struct ConnectView: View {
    @Environment(Store.self) private var store
    @Environment(Link.self) private var link

    @State private var choice: MacTarget?
    @State private var typedHost = ""
    @State private var code = ""
    @State private var waiting = false
    @FocusState private var focus: Field?
    private enum Field { case host, code }

    var body: some View {
        ScrollView {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Connect to your computer")
                    .font(.system(size: 26, weight: .bold))
                Text("On your Mac or Windows PC, start the helper (**python3 server.py**, or **start-windows.bat** on Windows). Keep both on the same Wi-Fi.")
                    .foregroundStyle(.secondary)

                if link.status == .blocked {
                    Label("Turn on Local Network for Controller in Settings → Privacy & Security → Local Network.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Palette.color(3))
                        .font(.callout)
                }

                if link.macs.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Looking for computers running the helper…").foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                } else {
                    ForEach(link.macs, id: \.self) { name in
                        let selected = choice == .service(name)
                        Button {
                            choice = .service(name)
                            focus = .code
                        } label: {
                            HStack {
                                Image(systemName: "laptopcomputer")
                                Text(name).fontWeight(.semibold)
                                Spacer()
                                if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.color(0)) }
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(selected ? 0.12 : 0.06)))
                            .contentShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack {
                    Text("Or type its address")
                        .foregroundStyle(.secondary)
                    TextField("192.168.1.20", text: $typedHost)
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .host)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.06)))
                        .onChange(of: typedHost) { _, v in
                            if !v.isEmpty { choice = .host(v) }
                        }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 14) {
                Text("Pairing code").font(.headline)
                Text("Shown in the helper window on your computer.")
                    .font(.callout).foregroundStyle(.secondary)
                TextField("e.g. a1b2c3", text: $code)
                    .font(.system(size: 24, weight: .semibold, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .code)
                    .submitLabel(.go)
                    .onSubmit { if choice != nil && code.count >= 4 { connect() } }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.06)))

                if link.status == .wrongCode && waiting {
                    Text("That code didn’t match. Check the helper window on your computer.")
                        .foregroundStyle(Palette.color(1)).font(.callout)
                }

                Button {
                    connect()
                } label: {
                    HStack {
                        if waiting && link.status != .wrongCode { ProgressView().tint(.black) }
                        Text(waiting && link.status != .wrongCode ? "Connecting…" : "Connect")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Palette.color(0)))
                    .foregroundStyle(.black)
                }
                .disabled(choice == nil || code.trimmingCharacters(in: .whitespaces).count < 4)
                .opacity(choice == nil || code.count < 4 ? 0.4 : 1)

                Button("Set up my buttons first") { store.skippedSetup = true }
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 300)
        }
        .padding(.horizontal, 40)
        .padding(.vertical, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            code = store.code
            if link.macs.count == 1 { choice = .service(link.macs[0]) }
        }
        .onChange(of: link.macs) { _, macs in
            if choice == nil, macs.count == 1 { choice = .service(macs[0]) }
        }
        .onChange(of: link.status) { _, status in
            // Only remember the Mac once it has actually answered.
            if waiting, status == .connected, let choice {
                store.code = link.code
                store.target = choice
                waiting = false
            }
        }
    }

    private func connect() {
        guard let choice else { return }
        focus = nil
        link.code = code.trimmingCharacters(in: .whitespaces).lowercased()
        waiting = true
        link.connect(to: choice)
    }
}
