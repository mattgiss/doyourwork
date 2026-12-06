#if canImport(Security)
import Foundation
import Security

/// A copy of the family's keys where the notification service extension can read them, to open a
/// push before it shows (docs/design/approval-push.md). It's in the Keychain under the App Group,
/// which the app and its extensions share, and like the app's own copy it's this-device-only, so
/// it never spreads through iCloud Keychain or into a backup.
public enum PushKeychain {
    public static let accessGroup = "group.com.gyattchores.app"
    private static let service = "com.doyourwork.push"

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: account, kSecAttrAccessGroup as String: accessGroup]
    }

    public static func save(_ keys: FamilyKeys, account: String = "keys") {
        let q = query(account), data = keys.household + keys.familyKey
        let attrs: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        if SecItemUpdate(q as CFDictionary, attrs as CFDictionary) == errSecItemNotFound {
            SecItemAdd(q.merging(attrs) { _, new in new } as CFDictionary, nil)
        }
    }

    public static func load(account: String = "keys") -> FamilyKeys? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let raw = out as? Data, raw.count == 48 else { return nil }
        return try? FamilyKeys(household: raw.prefix(16), familyKey: raw.suffix(32))
    }

    public static func clear(account: String = "keys") { SecItemDelete(query(account) as CFDictionary) }
}
#endif
