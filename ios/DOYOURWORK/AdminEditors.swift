import SwiftUI
import DoYourWorkCore

/// Adding someone (`member` nil) or changing them: username, display name, whether they do chores,
/// admin and their admin code, and removing them. Opened through `AdminGate` from a profile's
/// "Edit" or the family page's "Add a person". As on Android (`MemberEditor`).
struct MemberEditor: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @Environment(\.dismiss) private var dismiss
    let member: Player?
    @State private var draft = AppStore.MemberDraft()
    @State private var confirmingRemove = false

    var body: some View {
        let problem = store.problem(with: draft, for: member?.id)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(member.map { "Edit \($0.name)" } ?? "Add a person").font(.app(.headline)).foregroundStyle(Theme.accent)
                    Spacer()
                    Button("Cancel") { dismiss() }
                }
                TextField("Username", text: $draft.name)
                    .textFieldStyle(.roundedBorder).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("member-name")
                TextField("Display name (optional)", text: $draft.displayName)
                    .textFieldStyle(.roundedBorder).textInputAutocapitalization(.never).autocorrectionDisabled()
                Text("Points are kept under the username. The display name is only what's shown.")
                    .font(.app(.footnote)).foregroundStyle(.secondary)
                Toggle("Does chores", isOn: $draft.plays)
                Toggle("Admin", isOn: $draft.isAdmin)
                if draft.isAdmin {
                    SecureField(member?.isAdmin == true ? "New admin code (leave empty to keep theirs)" : "Their admin code (\(AdminCode.minLength) or more)",
                                text: $draft.newCode)
                        .textFieldStyle(.roundedBorder).textContentType(.oneTimeCode)
                        .accessibilityIdentifier("member-code")
                }
                if let problem, !draft.name.isEmpty { Text(problem).font(.app(.footnote)).foregroundStyle(Theme.bad) }
                TermButton(label: "Save", enabled: problem == nil) {
                    if store.saveMember(draft, id: member?.id) { fb.approve(); dismiss() }
                }
                if let member, store.canRemove(member) {
                    Button("Remove \(member.name)…", role: .destructive) { confirmingRemove = true }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .confirmationDialog("Remove \(member.name)?", isPresented: $confirmingRemove, titleVisibility: .visible) {
                            Button("Remove and delete their history", role: .destructive) { store.removeMember(member); dismiss() }
                            Button("Cancel", role: .cancel) {}
                        } message: { Text("Their chores and points are deleted from this device. This can't be undone.") }
                }
            }
            .padding(20)
        }
        .onAppear { if let member { draft = store.draft(for: member) } }
        .presentationDetents([.large])
    }
}

/// Adding chores to the family's list, in plain words (`ChoreIntakeView`). From Settings' admin part.
struct ChoreAdder: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Add chores").font(.app(.headline)).foregroundStyle(Theme.accent)
                    Spacer()
                    Button("Cancel") { dismiss() }
                }
                ChoreIntakeView(existing: store.pool) { store.addChores($0); fb.approve(); dismiss() }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

/// One chore's name and minutes, and taking it off the list. From Settings' admin part.
/// As on Android (`ChoreEditor`).
struct ChoreEditor: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @Environment(\.dismiss) private var dismiss
    let chore: Chore
    @State private var name = ""
    @State private var minutes = 5

    var body: some View {
        let clean = ChoreIntake.tidyName(name)
        let clash = clean.map { n in store.pool.contains { $0.id != chore.id && $0.name == n } } ?? false
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Edit chore").font(.app(.headline)).foregroundStyle(Theme.accent)
                    Spacer()
                    Button("Cancel") { dismiss() }
                }
                TextField("Chore", text: $name)
                    .textFieldStyle(.roundedBorder).textInputAutocapitalization(.never)
                    .accessibilityIdentifier("chore-name")
                Stepper("\(minutes) minutes", value: $minutes, in: ChoreIntake.minuteRange)
                Text("Worth \(ChoreIntake.make(name: "x", minutes: minutes).pts) points.").font(.app(.footnote)).foregroundStyle(.secondary)
                if clash { Text("There's already a chore with that name.").font(.app(.footnote)).foregroundStyle(Theme.bad) }
                TermButton(label: "Save", enabled: clean != nil && !clash) {
                    store.updateChore(chore, name: name, minutes: minutes); fb.approve(); dismiss()
                }
                if store.pool.count > 1 {
                    Button("Remove this chore", role: .destructive) { store.removeChore(chore); fb.reject(); dismiss() }
                        .frame(maxWidth: .infinity, minHeight: 44)
                    Text("Points already earned for it are kept.").font(.app(.footnote)).foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
        .onAppear { name = chore.name; minutes = chore.tiers.first ?? 5 }
        .presentationDetents([.medium, .large])
    }
}

extension View {
    /// Sheets are their own window: hand them the app's objects and look.
    func appChrome(_ store: AppStore, _ fb: Feedback) -> some View {
        environmentObject(store).environmentObject(fb).font(.app(.body)).tint(Theme.accent).preferredColorScheme(ThemeStore.shared.isLight ? .light : .dark)
    }
}
