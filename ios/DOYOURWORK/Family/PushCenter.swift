import UIKit
import UserNotifications
import DoYourWorkCore

/// Notifications between the family's phones, and the number on the app icon
/// (docs/design/approval-push.md).
///
/// - A player sends chores in: the phones that approve hear "Riley sent Dishes".
/// - An admin approves or turns chores down: the player's own phone hears "Approved! +8 points",
///   and the other approving phones get the new count for their icon.
/// - The icon shows how many chores are waiting, on a phone that approves.
///
/// Only once this phone is linked to other phones. The words are sealed with the family key before
/// they leave; the server passes them on unopened, and the extension (DOYOURWORKNotifications)
/// opens them on the phone that gets them.
@MainActor
final class PushCenter: NSObject {
    static let shared = PushCenter()

    private weak var store: AppStore?
    /// This phone's token from Apple, once it has one.
    private var token: String?
    /// What was last sent to the server as this phone's token and tags, so it isn't sent again.
    private var uploaded: String?
    /// Approvals and turn-downs per player, sent together a moment after the last one.
    private var decisions: [String: (approved: [ChoreLog], turnedDown: [ChoreLog])] = [:]
    private var decisionTask: Task<Void, Never>?

    #if DEBUG
    private static let sandbox = true
    #else
    private static let sandbox = false
    #endif

    /// Called once the app has its store. Push stays off under UI tests (they use an in-memory relay).
    func start(_ store: AppStore) {
        self.store = store
        UNUserNotificationCenter.current().delegate = self
        linkChanged(store)
        updateBadge()
    }

    /// The phone linked, joined another family, or left. Asks Apple for a token once linked.
    func linkChanged(_ store: AppStore) {
        self.store = store
        uploaded = nil
        guard store.isLinked else { return }
        if !AppStore.uiTesting { UIApplication.shared.registerForRemoteNotifications() }
        ReminderScheduler.shared.askPermission(store)
        upload()
    }

    func gotToken(_ data: Data) {
        token = data.map { String(format: "%02x", $0) }.joined()
        upload()
    }

    /// Whose phone this is, or who's an admin, changed: what this phone hears may have too.
    func whoChanged() {
        upload()
        updateBadge()
    }

    /// Sends this phone's token and tags to the server, if they changed.
    private func upload() {
        guard let store, let relay = store.relay, let token else { return }
        let tags = Push.tags(relay.keys, me: store.me, members: store.members)
        let key = "\(token)|\(tags)"
        guard key != uploaded else { return }
        uploaded = key
        Task {
            do { try await relay.setPushToken(platform: "apns", token: token, sandbox: Self.sandbox, tags: tags) }
            catch { if uploaded == key { uploaded = nil } }  // Tried again next time something changes.
        }
    }

    // MARK: Sending

    /// A player sent chores in: tell the phones that approve.
    func submitted(_ player: Player, _ logs: [ChoreLog]) {
        guard let store, let relay = store.relay, !logs.isEmpty else { return }
        let m = Push.submitted(player: store.shownName(player), chores: logs.map(\.choreName),
                               waiting: Push.badgeCount(logs: store.logs, approver: true))
        Task { try? await relay.push(m, to: [Push.approversTag(relay.keys)], thread: player.id) }
    }

    /// An admin approved or turned down a chore. Gathered for a moment, so "Approve all" sends one.
    func decided(_ log: ChoreLog, _ status: String) {
        guard store?.relay != nil, status == Status.approved || status == Status.rejected else { return }
        var d = decisions[log.playerId] ?? ([], [])
        if status == Status.approved { d.approved.append(log) } else { d.turnedDown.append(log) }
        decisions[log.playerId] = d
        decisionTask?.cancel()
        decisionTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            sendDecisions()
        }
    }

    private func sendDecisions() {
        let batch = decisions
        decisions = [:]
        guard let store, let relay = store.relay else { return }
        let keys = relay.keys
        var messages: [(PushMessage, [String], String?)] = []
        for (playerId, d) in batch {
            if let m = Push.decided(approved: d.approved.map(\.choreName), points: d.approved.reduce(0) { $0 + $1.points },
                                    turnedDown: d.turnedDown.map(\.choreName)) {
                messages.append((m, [Push.playerTag(keys, playerId)], playerId))
            }
        }
        // The other approving phones' icons catch up.
        messages.append((PushMessage(kind: .badge, badge: Push.badgeCount(logs: store.logs, approver: true)), [Push.approversTag(keys)], nil))
        Task { for (m, tags, thread) in messages { try? await relay.push(m, to: tags, thread: thread) } }
    }

    // MARK: Receiving

    /// The app icon's number: chores waiting for an admin, on a phone that approves.
    func updateBadge() {
        guard let store, !AppStore.uiTesting else { return }
        let n = Push.badgeCount(logs: store.logs, approver: Push.isApprover(me: store.me, members: store.members))
        UNUserNotificationCenter.current().setBadgeCount(n)
    }

    /// A push came while the app was running or in the background: catch up with the server.
    func received(_ sealed: String?) {
        guard let store else { return }
        if let sealed, let keys = store.relay?.keys, let m = try? Push.open(sealed, keys), let n = m.badge,
           Push.isApprover(me: store.me, members: store.members) {
            UNUserNotificationCenter.current().setBadgeCount(n)
        }
        store.requestSync()
    }
}

extension PushCenter: UNUserNotificationCenterDelegate {
    /// With the app open, a push from another phone still shows, and the screen catches up.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        guard let sealed = notification.request.content.userInfo["m"] as? String else { return [.banner, .list, .sound] }
        await MainActor.run { PushCenter.shared.received(sealed) }
        return [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let sealed = response.notification.request.content.userInfo["m"] as? String else { return }
        await MainActor.run { PushCenter.shared.received(sealed) }
    }
}

/// Apple's callbacks for push: the token, and pushes that arrive in the background.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in PushCenter.shared.gotToken(deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {}

    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        let sealed = userInfo["m"] as? String
        MainActor.assumeIsolated { PushCenter.shared.received(sealed) }
        // Give the sync a few seconds to land before iOS puts the app back to sleep.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { completionHandler(.newData) }
    }
}
