# Approval notifications and the app icon count

Status: built for 1.9. Decided 2026-12-06: real push through Apple and Google, with the words
sealed by the family key, rather than phones checking in the background.

## What a family sees

- **A player sends chores in.** The phones that approve show "Riley sent Dishes" (or "Riley sent
  3 chores", with the names underneath). Within seconds, wherever the phones are.
- **An admin approves or turns chores down.** The player's own phone shows "Approved! +18 points"
  with the chores, or "Not approved: Trash". "Approve all" sends one notification, not one each.
- **The app icon** on a phone that approves shows how many chores are waiting. It goes down as
  they're approved, on every approving phone.
- A family on one phone sees none of this: push only starts once a phone is linked to another.

Which phones approve: a phone that isn't anyone's ("Shared phone"), and an admin's phone. A
player's own phone ("This is Riley's phone") hears about Riley's chores. An admin who also does
chores gets both.

## How it works

1. **Each linked phone registers.** It gets a push token from Apple (APNs) or Google (FCM) and
   calls `set_push_token` with it, plus its tags: HMACs under the family key of `push|approvers`
   and `push|player|<id>`, so the server can match them without knowing what they mean. It does
   this again when whose phone it is, or who's an admin, changes.
2. **The sending phone writes the words.** `Push.submitted` / `Push.decided` on each platform,
   word for word the same. It seals them like a record (AES-GCM under the family's enc key, bound
   to kind `push`, row `msg`, so a push can't pass for a record) and calls the `push` Edge
   Function with the sealed blob and the tags to send to.
3. **The server passes it on unopened.** The function calls `push_targets` as the sender, which
   checks the sender is in the family, keeps a count (120 a household an hour), and returns the
   other phones' tokens with a matching tag. It sends the blob to Apple or Google, and drops tokens
   they say are dead.
4. **The receiving phone opens it.**
   - iPhone: the alert arrives with a plain stand-in ("DOYOURWORK: Something new is waiting.") and
     `mutable-content`, so the notification service extension (DOYOURWORKNotifications) opens the
     blob with a copy of the family keys kept in the Keychain under the App Group
     (this-device-only), and replaces the stand-in. A count-only push is a background push that
     wakes the app to set the icon.
   - Android: a data message only. `PushService` opens it with the keys in the Keystore and posts
     the notification itself; launchers that show numbers take it from the notification.
5. The receiving app, if it's open, syncs at once so the screen matches.

## What the server holds, added to the relay's

| Table | Columns | What the server can see |
|---|---|---|
| `push_tokens` | household_id, user_id, platform, token, sandbox, tags, updated_at | Each device's push token and platform; tags it can't read |
| `push_sends` | household_id, sent_at (kept an hour) | How often a family sends pushes |

Apple and Google see a push's size and timing and the device it goes to, not its words. The app
icon count travels sealed too.

## Setting it up

- `supabase/doyourwork/002_push.sql` in the SQL Editor.
- `supabase/functions/push/index.ts` deployed as the `push` Edge Function, with its secrets
  (listed at the top of the file): an APNs key from the Apple developer account, and a Firebase
  service account.
- iOS: the Push Notifications capability on com.gyattchores.app (automatic signing adds it), and
  the new extension com.gyattchores.app.notifications.
- Android: a Firebase project with apps for com.doyourwork.app, com.gyattchores.app and
  com.gyattchores.app.debug, and their settings in ~/.android/doyourwork-firebase.properties
  (see android/app/build.gradle.kts). Builds without that file have push off.
