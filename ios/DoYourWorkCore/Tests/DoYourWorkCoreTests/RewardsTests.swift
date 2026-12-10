import XCTest
@testable import DoYourWorkCore

/// Ranks, GOAT of the week and badges against native/fixtures/rewards-scenarios.json, whose answers
/// come from an independent Python version (`python3 native/tools/rewards-scenarios.py`). Android's
/// `RewardsTest` checks the same file.
final class RewardsTests: XCTestCase {
    struct Fixtures: Decodable {
        let now: Double
        let goatBonusChoreId: String
        let titles: [TitleRow]
        let badges: [BadgeRow]
        let titleVectors: [TitleVector]
        let scenarios: [Scenario]
    }
    struct TitleRow: Decodable { let name: String; let minXp: Int }
    struct BadgeRow: Decodable { let id: String; let measure: String; let target: Int }
    struct TitleVector: Decodable { let xp: Int; let title: String; let next: String?; let toGo: Int? }
    struct Scenario: Decodable {
        let name: String
        let playerIds: [String]
        let logs: [ScenarioTests.FixtureLog]
        let dares: [DareRow]
        let goatWeeks: [WeekRow]
        let leaders: [String]
        let players: [Expected]
    }
    struct DareRow: Decodable { let from: String, target: String, choreId: String, day: String }
    struct WeekRow: Decodable, Equatable { let week: String; let winners: [String]; let points: Int; let bonus: Bool }
    struct Expected: Decodable {
        let playerId: String
        let xp: Int
        let stats: [String: Int]
        let earned: [String]
        let weekly: [String: Int]
    }

    static let fixtures: Fixtures = {
        let url = EngineTests.repo.appendingPathComponent("native/fixtures/rewards-scenarios.json")
        return try! JSONDecoder().decode(Fixtures.self, from: Data(contentsOf: url))
    }()
    let cal = EngineTests.utc
    var now: Date { Date(timeIntervalSince1970: Self.fixtures.now / 1000) }

    func testTablesMatch() {
        let f = Self.fixtures
        XCTAssertEqual(Rewards.goatBonusChoreId, f.goatBonusChoreId)
        XCTAssertEqual(Rewards.titles.map(\.name), f.titles.map(\.name))
        XCTAssertEqual(Rewards.titles.map(\.minXp), f.titles.map(\.minXp))
        XCTAssertEqual(Rewards.badges.map(\.id), f.badges.map(\.id))
        XCTAssertEqual(Rewards.badges.map(\.measure.rawValue), f.badges.map(\.measure))
        XCTAssertEqual(Rewards.badges.map(\.target), f.badges.map(\.target))
        XCTAssertEqual(Rewards.titles.count, 25)
        XCTAssertEqual(Rewards.badges.count, 22)
        // Thresholds only ever climb, so every title can be held.
        XCTAssertEqual(Rewards.titles.map(\.minXp), Rewards.titles.map(\.minXp).sorted())
        XCTAssertEqual(Set(Rewards.titles.map(\.minXp)).count, 25)
    }

    func testTitles() {
        for v in Self.fixtures.titleVectors {
            XCTAssertEqual(Rewards.title(xp: v.xp).name, v.title, "xp \(v.xp)")
            let next = Rewards.nextTitle(xp: v.xp)
            XCTAssertEqual(next?.title.name, v.next, "xp \(v.xp)")
            XCTAssertEqual(next?.pointsToGo, v.toGo, "xp \(v.xp)")
        }
        XCTAssertEqual(Rewards.rankLine(xp: 0), "v1.0 · Beginner")
    }

    func testScenarios() {
        for s in Self.fixtures.scenarios {
            let logs = s.logs.map(\.log)
            let dares = s.dares.map { Dare(from: $0.from, target: $0.target, choreId: $0.choreId, day: $0.day) }
            let weeks = Rewards.goatWeeks(playerIds: s.playerIds, logs: logs, dares: dares, now: now, calendar: cal)
            XCTAssertEqual(weeks.map { WeekRow(week: $0.week, winners: $0.winners, points: $0.points, bonus: $0.bonus) }, s.goatWeeks, s.name)
            XCTAssertEqual(Rewards.leaders(playerIds: s.playerIds, logs: logs, dares: dares, now: now, calendar: cal), s.leaders, s.name)
            for e in s.players {
                let tag = "[\(s.name)] player \(e.playerId)"
                let xp = Engine.xp(playerId: e.playerId, logs: logs, calendar: cal)
                    + Engine.dareXp(playerId: e.playerId, dares: dares, logs: logs, today: Engine.dayKey(now, calendar: cal), calendar: cal)
                XCTAssertEqual(xp, e.xp, tag)
                XCTAssertEqual(Rewards.weeklyPoints(playerId: e.playerId, logs: logs, dares: dares, now: now, calendar: cal), e.weekly, tag)
                let st = Rewards.stats(playerId: e.playerId, xp: xp, weeks: weeks, logs: logs, dares: dares, now: now, calendar: cal)
                for m in [Badge.Measure.chores, .points, .goatWins, .bestWeek, .longestStreak, .earlyBird, .nightOwl, .mostInADay, .personalBests] {
                    XCTAssertEqual(st.value(m), e.stats[m.rawValue], "\(tag) \(m)")
                }
                XCTAssertEqual(Rewards.badgeStatus(st).filter(\.earned).map(\.badge.id), e.earned, tag)
            }
        }
    }

    /// This week's points in `weeklyPoints` are the leaderboard's.
    func testCurrentWeekMatchesLeaderboard() {
        for s in Self.fixtures.scenarios {
            let logs = s.logs.map(\.log)
            let dares = s.dares.map { Dare(from: $0.from, target: $0.target, choreId: $0.choreId, day: $0.day) }
            let week = Engine.dayKey(Engine.weekStart(now, calendar: cal), calendar: cal)
            for p in s.playerIds {
                XCTAssertEqual(Rewards.weeklyPoints(playerId: p, logs: logs, dares: dares, now: now, calendar: cal)[week] ?? 0,
                               Engine.weekPoints(playerId: p, logs: logs, dares: dares, now: now, calendar: cal), "[\(s.name)] \(p)")
            }
        }
    }

    /// The two dollar badges stayed behind.
    func testNoMoneyBadges() {
        XCTAssertFalse(Rewards.badges.contains { $0.detail.contains("$") || $0.name == "Money Maker" || $0.name == "Thousandaire" })
    }
}
