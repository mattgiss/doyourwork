import XCTest
@testable import DoYourWorkCore

final class PushTests: XCTestCase {
    let mom = Player(id: "1", name: "mom", isAdmin: true, plays: false)
    let riley = Player(id: "2", name: "riley")
    let dad = Player(id: "3", name: "dad", isAdmin: true)

    func testWhoApproves() {
        let members = [mom, riley, dad]
        XCTAssertTrue(Push.isApprover(me: nil, members: members), "a shared phone approves")
        XCTAssertTrue(Push.isApprover(me: "1", members: members))
        XCTAssertFalse(Push.isApprover(me: "2", members: members), "a kid's own phone doesn't")
        XCTAssertFalse(Push.isApprover(me: "9", members: members), "someone no longer in the family")
    }

    func testTagsAreHiddenAndPerFamily() {
        let keys = FamilyKeys.generate(), other = FamilyKeys.generate()
        let members = [mom, riley, dad]
        XCTAssertEqual(Push.tags(keys, me: nil, members: members), [Push.approversTag(keys)])
        XCTAssertEqual(Push.tags(keys, me: "2", members: members), [Push.playerTag(keys, "2")])
        XCTAssertEqual(Push.tags(keys, me: "3", members: members), [Push.approversTag(keys), Push.playerTag(keys, "3")],
                       "an admin who plays hears both")
        XCTAssertNotEqual(Push.approversTag(keys), Push.approversTag(other))
        XCTAssertFalse(Push.playerTag(keys, "2").contains("player"))
    }

    func testBadgeCountsWaitingChoresOnApproverPhonesOnly() {
        let logs = ["pending", "approved", "pending", "rejected"].enumerated().map { i, s in
            ChoreLog(id: "\(i)", playerId: "2", playerName: "riley", choreId: "c", choreName: "c", points: 5, minutes: 5, status: s, timestamp: Date())
        }
        XCTAssertEqual(Push.badgeCount(logs: logs, approver: true), 2)
        XCTAssertEqual(Push.badgeCount(logs: logs, approver: false), 0)
    }

    func testWords() {
        XCTAssertEqual(Push.submitted(player: "Riley", chores: ["Dishes"], waiting: 1),
                       PushMessage(kind: .submitted, title: "Riley sent Dishes", body: "Waiting for approval.", badge: 1))
        XCTAssertEqual(Push.submitted(player: "Riley", chores: ["Dishes", "Trash", "Feed the dog"], waiting: 4).body,
                       "Dishes, Trash and Feed the dog. Waiting for approval.")
        XCTAssertEqual(Push.submitted(player: "Riley", chores: ["Dishes", "Trash"], waiting: 2).title, "Riley sent 2 chores")
        XCTAssertNil(Push.decided(approved: [], points: 0, turnedDown: []))
        XCTAssertEqual(Push.decided(approved: ["Dishes", "Trash"], points: 18, turnedDown: [])?.title, "Approved! +18 points")
        XCTAssertEqual(Push.decided(approved: ["Dishes", "Trash"], points: 18, turnedDown: [])?.body, "Dishes and Trash")
        XCTAssertEqual(Push.decided(approved: [], points: 0, turnedDown: ["Trash"])?.title, "Not approved: Trash")
        XCTAssertEqual(Push.decided(approved: ["Dishes"], points: 8, turnedDown: ["Trash"])?.body, "Dishes. Not approved: Trash.")
    }

    func testSealedOnlyOpensForTheFamilyAndNotAsARecord() throws {
        let keys = FamilyKeys.generate()
        let m = Push.submitted(player: "Riley", chores: ["Dishes"], waiting: 3)
        let sealed = try Push.seal(m, keys)
        XCTAssertFalse(sealed.contains("Riley"))
        XCTAssertEqual(try Push.open(sealed, keys), m)
        XCTAssertThrowsError(try Push.open(sealed, FamilyKeys.generate()))
        XCTAssertThrowsError(try keys.open(sealed, kind: "log", rowId: "msg"), "a push can't pass for a record")
    }

    func testRelayDeliversToTheRightPhones() async throws {
        let server = MemoryRelay(), keys = FamilyKeys.generate()
        func phone() -> RelayClient { RelayClient(keys: keys, config: MemoryRelay.config, sessions: MemorySessionStore(), http: server) }
        let kid = phone(), shared = phone(), parent = phone()
        try await kid.createHousehold()
        for p in [shared, parent] {
            let (code, _) = try await kid.makeJoinCode()
            let ok = try await p.join(code)
            XCTAssertTrue(ok)
        }
        let members = [mom, riley, dad]
        try await kid.setPushToken(platform: "apns", token: "kid-token", sandbox: true, tags: Push.tags(keys, me: "2", members: members))
        try await shared.setPushToken(platform: "fcm", token: "shared-token", sandbox: false, tags: Push.tags(keys, me: nil, members: members))
        try await parent.setPushToken(platform: "apns", token: "parent-token", sandbox: true, tags: Push.tags(keys, me: "1", members: members))

        // The kid sends chores: both approving phones hear, the kid's own phone doesn't.
        try await kid.push(Push.submitted(player: "Riley", chores: ["Dishes"], waiting: 1), to: [Push.approversTag(keys)])
        // Mom approves on her phone: the kid hears; the shared phone gets the new count, not her own phone.
        try await parent.push(Push.decided(approved: ["Dishes"], points: 8, turnedDown: [])!, to: [Push.playerTag(keys, "2")])
        try await parent.push(PushMessage(kind: .badge, badge: 0), to: [Push.approversTag(keys)])
        let d = server.takeDeliveries()
        XCTAssertEqual(d.map(\.tokens), [["parent-token", "shared-token"], ["kid-token"], ["shared-token"]])
        XCTAssertEqual(d.map(\.alert), [true, true, false])
        XCTAssertEqual(try Push.open(d[1].sealed, keys).title, "Approved! +8 points")

        // A phone that stops (or is removed) gets nothing more.
        try await shared.setPushToken(platform: "fcm", token: nil, sandbox: false, tags: [])
        try await kid.removeDevice(userId: try await parent.userId())
        try await kid.push(Push.submitted(player: "Riley", chores: ["Trash"], waiting: 2), to: [Push.approversTag(keys)])
        XCTAssertEqual(server.takeDeliveries().map(\.tokens), [[]])
    }
}
