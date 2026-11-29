import SwiftUI

@main
struct DOYOURWORKApp: App {
    @StateObject private var store: AppStore
    @StateObject private var feedback: Feedback
    /// Admin's lock, for the whole app (`AdminGate`). Up here, so redrawing for a new theme keeps it.
    @StateObject private var gate: AdminGate
    @ObservedObject private var themes = ThemeStore.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AppFont.register()
        let store = AppStore(), feedback = Feedback()
        _store = StateObject(wrappedValue: store)
        _feedback = StateObject(wrappedValue: feedback)
        _gate = StateObject(wrappedValue: AdminGate(store: store, feedback: feedback))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                // A new theme redraws everything: colours are read from it as each screen draws.
                .id("\(themes.current.id)-\(themes.appearance.rawValue)")
                // Admin's PIN, over whatever asked for it.
                .overlay { if gate.askingForPin { AdminPinDialog() } }
                // Erased: there's no admin left to be unlocked as.
                .onChange(of: store.isSetUp) { _, now in if !now { gate.lock() } }
                .foregroundStyle(Color.appText)
                .background(AppBackdrop())
                .alert("DOYOURWORK", isPresented: Binding(get: { store.notice != nil }, set: { if !$0 { store.notice = nil } })) {
                    Button("OK", role: .cancel) { store.notice = nil }
                } message: { Text(store.notice ?? "") }
                .environmentObject(store)
                .environmentObject(feedback)
                .environmentObject(gate)
                .font(.app(.body))
                .tint(Theme.accent)
                // Dark, unless this phone chose the light appearance.
                .preferredColorScheme(themes.isLight ? .light : .dark)
                // The picker sits above the redraw, so it stays open while you try themes.
                .sheet(isPresented: $themes.picking) { ThemePicker().font(.app(.body)) }
                // The home and lock screen widgets read what the app last wrote (WidgetBridge).
                .task { WidgetBridge.shared.start(store) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .inactive { WidgetBridge.shared.write(store) }
            // Put away, admin locks: whoever picks the phone up next has to unlock it again.
            if phase == .background { gate.lock() }
        }
    }
}

/// The one place the app points outside itself: the privacy policy on the website, opened in the
/// browser. The app itself never goes online.
enum Links {
    static let privacy = URL(string: "https://doyourwork.today/app-privacy.html")!
}

/// Colours for text and small marks on black, taken from the palette (see Palette.swift).
enum Theme {
    /// Links and highlights: the heat map's orange-red, bright enough to read on black.
    static var accent: Color { ThemeStore.shared.current.isClear ? .hex(0xE8572A) : ThemeStore.shared.current.main }
    static let warn = Color.hex(0xEDB82A)
    static let bad = Color.hex(0xFF4D3D)
    static let good = Color.hex(0x6BC276)
    /// The puzzle's two colours of block: Clear red and Clear blue, both bright on black.
    static var blockA: Color { ThemeStore.shared.current.isClear ? .hex(0xD90015) : ThemeStore.shared.current.main }
    static var blockB: Color { ThemeStore.shared.current.isClear ? .hex(0x45AAC0) : .mix(ThemeStore.shared.current.sub, ThemeStore.shared.current.text, 0.35) }
}
