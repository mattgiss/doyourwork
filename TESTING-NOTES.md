# Testing notes

What's new in each build, written for the people testing it: what changed, where to find it,
and what to try. The same text goes in TestFlight's **What to Test**, the Play Console's
**release notes**, and the GitHub release for Android.

How to keep it:

- Every change people can see adds a few lines under **Next build**, in the same pull request.
  Fixes nobody would notice don't need a line.
- Plain words, no code names: what it does, where it is, what to try, and what to tell us.
- Keep **Next build** under 500 characters if it can be, so it fits the Play Console's limit
  in one piece. TestFlight takes up to 4,000.
- When a build goes out, rename **Next build** to its version and date, and start an empty
  **Next build** above it. `android/release.sh` uses **Next build** as its notes when it's
  given none.

## Next build

New: add your own chores. Under the chores in your list, tap "Add your own", say what you'll do and pick how long (5 to 25 minutes). It goes on your card, and only you see it. An admin still approves it when you send your card. Please try one, send your card, and tell us if anything about it was confusing.
