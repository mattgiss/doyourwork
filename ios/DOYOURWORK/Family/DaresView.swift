import SwiftUI
import DoYourWorkCore

/// Make today's secret dares: guess which chores someone else will do. Optional, up to three a day.
/// Only your own dares show here; everyone's are revealed in the feed after midnight. Drawn like
/// the rest of the app (theme, dark / light / glass, rounded cards), not in a colour of its own.
struct DaresView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @Environment(\.dismiss) private var dismiss
    /// Set when this is shown in a pane, not presented over the app: closes the pane.
    var onBack: (() -> Void)? = nil
    /// Opened from someone's profile: dare them first.
    var initialTarget: String? = nil
    @State private var targetId: String?
    @State private var note: String?

    var body: some View {
        let me = store.me ?? ""
        let others = store.players.filter { $0.id != me }
        let target = others.first { $0.id == targetId } ?? others.first
        let mine = store.dares.filter { $0.from == me && $0.day == store.todayKey }
        let byId = Dictionary(store.players.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let left = Engine.maxDaresPerDay - mine.count
        VStack(spacing: 0) {
            header(left: left)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    // A locked target already has its own standing line below; don't say it twice.
                    let locked = target.map { store.submittedToday($0.id) } ?? false
                    if let note, !locked { Text(note).font(.app(.footnote)).fontWeight(.semibold).foregroundStyle(Theme.bad) }
                    Text("Guess what someone will do today. If they do it and it's approved, you get \(Engine.dareGuesserPoints) points and they get \(Engine.dareDoerPoints). Nobody sees the dares until tomorrow.")
                        .font(.app(.callout)).foregroundStyle(Color.done)

                    if let target {
                        GroupCard {
                            Text("Who are you daring?").font(.app(.headline)).foregroundStyle(Color.appText)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(others) { p in person(p, picked: p.id == target.id) }
                                }
                                .padding(.vertical, 2)
                            }
                            if store.submittedToday(target.id) {
                                Text("\(store.shownName(target)) already sent today's card, so it's too late to dare them.")
                                    .font(.app(.footnote)).fontWeight(.semibold).foregroundStyle(Theme.warn)
                            }
                        }
                        Text("Pick a chore for \(store.shownName(target))").font(.app(.headline)).foregroundStyle(Color.appText).padding(.top, 4)
                        // The same list the target sees, most overdue first: the likeliest chores are on top.
                        LazyVGrid(columns: ChoreTile.columns, spacing: 10) {
                            ForEach(store.pickable(target.id)) { c in dareTile(c, target: target, mine: mine) }
                        }
                        if !mine.isEmpty {
                            GroupCard {
                                Text("Your dares today").font(.app(.headline)).foregroundStyle(Color.appText)
                                ForEach(mine, id: \.self) { d in
                                    HStack(spacing: 10) {
                                        if let p = byId[d.target] {
                                            AvatarView(player: p, size: 40, showsBorder: false).frame(width: 30, height: 30).offset(y: -3)
                                        }
                                        Text("\(store.choreName(d.choreId)) · \(byId[d.target].map(store.shownName) ?? d.target)")
                                            .font(.app(.callout)).foregroundStyle(Color.appText)
                                    }
                                    .accessibilityElement(children: .combine)
                                }
                                Text("Secret until tomorrow.").font(.app(.footnote)).foregroundStyle(Color.done)
                            }
                            .padding(.top, 4)
                        }
                    } else {
                        Text("Once there's someone else playing, you can dare them.").font(.app(.callout)).foregroundStyle(Color.done).padding(.vertical, 24)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 24)
            }
        }
        .background(AppBackdrop().ignoresSafeArea())
        .onAppear { if targetId == nil { targetId = initialTarget } }
    }

    /// "Dares" on a card of the theme's main colour, like a profile's.
    private func header(left: Int) -> some View {
        HStack(spacing: 10) {
            Button { fb.tap(); if let onBack { onBack() } else { dismiss() } } label: {
                Image(systemName: "chevron.left").font(.system(size: 18, weight: .bold)).frame(width: 32, height: 44)
            }
            .accessibilityLabel("Back").accessibilityIdentifier("back")
            Image(systemName: "bolt.fill").font(.system(size: 22, weight: .bold))
            VStack(alignment: .leading, spacing: 0) {
                Text("Dares").font(.app(.title3)).fontWeight(.black).accessibilityAddTraits(.isHeader)
                Text(left <= 0 ? "All \(Engine.maxDaresPerDay) made today" : "\(left) of \(Engine.maxDaresPerDay) left today")
                    .font(.app(.caption)).fontWeight(.semibold).opacity(0.85)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Palette.heat.ink).tint(Palette.heat.ink)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Palette.heat.stops[0], in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 16).padding(.top, 8)
    }

    private func person(_ p: Player, picked: Bool) -> some View {
        Button { fb.tap(); targetId = p.id; note = nil } label: {
            VStack(spacing: 0) {
                AvatarView(player: p, size: 64)
                Text(store.shownName(p)).font(.app(.caption)).fontWeight(.bold).foregroundStyle(Color.appText)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(width: 76).padding(.bottom, 8)
            .background(picked ? Color.surface : .clear, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                if picked { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.heat.stops[0], lineWidth: 3) }
            }
        }
        .buttonStyle(BandPress())
        .accessibilityLabel(store.shownName(p))
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityIdentifier("dare-target-\(p.id)")
    }

    private func dareTile(_ c: EnrichedChore, target: Player, mine: [Dare]) -> some View {
        let on = mine.contains { $0.target == target.id && $0.choreId == c.id }
        return ChoreTile(name: c.name, minutes: c.currentMinutes, escalLevel: c.escalLevel, checked: on, picking: true) {
            let why = store.toggleDare(target, c.id)
            note = why
            if why != nil { fb.error() } else if on { fb.tick(false) } else { fb.dare() }
        }
    }
}
