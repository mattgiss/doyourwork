import XCTest
@testable import DoYourWorkCore

/// Chores that repeat on set days or every few days. Kept in step with Android's `ScheduleTest`.
final class ScheduleTests: XCTestCase {
    var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    /// 2 December 2026 is a Wednesday.
    func day(_ d: Int, hour: Int = 10) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: hour))! }
    func chore(_ id: String, weekdays: [Int]? = nil, every: Int? = nil) -> Chore {
        Chore(id: id, name: id, cat: "other", pts: 10, tiers: [4, 6, 8], tierDays: [0, 3, 7], weekdays: weekdays, everyDays: every)
    }
    func log(_ choreId: String, _ t: Date, _ status: String = Status.approved, player: String = "1") -> ChoreLog {
        ChoreLog(playerId: player, playerName: "p", choreId: choreId, choreName: choreId, points: 10, minutes: 4, status: status, timestamp: t)
    }

    func testWeekdays() {
        let plants = chore("plants", weekdays: [4]) // Wednesday
        XCTAssertTrue(Engine.isDue(plants, on: day(2), logs: [], calendar: cal))
        XCTAssertFalse(Engine.isDue(plants, on: day(3), logs: [], calendar: cal))
        XCTAssertTrue(Engine.isDue(plants, on: day(9), logs: [], calendar: cal))
        // Done today by anyone: no longer due. A turned-down try doesn't count.
        XCTAssertFalse(Engine.isDue(plants, on: day(2, hour: 18), logs: [log("plants", day(2, hour: 9), player: "2")], calendar: cal))
        XCTAssertTrue(Engine.isDue(plants, on: day(2, hour: 18), logs: [log("plants", day(2, hour: 9), Status.rejected)], calendar: cal))
        XCTAssertFalse(Engine.isDue(plants, on: day(2), logs: [log("plants", day(2, hour: 9), Status.pending)], calendar: cal))
    }

    func testEveryFewDays() {
        let sheets = chore("sheets", every: 3)
        XCTAssertTrue(Engine.isDue(sheets, on: day(2), logs: [], calendar: cal), "never done is due")
        let done = [log("sheets", day(2, hour: 20))]
        XCTAssertFalse(Engine.isDue(sheets, on: day(3), logs: done, calendar: cal))
        XCTAssertFalse(Engine.isDue(sheets, on: day(4), logs: done, calendar: cal))
        XCTAssertTrue(Engine.isDue(sheets, on: day(5, hour: 0), logs: done, calendar: cal))
        XCTAssertTrue(Engine.isDue(sheets, on: day(8), logs: done, calendar: cal), "stays due until it's done")
        // A log after the day asked about doesn't count for it.
        XCTAssertTrue(Engine.isDue(sheets, on: day(1), logs: done, calendar: cal))
    }

    func testNoSchedule() {
        XCTAssertFalse(Engine.isDue(chore("dishes"), on: day(2), logs: [], calendar: cal))
        XCTAssertFalse(chore("dishes").hasSchedule)
        XCTAssertFalse(chore("x", weekdays: [], every: 0).hasSchedule)
        XCTAssertTrue(chore("x", every: 2).hasSchedule)
    }

    func testTomorrowLeavesOutToday() {
        let pool = [chore("plants", weekdays: [5]), chore("sheets", every: 2), chore("trash", every: 3), chore("dishes")]
        let logs = [log("trash", day(1, hour: 9))]
        // Wednesday 2nd: sheets is due today (never done); trash comes round on the 4th.
        XCTAssertEqual(Engine.dueIds(pool: pool, on: day(2), logs: logs, calendar: cal), ["sheets"])
        XCTAssertEqual(Engine.dueTomorrow(pool: pool, logs: logs, now: day(2), calendar: cal).map(\.id), ["plants"])
        XCTAssertEqual(Engine.dueTomorrow(pool: pool, logs: logs, now: day(3), calendar: cal).map(\.id), ["trash"])
    }

    func testDueFirstAndSuggest() {
        let pool = [chore("a"), chore("b"), chore("c", every: 2)].map { Engine.enrich($0, days: 0) }
        XCTAssertEqual(Engine.dueFirst(pool, due: ["c"]).map(\.id), ["c", "a", "b"])
        XCTAssertEqual(Engine.suggestFill(pickedIds: [], pool: pool, cap: 8, due: ["c"]), ["c", "a"])
    }

    func testScheduleText() {
        XCTAssertEqual(Engine.scheduleText(chore("x", weekdays: [4])), "Every Wednesday")
        XCTAssertEqual(Engine.scheduleText(chore("x", weekdays: [5, 2])), "Mondays and Thursdays")
        XCTAssertEqual(Engine.scheduleText(chore("x", weekdays: [2, 4, 6])), "Mondays, Wednesdays and Fridays")
        XCTAssertEqual(Engine.scheduleText(chore("x", weekdays: Array(1...7))), "Every day")
        XCTAssertEqual(Engine.scheduleText(chore("x", every: 1)), "Every day")
        XCTAssertEqual(Engine.scheduleText(chore("x", every: 7)), "Every week")
        XCTAssertEqual(Engine.scheduleText(chore("x", every: 3)), "Every 3 days")
        XCTAssertNil(Engine.scheduleText(chore("x")))
    }

    func testOldSavesAndRoundTrip() throws {
        let old = #"{"id":"a","name":"a","cat":"other","pts":5,"tiers":[1,2,2],"tierDays":[0,3,7]}"#
        let c = try JSONDecoder().decode(Chore.self, from: Data(old.utf8))
        XCTAssertNil(c.weekdays); XCTAssertNil(c.everyDays)
        XCTAssertFalse(String(data: try JSONEncoder().encode(c), encoding: .utf8)!.contains("weekdays"))
        let s = chore("p", weekdays: [4])
        XCTAssertEqual(try JSONDecoder().decode(Chore.self, from: JSONEncoder().encode(s)), s)
        // Android writes the missing ones as null.
        let android = #"{"id":"a","name":"a","cat":"other","pts":5,"tiers":[1,2,2],"tierDays":[0,3,7],"weekdays":null,"everyDays":3}"#
        XCTAssertEqual(try JSONDecoder().decode(Chore.self, from: Data(android.utf8)).everyDays, 3)
    }
}

/// Schedules said in plain words when chores are typed or spoken. Kept in step with Android's `ScheduleTest`.
final class SpokenScheduleTests: XCTestCase {
    private func found(_ text: String) -> [String] {
        ChoreIntake.parse(text).map { c in
            [c.name, c.weekdays.map { "days \($0.map(String.init).joined(separator: "/"))" }, c.everyDays.map { "every \($0)" }]
                .compactMap { $0 }.joined(separator: " | ")
        }
    }

    func testSetDays() {
        XCTAssertEqual(found("water the plants every Wednesday"), ["water the plants | days 4"])
        XCTAssertEqual(found("on Mondays and Thursdays take out the trash"), ["take out the trash | days 2/5"])
        XCTAssertEqual(found("mow the lawn on weekends 25 minutes"), ["mow the lawn | days 1/7"])
        XCTAssertEqual(found("vacuum every mon & fri"), ["vacuum | days 2/6"])
        XCTAssertEqual(found("pack lunches weekdays"), ["pack lunches | days 2/3/4/5/6"])
    }

    func testIntervals() {
        XCTAssertEqual(found("change the sheets every 2 weeks"), ["change the sheets | every 14"])
        XCTAssertEqual(found("wipe the fridge every three days"), ["wipe the fridge | every 3"])
        XCTAssertEqual(found("feed the dog every morning"), ["feed the dog | every 1"])
        XCTAssertEqual(found("clean the bathroom weekly"), ["clean the bathroom | every 7"])
        XCTAssertEqual(found("dust every other day"), ["dust | every 2"])
        XCTAssertEqual(found("clean the oven once a month"), ["clean the oven | every 30"])
    }

    func testNothingSaid() {
        XCTAssertEqual(found("tidy the sun room, dishes"), ["tidy the sun room", "dishes"])
        XCTAssertEqual(found("We need to do the dishes and take out the trash every week"),
                       ["do the dishes", "take out the trash | every 7"])
        // Minutes and a schedule together, in either order.
        let c = ChoreIntake.parse("walk the dog for 15 minutes every day").first
        XCTAssertEqual(c?.name, "walk the dog"); XCTAssertEqual(c?.tiers.first, 15); XCTAssertEqual(c?.everyDays, 1)
    }
}
