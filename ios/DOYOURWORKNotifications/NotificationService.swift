import UserNotifications
import DoYourWorkCore

/// Opens a push from another of the family's phones before it shows (docs/design/approval-push.md).
///
/// The server only ever passes on the words sealed with the family key ("m"), and a plain stand-in
/// that says nothing about the family. Here, on the phone, they're opened with the copy of the keys
/// the app keeps for this (`PushKeychain`), and the stand-in is replaced. If they can't be opened
/// (the phone left the family, say), the stand-in shows.
final class NotificationService: UNNotificationServiceExtension {
    private var handler: ((UNNotificationContent) -> Void)?
    private var content: UNMutableNotificationContent?

    override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        handler = contentHandler
        let c = (request.content.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
        content = c
        if let sealed = c.userInfo["m"] as? String, let keys = PushKeychain.load(), let m = try? Push.open(sealed, keys) {
            if let title = m.title { c.title = title }
            if let body = m.body { c.body = body }
            if let n = m.badge { c.badge = NSNumber(value: n) }
        }
        contentHandler(c)
    }

    /// Out of time: show the stand-in.
    override func serviceExtensionTimeWillExpire() {
        if let handler, let content { handler(content) }
    }
}
