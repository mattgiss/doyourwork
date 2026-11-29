import SwiftUI
import LocalAuthentication
import DoYourWorkCore

/// The admin lock, for the whole app. There's no admin screen: each admin action sits where it
/// belongs (Yes and No on a profile and in the feed, Edit on a profile, Add a person on the family
/// page, the admin part of Settings) and goes through `requireAdmin`, the way a dare is made from
/// the person's own profile. The first one asks for Face ID or Touch ID, when this phone has that
/// turned on, or an admin's PIN; after that admin stays unlocked for five minutes, so approving a
/// whole day doesn't ask every time. In memory only, never saved: it locks again when the app goes
/// to the background and when the scoreboard is erased. As on Android (`AdminGate`).
@MainActor
final class AdminGate: ObservableObject {
    /// How long one unlock lasts.
    static let unlockedFor: TimeInterval = 5 * 60

    private let store: AppStore
    private let fb: Feedback
    /// When the unlock runs out. Nil while locked.
    private var adminUnlockedUntil: Date?
    /// Mirrors `adminUnlockedUntil` for the screens: Settings shows its admin part while it's true.
    @Published private(set) var isUnlocked = false
    /// The PIN dialog is up (`AdminPinDialog`, drawn over the whole app).
    @Published private(set) var askingForPin = false
    /// What was tapped, run once the unlock goes through.
    private var waiting: (() -> Void)?
    private var expiry: Task<Void, Never>?

    init(store: AppStore, feedback: Feedback) {
        self.store = store
        self.fb = feedback
    }

    /// Runs `action` now if admin is unlocked; otherwise asks first and runs it once unlocked.
    /// Cancelling the question drops it.
    func requireAdmin(_ action: @escaping () -> Void) {
        if let until = adminUnlockedUntil, Date() < until { action(); return }
        // A family with no admin codes has nothing to check against (it can only happen part way
        // through setting up): nothing to lock.
        guard store.admins.contains(where: { store.settings.adminCodes[$0.id] != nil }) else { action(); return }
        waiting = action
        if Self.biometricsReady(store) { askBiometrics() } else { askingForPin = true }
    }

    /// The PIN dialog's Unlock: any admin's code. False, staying locked, if it didn't match.
    func tryPin(_ code: String) -> Bool {
        guard store.checkAdminCode(code) else { fb.error(); return false }
        askingForPin = false
        unlock()
        return true
    }

    /// The PIN dialog's Cancel: what was tapped doesn't happen.
    func cancel() {
        askingForPin = false
        waiting = nil
    }

    /// Locks again now: the app went to the background, or the scoreboard was erased.
    func lock() {
        adminUnlockedUntil = nil
        isUnlocked = false
        expiry?.cancel(); expiry = nil
        askingForPin = false
        waiting = nil
    }

    /// Face ID or Touch ID, only where an admin turned it on for this phone (it belongs to whoever
    /// owns the phone, which on a child's own phone is the child) and the phone has it set up.
    static func biometricsReady(_ store: AppStore) -> Bool {
        store.settings.biometricUnlock && LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    }

    private func askBiometrics() {
        let ctx = LAContext()
        ctx.localizedFallbackTitle = "Use PIN"
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Unlock admin") { ok, error in
            let code = (error as? LAError)?.code
            Task { @MainActor in
                if ok { self.unlock(); return }
                switch code {
                // Backed out: nothing happens, as with Cancel on the PIN.
                case .userCancel?, .systemCancel?, .appCancel?: self.waiting = nil
                // "Use PIN", or Face ID that didn't work out: the PIN instead.
                default: self.askingForPin = true
                }
            }
        }
    }

    private func unlock() {
        let until = Date().addingTimeInterval(Self.unlockedFor)
        adminUnlockedUntil = until
        isUnlocked = true
        fb.unlock()
        // Fold Settings' admin part away again once the five minutes are up.
        expiry?.cancel()
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.unlockedFor))
            guard !Task.isCancelled, let self, self.adminUnlockedUntil == until else { return }
            self.adminUnlockedUntil = nil
            self.isUnlocked = false
        }
        let action = waiting
        waiting = nil
        action?()
    }
}

/// "Admin PIN": the small dialog `AdminGate` puts over the whole app when it needs a code. A wrong
/// one shakes the dialog, says so and stays open. As on Android (`AdminGate`'s PIN dialog).
struct AdminPinDialog: View {
    @EnvironmentObject var gate: AdminGate
    @State private var code = ""
    @State private var wrong = false
    @State private var shakes = 0
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
                .onTapGesture { gate.cancel() }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 14) {
                Text("Admin PIN").font(.app(.title3)).fontWeight(.black).foregroundStyle(Color.appText)
                    .accessibilityAddTraits(.isHeader)
                // The normal keyboard, not a number pad: admin codes can have letters in them.
                SecureField("PIN", text: $code)
                    .textContentType(.oneTimeCode).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .font(.app(.title3)).foregroundStyle(Color.appText)
                    .padding(.horizontal, 14).frame(minHeight: 50)
                    .background(Color.appBackground.opacity(ThemeStore.shared.isGlass ? 0.35 : 1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .focused($focused)
                    .onSubmit(check)
                    // The message goes once they start typing again, not when a wrong code empties the field.
                    .onChange(of: code) { _, now in if !now.isEmpty { wrong = false } }
                    .accessibilityIdentifier("admin-pin")
                if wrong {
                    Text("That didn't match.").font(.app(.footnote)).fontWeight(.semibold).foregroundStyle(Theme.bad)
                }
                HStack(spacing: 10) {
                    Button { gate.cancel() } label: {
                        Text("Cancel").frame(maxWidth: .infinity, minHeight: 46)
                            .background(Color.appBackground.opacity(ThemeStore.shared.isGlass ? 0.35 : 1), in: Capsule())
                    }
                    .foregroundStyle(Color.appText)
                    Button(action: check) {
                        Text("Unlock").frame(maxWidth: .infinity, minHeight: 46)
                            .background(Palette.heat.stops[0].opacity(code.isEmpty ? 0.4 : 1), in: Capsule())
                    }
                    .foregroundStyle(Palette.heat.ink)
                    .disabled(code.isEmpty)
                    .accessibilityIdentifier("admin-pin-unlock")
                }
                .font(.app(.callout)).fontWeight(.bold)
                .buttonStyle(BandPress())
            }
            .padding(20)
            .frame(maxWidth: 340)
            .panel(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .background(Color.appBackground.opacity(ThemeStore.shared.isGlass ? 0 : 1), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .modifier(Shake(shakes: CGFloat(shakes)))
            .padding(24)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .onAppear { focused = true }
    }

    private func check() {
        guard !code.isEmpty else { return }
        if !gate.tryPin(code) {
            wrong = true; code = ""
            withAnimation(.linear(duration: 0.4)) { shakes += 1 }
        }
    }
}

/// A quick side-to-side shake, for a wrong code.
private struct Shake: GeometryEffect {
    var shakes: CGFloat
    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(shakes * .pi * 4), y: 0))
    }
}

/// "Yes" and "No" on a chore that's waiting, wherever it shows (a profile's tile, the feed). Shown on
/// every phone; tapping one asks for admin first unless it's already unlocked. `ink` is the colour
/// of what they sit on: the tile's ink on a lit tile, the text colour on a feed row.
/// As on Android (`ApproveButtons`).
struct ApproveButtons: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @EnvironmentObject var gate: AdminGate
    let log: ChoreLog
    var ink: Color = Color.appText
    var fill: Color = Color.surface

    var body: some View {
        HStack(spacing: 6) {
            Button {
                gate.requireAdmin { if store.approve(log) { fb.levelUp() } else { fb.approve() } }
            } label: {
                Text("Yes").foregroundStyle(fill)
                    .padding(.horizontal, 14).frame(minWidth: 44, minHeight: 36).background(ink, in: Capsule())
            }
            .accessibilityLabel("Approve this chore")
            Button {
                gate.requireAdmin { store.setStatus(log, Status.rejected); fb.reject() }
            } label: {
                Text("No").foregroundStyle(ink)
                    .padding(.horizontal, 14).frame(minWidth: 44, minHeight: 36)
                    .overlay(Capsule().strokeBorder(ink.opacity(0.8), lineWidth: 2))
                    .contentShape(Capsule())
            }
            .accessibilityLabel("Turn down this chore")
        }
        .font(.app(.footnote)).fontWeight(.black)
        .buttonStyle(BandPress())
    }
}

/// "Approve all N": every one of a person's chores waiting today, in one tap. As on Android.
struct ApproveAllButton: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @EnvironmentObject var gate: AdminGate
    let playerId: String
    let logs: [ChoreLog]

    var body: some View {
        Button("Approve all \(logs.count)") {
            gate.requireAdmin {
                var leveled = false
                for l in logs where store.approve(l) { leveled = true }
                if leveled { fb.levelUp() } else { fb.approve() }
            }
        }
        .buttonStyle(TermButtonStyle(filled: true))
        .accessibilityIdentifier("approve-all-\(playerId)")
    }
}
