import SwiftUI
import DoYourWorkCore

/// Daring someone, inside their profile (opened by its "Dare"): guess which of their chores they'll
/// do today. Optional, up to three a day across everyone. Their chores as tiles, the same list they
/// see, most overdue first; tap to dare, tap again to take it back. Your dares on them are listed
/// under the tiles; everyone's are revealed in the feed after midnight. As on Android (`DarePicker`).
struct DarePicker: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    let target: Player
    let onDone: () -> Void
    @State private var note: String?

    var body: some View {
        let me = store.me ?? ""
        let mine = store.dares.filter { $0.from == me && $0.day == store.todayKey }
        let onThem = mine.filter { $0.target == target.id }
        let left = Engine.maxDaresPerDay - mine.count
        let locked = store.submittedToday(target.id)
        let name = store.shownName(target)
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    Text("Guess what \(name) will do today. If they do it and it's approved, you get \(Engine.dareGuesserPoints) points and they get \(Engine.dareDoerPoints). Nobody sees the dares until tomorrow.")
                        .font(.app(.callout)).foregroundStyle(Color.done)
                    Text(left <= 0 ? "All \(Engine.maxDaresPerDay) dares made today" : "\(left) of \(Engine.maxDaresPerDay) dares left today")
                        .font(.app(.footnote)).fontWeight(.bold).foregroundStyle(Color.appText)
                    // A refusal or a card already sent, where it's seen whatever was tapped.
                    if locked {
                        Text("\(name) already sent today's card, so it's too late to dare them.")
                            .font(.app(.footnote)).fontWeight(.semibold).foregroundStyle(Theme.warn)
                    } else if let note {
                        Text(note).font(.app(.footnote)).fontWeight(.semibold).foregroundStyle(Theme.bad)
                    }
                    LazyVGrid(columns: ChoreTile.columns, spacing: 10) {
                        let pool = store.pickable(target.id)
                        ForEach(Array(pool.enumerated()), id: \.element.id) { i, c in
                            let on = onThem.contains { $0.choreId == c.id }
                            ChoreTile(name: c.name, minutes: c.currentMinutes, escalLevel: c.escalLevel, checked: on,
                                      index: i, count: pool.count, picking: true) {
                                let why = store.toggleDare(target, c.id)
                                note = why
                                if why != nil { fb.error() } else if on { fb.tick(false) } else { fb.dare() }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 14)
            }
            VStack(alignment: .leading, spacing: 8) {
                if !onThem.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your dares on \(name) today").font(.app(.subheadline)).fontWeight(.black).foregroundStyle(Color.appText)
                        Text(onThem.map { store.choreName($0.choreId) }.joined(separator: ", ") + " · secret until tomorrow")
                            .font(.app(.callout)).foregroundStyle(Color.done).lineLimit(2)
                    }
                    .accessibilityElement(children: .combine)
                }
                TermButton(label: "Done") { fb.tap(); onDone() }
            }
            .padding(.horizontal, 16).padding(.bottom, 8)
        }
    }
}
