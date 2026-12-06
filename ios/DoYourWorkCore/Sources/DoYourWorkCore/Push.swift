import Foundation

/// Notifications between a family's phones (docs/design/approval-push.md). Android's `Push.kt` is
/// the same.
///
/// The phone where something happens writes the words here, seals them with the family key, and
/// the server passes the sealed blob to Apple or Google unopened. The phones that get it open it
/// with the same key: on iPhone in the notification service extension, on Android in the app.
public struct PushMessage: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// Chores sent for approval: to the phones that approve.
        case submitted
        /// Chores approved or turned down: to the player's own phone.
        case decided
        /// Nothing to show, just a new count for the app icon: to the phones that approve.
        case badge
    }

    public var v = 1
    public var kind: Kind
    public var title: String?
    public var body: String?
    /// The number for the app icon, or nil to leave it.
    public var badge: Int?

    public init(kind: Kind, title: String? = nil, body: String? = nil, badge: Int? = nil) {
        self.kind = kind; self.title = title; self.body = body; self.badge = badge
    }

    /// Whether the phone shows it, rather than only taking the count.
    public var isAlert: Bool { kind != .badge }
}

public enum Push {
    /// How a sealed push is bound, so it can't be passed off as a record (or the other way round).
    static let sealKind = "push", sealRow = "msg"

    /// The phones a push goes to, as tags the server can match but not read.
    public static func approversTag(_ keys: FamilyKeys) -> String { keys.stateRowId("push|approvers") }
    public static func playerTag(_ keys: FamilyKeys, _ playerId: String) -> String { keys.stateRowId("push|player|\(playerId)") }

    /// Who a phone is for. A phone that isn't anyone's (a shared one), or an admin's, approves; a
    /// player's own phone hears about their chores. An admin who plays gets both.
    public static func isApprover(me: String?, members: [Player]) -> Bool {
        guard let me else { return true }
        return members.first { $0.id == me }?.isAdmin ?? false
    }

    public static func tags(_ keys: FamilyKeys, me: String?, members: [Player]) -> [String] {
        var out: [String] = []
        if isApprover(me: me, members: members) { out.append(approversTag(keys)) }
        if let me { out.append(playerTag(keys, me)) }
        return out
    }

    /// The number on the app icon: chores waiting for an admin, on a phone that approves; none on a
    /// player's own phone.
    public static func badgeCount(logs: [ChoreLog], approver: Bool) -> Int {
        approver ? logs.filter { $0.status == Status.pending }.count : 0
    }

    public static func seal(_ m: PushMessage, _ keys: FamilyKeys) throws -> String {
        try keys.seal(try JSONEncoder().encode(m), kind: sealKind, rowId: sealRow)
    }

    public static func open(_ sealed: String, _ keys: FamilyKeys) throws -> PushMessage {
        try JSONDecoder().decode(PushMessage.self, from: try keys.open(sealed, kind: sealKind, rowId: sealRow))
    }

    // MARK: What they say

    /// "Riley sent Dishes" / "Riley sent 3 chores", to the phones that approve.
    public static func submitted(player: String, chores: [String], waiting: Int) -> PushMessage {
        let title = chores.count == 1 ? "\(player) sent \(chores[0])" : "\(player) sent \(chores.count) chores"
        let body = chores.count == 1 ? "Waiting for approval." : "\(list(chores)). Waiting for approval."
        return PushMessage(kind: .submitted, title: title, body: body, badge: waiting)
    }

    /// To the player's own phone, once an admin has gone through some of their chores.
    public static func decided(approved: [String], points: Int, turnedDown: [String]) -> PushMessage? {
        switch (approved.isEmpty, turnedDown.isEmpty) {
        case (true, true): return nil
        case (false, true):
            return PushMessage(kind: .decided, title: "Approved! +\(points) points", body: list(approved))
        case (true, false):
            return PushMessage(kind: .decided, title: "Not approved: \(list(turnedDown))", body: "You can do it again today.")
        case (false, false):
            return PushMessage(kind: .decided, title: "Approved! +\(points) points",
                               body: "\(list(approved)). Not approved: \(list(turnedDown)).")
        }
    }

    /// "Dishes", "Dishes and Trash", "Dishes, Trash and Feed the dog".
    static func list(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        default: return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        }
    }
}
