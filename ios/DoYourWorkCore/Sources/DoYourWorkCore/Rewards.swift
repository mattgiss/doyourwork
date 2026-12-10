import Foundation

/// A rank's name: someone's version (v3.2) says how far they've come, their title (Legend) gives it
/// a name. Both come from the same lifetime points (`Engine.rank`), as the borders do.
public struct RankTitle: Hashable, Sendable {
    public let name: String
    /// Lifetime points at which this title is earned.
    public let minXp: Int
}

/// One finished week's GOAT: whoever had the most points that week (a tie crowns everyone tied).
public struct GoatWeek: Hashable, Sendable {
    /// Monday the week started, yyyy-MM-dd.
    public let week: String
    /// Player ids, sorted.
    public let winners: [String]
    /// The winning score.
    public let points: Int
    /// True for a week settled by a weekly bonus brought over from the family's earlier records
    /// (`Rewards.goatBonusChoreId`) rather than by the scores.
    public let bonus: Bool
}

/// A badge: earned once a number someone has built up reaches `target`. Nothing about badges is
/// stored; each phone works them out from the chore log, so old chores count too.
public struct Badge: Hashable, Sendable, Identifiable {
    public enum Measure: String, Sendable {
        case chores, points, goatWins, bestWeek, longestStreak, earlyBird, nightOwl, mostInADay, personalBests
    }
    public let id: String
    public let emoji: String
    public let name: String
    public let detail: String
    public let measure: Measure
    public let target: Int
}

/// What badges are measured on, for one player.
public struct RewardStats: Hashable, Sendable {
    /// Approved chores (one per chore per day; weekly bonuses aren't chores).
    public var chores = 0
    /// Lifetime points, as their version counts them (chore xp plus dare points).
    public var points = 0
    public var goatWins = 0
    /// Their most points in one week.
    public var bestWeek = 0
    /// Their longest run of days with an approved chore.
    public var longestStreak = 0
    /// Chores done before noon.
    public var earlyBird = 0
    /// Chores done from 6 pm on.
    public var nightOwl = 0
    /// Their most chores in one day.
    public var mostInADay = 0
    /// Weeks that beat every earlier week of theirs (their first scoring week doesn't count).
    public var personalBests = 0

    public init() {}

    public func value(_ m: Badge.Measure) -> Int {
        switch m {
        case .chores: chores
        case .points: points
        case .goatWins: goatWins
        case .bestWeek: bestWeek
        case .longestStreak: longestStreak
        case .earlyBird: earlyBird
        case .nightOwl: nightOwl
        case .mostInADay: mostInADay
        case .personalBests: personalBests
        }
    }
}

public struct BadgeStatus: Hashable, Sendable, Identifiable {
    public let badge: Badge
    /// How far they've got, capped at the target.
    public let progress: Int
    public var earned: Bool { progress >= badge.target }
    public var id: String { badge.id }
}

/// Ranks, GOAT of the week and badges: one ladder of lifetime points, plus weekly wins and
/// milestones, all worked out from the chore log. The same on Android (`Rewards.kt`), checked by
/// both against native/fixtures/rewards-scenarios.json.
public enum Rewards {
    /// The chore id of the weekly GOAT bonus brought over from the family's earlier records. A week
    /// with one of these is won by whoever got it, instead of by the scores, so it isn't counted twice.
    public static let goatBonusChoreId = "v1-beat-the-goat"

    // MARK: Titles

    /// 25 titles. The thresholds are the first chore app's levels on today's point scale (a 25th of
    /// the old points). Expert Helper shared Dependable's threshold there; it sits between its
    /// neighbours here so every title can be held.
    public static let titles: [RankTitle] = [
        ("Beginner", 0), ("Getting Started", 400), ("Chore Learner", 600), ("Helper", 800), ("Hard Worker", 1200),
        ("Dedicated", 1600), ("Committed", 2000), ("Reliable", 2200), ("Dependable", 2400), ("Expert Helper", 2600),
        ("Pro", 2800), ("Advanced", 3000), ("Elite", 3200), ("Master", 3400), ("Veteran", 4000),
        ("Champion", 4400), ("Hero", 4800), ("All-Star", 5200), ("Super Star", 5600), ("Legend", 6000),
        ("Mythic", 7000), ("Epic", 8000), ("Immortal", 9000), ("Divine", 10000), ("Ultimate", 12000),
    ].map { RankTitle(name: $0.0, minXp: $0.1) }

    /// The title this many lifetime points has earned.
    public static func title(xp: Int) -> RankTitle { titles.last { $0.minXp <= xp } ?? titles[0] }

    /// The next title, and how many more points it needs. Nil at the top.
    public static func nextTitle(xp: Int) -> (title: RankTitle, pointsToGo: Int)? {
        titles.first { $0.minXp > xp }.map { ($0, $0.minXp - xp) }
    }

    /// How a rank reads: "v3.2 · Legend".
    public static func rankLine(xp: Int) -> String { "\(Engine.rank(xp: xp).version) · \(title(xp: xp).name)" }

    // MARK: Weeks

    /// Each week's points for a player (approved chores once per chore per day, plus settled dare
    /// points), keyed by the Monday it starts. Weeks with nothing are left out. Same sum as
    /// `Engine.weekPoints` for the current week.
    public static func weeklyPoints(playerId: String, logs: [ChoreLog], dares: [Dare], now: Date, calendar: Calendar) -> [String: Int] {
        let today = Engine.dayKey(now, calendar: calendar)
        var out: [String: Int] = [:]
        for (day, log) in Engine.approvedOncePerDay(playerId: playerId, logs: logs, calendar: calendar) {
            out[Engine.dayKey(Engine.weekStart(day, calendar: calendar), calendar: calendar), default: 0] += log.points
        }
        for d in dares where Engine.settled(d, today: today) && (d.from == playerId || d.target == playerId) {
            let pts = Engine.darePoints(playerId: playerId, d, logs: logs, calendar: calendar)
            guard pts > 0, let day = date(d.day, calendar: calendar) else { continue }
            out[Engine.dayKey(Engine.weekStart(day, calendar: calendar), calendar: calendar), default: 0] += pts
        }
        return out.filter { $0.value != 0 }
    }

    /// Every finished week's GOAT among `playerIds` (the people who play), oldest first, from the
    /// first week anyone scored to last week. A week where nobody scored has no GOAT. A week with a
    /// weekly GOAT bonus (`goatBonusChoreId`) goes to whoever got the bonus.
    public static func goatWeeks(playerIds: [String], logs: [ChoreLog], dares: [Dare], now: Date, calendar: Calendar) -> [GoatWeek] {
        let thisWeek = Engine.dayKey(Engine.weekStart(now, calendar: calendar), calendar: calendar)
        let ids = Set(playerIds)
        var scores: [String: [String: Int]] = [:]   // week -> player -> points
        for p in ids {
            for (week, pts) in weeklyPoints(playerId: p, logs: logs, dares: dares, now: now, calendar: calendar) { scores[week, default: [:]][p] = pts }
        }
        var bonusWinners: [String: Set<String>] = [:]
        for l in logs where l.choreId == goatBonusChoreId && l.status == Status.approved && ids.contains(l.playerId) {
            bonusWinners[Engine.dayKey(Engine.weekStart(l.timestamp, calendar: calendar), calendar: calendar), default: []].insert(l.playerId)
        }
        var out: [GoatWeek] = []
        for week in Set(scores.keys).union(bonusWinners.keys).sorted() where week < thisWeek {
            let byPlayer = scores[week] ?? [:]
            if let bonus = bonusWinners[week] {
                let winners = bonus.sorted(by: utf16Less)
                out.append(GoatWeek(week: week, winners: winners, points: winners.map { byPlayer[$0] ?? 0 }.max() ?? 0, bonus: true))
                continue
            }
            guard let top = byPlayer.values.max(), top > 0 else { continue }
            out.append(GoatWeek(week: week, winners: byPlayer.filter { $0.value == top }.keys.sorted(by: utf16Less), points: top, bonus: false))
        }
        return out
    }

    /// How many weeks this player was GOAT.
    public static func goatWins(playerId: String, weeks: [GoatWeek]) -> Int { weeks.filter { $0.winners.contains(playerId) }.count }

    /// Who's out in front this week so far (all of them on a tie); empty while nobody has points.
    public static func leaders(playerIds: [String], logs: [ChoreLog], dares: [Dare], now: Date, calendar: Calendar) -> [String] {
        let pts = Dictionary(playerIds.map { ($0, Engine.weekPoints(playerId: $0, logs: logs, dares: dares, now: now, calendar: calendar)) },
                             uniquingKeysWith: { a, _ in a })
        guard let top = pts.values.max(), top > 0 else { return [] }
        return pts.filter { $0.value == top }.keys.sorted(by: utf16Less)
    }

    // MARK: Badges

    public static let badges: [Badge] = [
        Badge(id: "first-steps", emoji: "👣", name: "First Steps", detail: "Do your first chore", measure: .chores, target: 1),
        Badge(id: "getting-started", emoji: "🌱", name: "Getting Started", detail: "Do 10 chores", measure: .chores, target: 10),
        Badge(id: "chore-champion", emoji: "🏅", name: "Chore Champion", detail: "Do 50 chores", measure: .chores, target: 50),
        Badge(id: "hundred-club", emoji: "💯", name: "Hundred Club", detail: "Do 100 chores", measure: .chores, target: 100),
        Badge(id: "chore-master", emoji: "🧹", name: "Chore Master", detail: "Do 250 chores", measure: .chores, target: 250),
        Badge(id: "chore-legend", emoji: "👑", name: "Chore Legend", detail: "Do 500 chores", measure: .chores, target: 500),
        Badge(id: "point-starter", emoji: "⭐", name: "Point Starter", detail: "Earn 40 points", measure: .points, target: 40),
        Badge(id: "point-collector", emoji: "🌟", name: "Point Collector", detail: "Earn 200 points", measure: .points, target: 200),
        Badge(id: "point-master", emoji: "💎", name: "Point Master", detail: "Earn 400 points", measure: .points, target: 400),
        Badge(id: "point-legend", emoji: "🏆", name: "Point Legend", detail: "Earn 1,000 points", measure: .points, target: 1000),
        Badge(id: "first-goat", emoji: "🐐", name: "First GOAT", detail: "Be GOAT of the week", measure: .goatWins, target: 1),
        Badge(id: "goat-dynasty", emoji: "🏰", name: "GOAT Dynasty", detail: "Be GOAT of the week 3 times", measure: .goatWins, target: 3),
        Badge(id: "goat-domination", emoji: "🔥", name: "GOAT Domination", detail: "Be GOAT of the week 5 times", measure: .goatWins, target: 5),
        Badge(id: "high-roller", emoji: "🎲", name: "High Roller", detail: "Earn 200 points in one week", measure: .bestWeek, target: 200),
        Badge(id: "daily-dedication", emoji: "📅", name: "Daily Dedication", detail: "Do chores 3 days in a row", measure: .longestStreak, target: 3),
        Badge(id: "weekly-warrior", emoji: "⚔️", name: "Weekly Warrior", detail: "Do chores 7 days in a row", measure: .longestStreak, target: 7),
        Badge(id: "unstoppable", emoji: "🚀", name: "Unstoppable", detail: "Do chores 14 days in a row", measure: .longestStreak, target: 14),
        Badge(id: "legendary", emoji: "🌈", name: "Legendary", detail: "Do chores 30 days in a row", measure: .longestStreak, target: 30),
        Badge(id: "early-bird", emoji: "🐦", name: "Early Bird", detail: "Do 5 chores before noon", measure: .earlyBird, target: 5),
        Badge(id: "night-owl", emoji: "🦉", name: "Night Owl", detail: "Do 5 chores after 6 pm", measure: .nightOwl, target: 5),
        Badge(id: "speed-demon", emoji: "⚡", name: "Speed Demon", detail: "Do 5 chores in one day", measure: .mostInADay, target: 5),
        Badge(id: "overachiever", emoji: "📈", name: "Overachiever", detail: "Beat your best week 3 times", measure: .personalBests, target: 3),
    ]

    /// What badges are measured on. `xp` is their lifetime points (chore xp plus dare points), and
    /// `weeks` the family's GOAT weeks (`goatWeeks`).
    public static func stats(playerId: String, xp: Int, weeks: [GoatWeek], logs: [ChoreLog], dares: [Dare], now: Date, calendar: Calendar) -> RewardStats {
        var s = RewardStats()
        s.points = xp
        s.goatWins = goatWins(playerId: playerId, weeks: weeks)
        let done = Engine.approvedOncePerDay(playerId: playerId, logs: logs, calendar: calendar).filter { $0.log.choreId != goatBonusChoreId }
        s.chores = done.count
        var perDay: [Date: Int] = [:]
        for (day, log) in done {
            perDay[day, default: 0] += 1
            let hour = calendar.component(.hour, from: log.timestamp)
            if hour < 12 { s.earlyBird += 1 }
            if hour >= 18 { s.nightOwl += 1 }
        }
        s.mostInADay = perDay.values.max() ?? 0
        var run = 0
        var prev: Date?
        for day in perDay.keys.sorted() {
            run = prev.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) } == day ? run + 1 : 1
            s.longestStreak = max(s.longestStreak, run)
            prev = day
        }
        let byWeek = weeklyPoints(playerId: playerId, logs: logs, dares: dares, now: now, calendar: calendar)
        var best = 0
        for week in byWeek.keys.sorted() {
            let pts = byWeek[week]!
            if pts > best { if best > 0 { s.personalBests += 1 }; best = pts }
        }
        s.bestWeek = best
        return s
    }

    /// Every badge, in order, with how far this player has got.
    public static func badgeStatus(_ stats: RewardStats) -> [BadgeStatus] {
        badges.map { BadgeStatus(badge: $0, progress: min(stats.value($0.measure), $0.target)) }
    }

    // MARK: Helpers

    /// The local midnight of a yyyy-MM-dd day key.
    public static func date(_ key: String, calendar: Calendar) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    /// By UTF-16 code units, as Kotlin compares strings.
    static func utf16Less(_ a: String, _ b: String) -> Bool { a.utf16.lexicographicallyPrecedes(b.utf16) }
}
