import SwiftUI
import LocalAuthentication
import DoYourWorkCore

/// Settings' admin part. Open on an admin's own phone and while admin is unlocked; otherwise one
/// row, "Admin settings", with Unlock. Then, as rounded cards: whose phone this is (linked only),
/// the chores, the phones, backup, and this phone's own settings. Every change goes through
/// `AdminGate`, which only asks when admin isn't unlocked already. As on Android (`AdminSettings`).
struct AdminSettings: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @EnvironmentObject var gate: AdminGate

    /// This phone is an admin's own: their settings are simply part of their Settings.
    private var adminsPhone: Bool {
        guard let me = store.me else { return false }
        return store.members.first { $0.id == me }?.isAdmin == true
    }

    var body: some View {
        if adminsPhone || gate.isUnlocked {
            VStack(alignment: .leading, spacing: 14) {
                Text("Admin settings").font(.app(.title3)).fontWeight(.black).foregroundStyle(Color.appText)
                    .padding(.horizontal, 4).padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)
                if store.isLinked { WhosePhoneCard() }
                ChoresCard()
                OffTheFamilyPageCard()
                GroupCard { PhonesSection() }
                BackupCard()
                ThisPhoneCard()
            }
        } else {
            HStack {
                Text("Admin settings").font(.app(.headline)).foregroundStyle(Color.appText)
                Spacer()
                Button { fb.tap(); gate.requireAdmin {} } label: {
                    Text("Unlock").font(.app(.footnote)).fontWeight(.bold).foregroundStyle(Palette.heat.ink)
                        .padding(.horizontal, 16).frame(minHeight: 40)
                        .background(Palette.heat.stops[0], in: Capsule())
                }
                .buttonStyle(BandPress())
                .accessibilityIdentifier("admin-unlock")
            }
            .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 56)
            .panel(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }
}

/// "This is riley's phone", and changing whose it is. Dares are made as this person.
private struct WhosePhoneCard: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @EnvironmentObject var gate: AdminGate
    @State private var changing = false

    var body: some View {
        let mine = store.me.flatMap { id in store.members.first { $0.id == id } }
        GroupCard {
            HStack {
                Text(mine.map { "This is \(store.shownName($0))'s phone" } ?? "Whose phone is this?")
                    .font(.app(.headline)).foregroundStyle(Color.appText)
                Spacer()
                if !changing {
                    Button("Change") { fb.tap(); gate.requireAdmin { changing = true } }
                        .font(.app(.footnote)).fontWeight(.bold).foregroundStyle(Color.appText).frame(minHeight: 44)
                }
            }
            if changing {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.players) { p in
                            let on = p.id == store.me
                            Button(store.shownName(p)) {
                                fb.tap(); gate.requireAdmin { store.setMe(p); changing = false }
                            }
                            .font(.app(.callout)).fontWeight(.bold).foregroundStyle(on ? Palette.heat.ink : Color.appText)
                            .padding(.horizontal, 18).frame(minHeight: 44)
                            .background(on ? Palette.heat.stops[0] : Color.appBackground.opacity(ThemeStore.shared.isGlass ? 0.35 : 1), in: Capsule())
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
            }
        }
    }
}

/// The family's chores: how many, adding more, and each one's Edit.
private struct ChoresCard: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @EnvironmentObject var gate: AdminGate
    @State private var editing: Chore?
    @State private var adding = false

    var body: some View {
        GroupCard {
            Text("Chores").font(.app(.headline)).foregroundStyle(Color.appText)
            Text(Phrase.count(store.pool.count, "chore")).font(.app(.footnote)).foregroundStyle(Color.done)
            PillButton(label: "Add chores", systemImage: "plus") { fb.tap(); gate.requireAdmin { adding = true } }
                .accessibilityIdentifier("add-chores")
            VStack(spacing: 0) {
                ForEach(store.pool) { c in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(c.name).font(.app(.callout)).foregroundStyle(Color.appText).lineLimit(1)
                            if let when = Engine.scheduleText(c) {
                                Text(when).font(.app(.caption)).foregroundStyle(Color.done).lineLimit(1)
                            }
                            if let owner = c.owner {
                                Text(store.members.first { $0.id == owner }.map { "Only for \(store.shownName($0))" } ?? "Only for one person")
                                    .font(.app(.caption)).foregroundStyle(Color.done).lineLimit(1)
                            }
                        }
                        Spacer()
                        Text("\(c.tiers.first ?? 0) min").font(.app(.footnote)).foregroundStyle(Color.done)
                        Button("Edit") { fb.tap(); gate.requireAdmin { editing = c } }
                            .font(.app(.footnote)).fontWeight(.bold).foregroundStyle(Color.appText)
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityLabel("Edit \(c.name)")
                    }
                    if c.id != store.pool.last?.id { Divider() }
                }
            }
        }
        .sheet(item: $editing) { c in ChoreEditor(chore: c).appChrome(store, fb) }
        .sheet(isPresented: $adding) { ChoreAdder().appChrome(store, fb) }
    }
}

/// Admins who don't do chores aren't on the family page, so they have no profile to edit from:
/// they're edited here.
private struct OffTheFamilyPageCard: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @EnvironmentObject var gate: AdminGate
    @State private var editing: Player?

    var body: some View {
        let others = store.members.filter { !$0.plays }
        if !others.isEmpty {
            GroupCard {
                Text("Not doing chores").font(.app(.headline)).foregroundStyle(Color.appText)
                ForEach(others) { m in
                    HStack {
                        Text(store.adminLabel(m)).font(.app(.callout)).foregroundStyle(Color.appText).lineLimit(1)
                        if m.isAdmin { Text("admin").font(.app(.footnote)).foregroundStyle(Color.done) }
                        Spacer()
                        Button("Edit") { fb.tap(); gate.requireAdmin { editing = m } }
                            .font(.app(.footnote)).fontWeight(.bold).foregroundStyle(Color.appText)
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityLabel("Edit \(m.name)")
                    }
                }
            }
            .sheet(item: $editing) { m in MemberEditor(member: m).appChrome(store, fb) }
        }
    }
}

/// Saving the whole scoreboard as a file, and restoring one.
private struct BackupCard: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        GroupCard {
            Text("Backup").font(.app(.headline)).foregroundStyle(Color.appText)
            Text(store.isLinked ? "The whole scoreboard as a file, or one saved earlier added to the family."
                 : "The whole scoreboard as a file, to restore on a new phone.")
                .font(.app(.footnote)).foregroundStyle(Color.done)
            BackupControls().padding(.horizontal, -16)
        }
    }
}

/// What's only this phone's: the evening reminder, Face ID or Touch ID, and erasing it.
private struct ThisPhoneCard: View {
    /// "5 PM", "17:00": the hour as this phone writes times.
    static func hourText(_ hour: Int) -> String {
        let at = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()
        return at.formatted(date: .omitted, time: .shortened)
    }

    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @EnvironmentObject var gate: AdminGate
    @State private var confirmingErase = false
    @State private var eveningHour = ReminderScheduler.eveningHour

    /// "Face ID", "Touch ID" or "Optic ID": what this phone has. Nil without any.
    private var biometry: String? {
        let ctx = LAContext()
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return nil }
        switch ctx.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return nil
        }
    }

    var body: some View {
        GroupCard {
            Text("This phone").font(.app(.headline)).foregroundStyle(Color.appText)
            Stepper(value: Binding(get: { eveningHour }, set: { h in
                gate.requireAdmin {
                    eveningHour = h; ReminderScheduler.eveningHour = h; ReminderScheduler.shared.reschedule(store, force: true)
                }
            }), in: Reminders.eveningHours) {
                Text("Evening reminder at \(Self.hourText(eveningHour))").font(.app(.callout)).foregroundStyle(Color.appText)
            }
            if let biometry {
                Toggle(isOn: Binding(get: { store.settings.biometricUnlock }, set: { on in gate.requireAdmin { store.setBiometricUnlock(on) } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Unlock with \(biometry)").font(.app(.callout)).foregroundStyle(Color.appText)
                        Text("Only on your own phone.").font(.app(.footnote)).foregroundStyle(Color.done)
                    }
                }
                .tint(Palette.heat.stops[0])
            }
            // A family on several phones lives on in the others: only one on this phone alone is erased.
            if !store.isLinked {
                Button("Erase everything…", role: .destructive) { gate.requireAdmin { confirmingErase = true } }
                    .font(.app(.callout)).fontWeight(.semibold).frame(minHeight: 44)
                    .confirmationDialog("Erase this scoreboard?", isPresented: $confirmingErase, titleVisibility: .visible) {
                        Button("Erase players, chores and points", role: .destructive) { fb.reject(); store.eraseEverything() }
                        Button("Cancel", role: .cancel) {}
                    } message: { Text("Everything is deleted from this device and the app starts over. This can't be undone — save a backup first if you might want it back.") }
            }
        }
    }
}
