import SwiftUI

@main
struct PhoneControllerApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

struct RootView: View {
    @State private var store: Store
    @State private var link: Link
    @State private var engine: Engine
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let store = Store()
        let link = Link()
        _store = State(initialValue: store)
        _link = State(initialValue: link)
        _engine = State(initialValue: Engine(store: store, link: link))
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            if store.showsController {
                ControllerView()
            } else {
                ConnectView()
            }
        }
        .environment(store)
        .environment(link)
        .environment(engine)
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true   // don't let the screen sleep mid-race
            link.code = store.code
            link.startBrowsing()
            if let target = store.target { link.connect(to: target) }
            engine.start()
        }
        .onChange(of: scenePhase) { _, phase in
            engine.active = phase == .active
            if phase == .active { engine.recenter() }
        }
    }
}
