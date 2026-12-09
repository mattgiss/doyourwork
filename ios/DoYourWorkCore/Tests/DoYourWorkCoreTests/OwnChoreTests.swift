import XCTest
@testable import DoYourWorkCore

/// A chore a player adds for themself. The same cases as Android's OwnChoreTest.
final class OwnChoreTests: XCTestCase {
    func testFamilyChoresAreForEveryoneAndOwnChoresForTheirOwner() {
        let shared = ChoreIntake.make(name: "dishes", minutes: 10)
        var own = ChoreIntake.make(name: "piano practice", minutes: 20)
        own.owner = "p1"
        XCTAssertTrue(shared.isFor("p1")); XCTAssertTrue(shared.isFor("p2"))
        XCTAssertTrue(own.isFor("p1")); XCTAssertFalse(own.isFor("p2"))
    }

    func testAnOwnerSurvivesSavingAndAnOlderChoreHasNone() throws {
        var own = ChoreIntake.make(name: "piano practice", minutes: 20)
        own.owner = "p1"
        XCTAssertEqual(try JSONDecoder().decode(Chore.self, from: JSONEncoder().encode(own)), own)
        let older = #"{"id":"dishes","name":"dishes","cat":"kitchen","pts":25,"tiers":[10,15,20],"tierDays":[0,3,7]}"#
        XCTAssertNil(try JSONDecoder().decode(Chore.self, from: Data(older.utf8)).owner)
    }

    func testReadsTheOwnerAsAndroidWritesIt() throws {
        // Android saves with every field, so a family chore arrives with "owner": null.
        let fromAndroid = #"{"id":"dishes","name":"dishes","cat":"kitchen","pts":25,"tiers":[10,15,20],"tierDays":[0,3,7],"weekdays":null,"everyDays":null,"owner":null}"#
        XCTAssertNil(try JSONDecoder().decode(Chore.self, from: Data(fromAndroid.utf8)).owner)
        let own = #"{"id":"piano-practice","name":"piano practice","cat":"other","pts":50,"tiers":[20,25,25],"tierDays":[0,3,7],"owner":"p1"}"#
        XCTAssertEqual(try JSONDecoder().decode(Chore.self, from: Data(own.utf8)).owner, "p1")
    }
}
