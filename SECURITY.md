# Security

## Architecture & threat model

DOYOURWORK is a **local-first client-side app** with an **optional** cloud sync layer:

- The source of truth is the browser's `localStorage` (web) or `UserDefaults` (iOS app), on the device.
- The native apps share a family between phones only through an end-to-end encrypted relay; the server can't read chores.
- The app is served as static files from GitHub Pages.

### The old Supabase sync

The old Supabase project the web app and the first native builds synced with was deleted on 9 Dec 2026. The phones now sync only through the encrypted relay (see [docs/design/encrypted-relay-join.md](docs/design/encrypted-relay-join.md)).

## The admin PIN is not a security boundary

The parent ("admin") code gates the approve/reject screen. The app does not store the code itself, only a hash of it (the `ADMIN_CODE_HASH` constant in `index.html`). It is a **convenience lock to keep kids from approving their own chores**, not real security:

- The hash is in the client source, visible to anyone who views source. It is a 32-bit FNV-1a hash, so a short code can be recovered from it by trying every possibility, in well under a second. Hashing keeps the code out of casual view and nothing more.
- It protects only the local approval UI; it guards no sensitive data and authorizes no server action.
- Never write the code itself in this repository: not in source, docs, review notes, commit messages or pull requests. Codes used before November 2026 appeared in plain text in older files and remain in the git history, so treat any earlier code as public.

Treat it accordingly. If you fork this app, change the code ([how](docs/governance/break-glass-and-recovery.md#56-reset-the-admin-pin)), but don't rely on it to protect anything that actually matters.

## Data & privacy

- Chore data is always kept on the device; clearing browser storage erases the local copy.
- With sync enabled, the same chore logs (player name, chore name, points, status, timestamp) are also stored in your Supabase project. Only non-sensitive chore data is stored — no accounts, email, analytics, or third-party tracking.
- With sync disabled (or the backend unavailable), data stays local to each device.

## If you want stronger guarantees

This app is intentionally simple. If you adapt it for a context that needs real authentication or shared/synced data, you'd need to add a backend and move trust decisions server-side. At that point, standard practices apply: real auth, server-side authorization, secrets kept out of the client, and (for children's data) COPPA-style consent and retention policies.

## Reporting an issue

This is a small family project. If you find a security problem, please open an issue in the repository describing it. There is no formal disclosure program.
