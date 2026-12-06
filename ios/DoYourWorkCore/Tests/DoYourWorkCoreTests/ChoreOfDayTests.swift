import XCTest
@testable import DoYourWorkCore

/// The chore of the day. Same test vectors as Android's `ChoreOfDayTest`.
final class ChoreOfDayTests: XCTestCase {
    var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    /// 2 December 2026 is a Wednesday.
    func day(_ d: Int, hour: Int = 10, month: Int = 12) -> Date { cal.date(from: DateComponents(year: 2026, month: month, day: d, hour: hour))! }
    func chore(_ id: String, weekdays: [Int]? = nil, every: Int? = nil, pts: Int = 10) -> Chore {
        Chore(id: id, name: id, cat: "other", pts: pts, tiers: [4, 6, 8], tierDays: [0, 3, 7], weekdays: weekdays, everyDays: every)
    }
    func log(_ choreId: String, _ t: Date, _ status: String = Status.approved, player: String = "1") -> ChoreLog {
        ChoreLog(playerId: player, playerName: "p", choreId: choreId, choreName: choreId, points: 10, minutes: 4, status: status, timestamp: t)
    }
    func pick(_ pool: [Chore], _ on: Date, _ logs: [ChoreLog]) -> String? {
        Engine.choreOfTheDay(pool: pool, on: on, logs: logs, calendar: cal)
    }

    /// No schedules, so every chore is a candidate: c and d never done, then b (3 days), e (1), a (0).
    /// The shortlist is c, d, b; fnv1a of the day picks 2 on the 2nd, 1 on the 3rd, 0 on the 6th.
    let plain = ["a", "b", "c", "d", "e"]
    var plainLogs: [ChoreLog] {
        [log("a", day(1)), log("b", day(28, month: 11)), log("e", day(30, month: 11), player: "2")]
    }

    func testPicksFromTheLongestLeftByTheDay() {
        let pool = plain.map { chore($0) }
        XCTAssertEqual(pick(pool, day(2), plainLogs), "b")
        XCTAssertEqual(pick(pool, day(3), plainLogs), "d")
        XCTAssertEqual(pick(pool, day(6), plainLogs), "c")
    }

    func testDeterministic() {
        let pool = plain.map { chore($0) }
        // Any time of day, any order of chores or logs: the same pick.
        XCTAssertEqual(pick(pool, day(2, hour: 0), plainLogs), "b")
        XCTAssertEqual(pick(pool, day(2, hour: 23), plainLogs), "b")
        XCTAssertEqual(pick(pool.reversed(), day(2), plainLogs.reversed()), "b")
        XCTAssertEqual(pick(pool, day(2), plainLogs), pick(pool, day(2), plainLogs))
    }

    func testStableDuringTheDayAfterSomeoneDoesIt() {
        let pool = plain.map { chore($0) }
        // Someone does it (and something else) that morning; a parent approves it: still the same pick.
        let later = plainLogs + [log("b", day(2, hour: 9), Status.pending, player: "2"), log("c", day(2, hour: 9))]
        XCTAssertEqual(pick(pool, day(2, hour: 18), later), "b")
        // A turned-down try never counts as done.
        XCTAssertEqual(pick(pool, day(2), plainLogs + [log("c", day(1), Status.rejected)]), "b")
        // The next day those count: b and c were just done, so the shortlist is d, e, a.
        XCTAssertEqual(pick(pool, day(3), later), "e")
    }

    func testDueChoresComeFirst() {
        let pool = [chore("a"), chore("b"), chore("sheets", every: 2), chore("plants", weekdays: [4]), chore("trash", every: 3)]
        let logs = [log("sheets", day(30, month: 11)), log("trash", day(1))]
        // Wednesday 2nd: plants (never done) and sheets are due; a and b, never done, aren't.
        XCTAssertEqual(pick(pool, day(2), logs), "plants")
        // Thursday 3rd: only sheets is due.
        XCTAssertEqual(pick(pool, day(3), logs), "sheets")
        // Sheets done on the 2nd: nothing's due on the 3rd, so it's every chore again: a, b, plants.
        XCTAssertEqual(pick(pool, day(3), logs + [log("sheets", day(2, hour: 9), Status.pending)]), "b")
    }

    func testEmptyAndOne() {
        XCTAssertNil(pick([], day(2), []))
        XCTAssertNil(pick([], day(2), plainLogs))
        XCTAssertEqual(pick([chore("solo")], day(2), []), "solo")
        XCTAssertEqual(pick([chore("solo")], day(3), [log("solo", day(2, hour: 9))]), "solo")
    }

    func testTopOfThePickerAndDoublePoints() {
        let pool = ["a", "b", "c"].map { Engine.enrich(chore($0), days: 0) }
        XCTAssertEqual(Engine.choreOfDayFirst(Engine.dueFirst(pool, due: ["b"]), choreOfDay: "c").map(\.id), ["c", "b", "a"])
        XCTAssertEqual(Engine.choreOfDayFirst(pool, choreOfDay: nil).map(\.id), ["a", "b", "c"])
        XCTAssertEqual(Engine.choreOfDayFirst(pool, choreOfDay: "gone").map(\.id), ["a", "b", "c"])
        XCTAssertEqual(Engine.logPoints(chore("a", pts: 15), choreOfDay: true), 30)
        XCTAssertEqual(Engine.logPoints(chore("a", pts: 15), choreOfDay: false), 15)
    }

    // MARK: The flag on a log

    func testFlagIsKeptLocallyAndInBackupsOnlyWhenTrue() throws {
        var starred = log("a", day(2)); starred.choreOfDay = true
        let saved = try JSONEncoder().encode([starred, log("b", day(2))])
        XCTAssertEqual(try JSONDecoder().decode([ChoreLog].self, from: saved).map(\.choreOfDay), [true, false])
        // Saves from before it read as not starred.
        let old = Data(#"[{"id":"x","playerId":"1","playerName":"p","choreId":"a","choreName":"a","points":8,"status":"approved","timestamp":0}]"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode([ChoreLog].self, from: old).first?.choreOfDay, false)

        let b = Backup(members: [Player(id: "1", name: "p")], codes: [:], chores: [chore("a"), chore("b")], choreAdded: [:], memberJoined: [:],
                       nextPlayerId: 2, logs: [starred, log("b", day(2))], dares: [], source: "ios-public", appVersion: "1.8", now: day(2), id: "B")
        let text = String(decoding: try b.data(), as: UTF8.self)
        XCTAssertEqual(text.components(separatedBy: "choreOfDay").count - 1, 1, "written only for the starred log")
        XCTAssertEqual(try Backup.read(b.data()).choreLogs.map(\.choreOfDay), [true, false])
    }

    func testFlagTravelsThroughTheRelay() async throws {
        let server = MemoryRelay(), keys = FamilyKeys.generate()
        let a = RelayClient(keys: keys, config: MemoryRelay.config, sessions: MemorySessionStore(), http: server)
        try await a.createHousehold()
        let (code, _) = try await a.makeJoinCode()
        let scanned = try JoinCode(scanned: code.text)
        let b = RelayClient(keys: scanned.keys, config: MemoryRelay.config, sessions: MemorySessionStore(), http: server)
        _ = try await b.join(scanned)

        var starred = log("a", day(2)); starred.choreOfDay = true
        _ = try await LogSync.run(api: a, local: [starred, log("b", day(2))])
        let onB = try await LogSync.run(api: b, local: [])
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: onB.map { ($0.choreId, $0.choreOfDay) }), ["a": true, "b": false])
    }
}
