import SwiftUI
import DoYourWorkCore

/// Someone's history, opened from the xp bar on their profile: their rank (version and title, and
/// what the next title and border need), the weeks they were GOAT, and their badges. One ladder of
/// points underneath all of it (`Rewards`). As on Android (`HistorySheet`).
struct HistoryView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @Environment(\.dismiss) private var dismiss
    let player: Player

    var body: some View {
        let xp = store.totalXp(player.id)
        let weeks = store.goatWeeks
        let stats = store.rewardStats(player.id, weeks: weeks)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("\(store.shownName(player))'s history").font(.app(.headline)).foregroundStyle(Theme.accent)
                        .lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Done") { fb.tap(); dismiss() }.fontWeight(.semibold).accessibilityIdentifier("history-done")
                }
                RankCard(xp: xp)
                GoatCard(playerId: player.id, weeks: weeks, leaders: store.weekLeaders, calendar: store.calendar)
                BadgesCard(badges: Rewards.badgeStatus(stats))
            }
            .padding(16)
        }
        .background(Color.appBackground.ignoresSafeArea())
        .presentationDragIndicator(.visible)
    }
}

/// Version and title, and how far to the next of each and to the next border.
private struct RankCard: View {
    let xp: Int
    var body: some View {
        let rank = Engine.rank(xp: xp)
        GroupCard {
            Text("Rank").font(.app(.headline)).foregroundStyle(Color.appText)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(rank.version).font(.app(.title)).fontWeight(.black)
                Text(Rewards.title(xp: xp).name).font(.app(.title2)).fontWeight(.bold)
            }
            .foregroundStyle(Color.appText).lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityElement(children: .combine).accessibilityIdentifier("rank-line")
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.appText.opacity(0.15))
                    Capsule().fill(Palette.heat.stops[0]).frame(width: g.size.width * CGFloat(rank.pct) / 100)
                }
            }
            .frame(height: 6)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(rank.into) of \(rank.need) xp to \(rank.nextVersion). \(Phrase.count(xp, "point")) in all.")
                if let next = Rewards.nextTitle(xp: xp) {
                    Text("\(next.pointsToGo) more for the title \(next.title.name).")
                } else {
                    Text("Top title. Nothing left above Ultimate.")
                }
                if let next = Borders.next(xp: xp) {
                    Text("\(next.pointsToGo) more for the \(next.border.name.lowercased()) border.")
                } else {
                    Text("Every border unlocked.")
                }
            }
            .font(.app(.footnote)).foregroundStyle(Color.done)
        }
    }
}

/// How many weeks they were GOAT, which ones, and how this week is going.
private struct GoatCard: View {
    let playerId: String
    let weeks: [GoatWeek]
    let leaders: [String]
    let calendar: Calendar

    var body: some View {
        let won = weeks.filter { $0.winners.contains(playerId) }
        let lastWeek = Engine.dayKey(calendar.date(byAdding: .day, value: -7, to: Engine.weekStart(Date(), calendar: calendar))!, calendar: calendar)
        GroupCard {
            Text("GOAT of the week").font(.app(.headline)).foregroundStyle(Color.appText)
            Text(won.isEmpty ? "Not yet. Whoever earns the most points in a week is that week's GOAT."
                 : "🐐 GOAT \(won.count == 1 ? "once" : "\(won.count) times").")
                .font(.app(.body)).fontWeight(won.isEmpty ? .regular : .bold).foregroundStyle(Color.appText)
                .accessibilityIdentifier("goat-wins")
            if won.last?.week == lastWeek {
                Text("Last week's GOAT!").font(.app(.footnote)).fontWeight(.bold).foregroundStyle(Palette.heat.stops[0])
            }
            if leaders.contains(playerId) {
                Text(leaders.count == 1 ? "Out in front this week." : "Tied for the lead this week.")
                    .font(.app(.footnote)).foregroundStyle(Color.done)
            }
            ForEach(won.reversed(), id: \.week) { w in
                HStack {
                    Text("Week of \(Self.weekName(w.week, calendar))")
                    Spacer()
                    Text(w.bonus ? "weekly bonus" : Phrase.count(w.points, "point") + (w.winners.count > 1 ? ", tied" : ""))
                        .foregroundStyle(Color.done)
                }
                .font(.app(.footnote)).foregroundStyle(Color.appText)
            }
        }
    }

    /// "3 Nov", or "29 Dec 2025" for another year.
    static func weekName(_ key: String, _ calendar: Calendar) -> String {
        guard let date = Rewards.date(key, calendar: calendar) else { return key }
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: Date())
        var style = Date.FormatStyle(date: .omitted, time: .omitted).day().month(.abbreviated)
        if !sameYear { style = style.year() }
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }
}

/// Every badge: earned ones bright, the rest faded with how far along they are.
private struct BadgesCard: View {
    let badges: [BadgeStatus]
    var body: some View {
        GroupCard {
            Text("Badges").font(.app(.headline)).foregroundStyle(Color.appText)
            Text("\(badges.filter(\.earned).count) of \(badges.count) earned.").font(.app(.footnote)).foregroundStyle(Color.done)
                .accessibilityIdentifier("badges-earned")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(badges) { b in
                    VStack(spacing: 3) {
                        Text(b.badge.emoji).font(.system(size: 30)).grayscale(b.earned ? 0 : 1)
                        Text(b.badge.name).font(.app(.caption)).fontWeight(.bold).multilineTextAlignment(.center)
                            .lineLimit(2).minimumScaleFactor(0.7)
                        Text(b.earned ? b.badge.detail : "\(b.progress) of \(b.badge.target)")
                            .font(.app(.caption2)).foregroundStyle(Color.done).multilineTextAlignment(.center)
                            .lineLimit(2).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(Color.appText)
                    .padding(.vertical, 10).padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 112, alignment: .top)
                    .background(Color.appBackground.opacity(ThemeStore.shared.isGlass ? 0.35 : 1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .opacity(b.earned ? 1 : 0.45)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(b.badge.name)
                    .accessibilityValue(b.earned ? "earned. \(b.badge.detail)" : "\(b.badge.detail). \(b.progress) of \(b.badge.target)")
                    .accessibilityIdentifier("badge-\(b.badge.id)")
                }
            }
        }
    }
}
