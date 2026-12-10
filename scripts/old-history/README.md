# Bringing the first app's chores into DOYOURWORK

The first version of the app (Dec 2025 to Apr 2026) kept chores in its own tables in the old
Supabase project (`players`, `chores`, `chore_completions`). Later versions used `simple_logs`
instead and never read those tables, so the kids' first five months of chores never counted.

Points aren't stored anywhere as a total: each phone works out XP from its chore log
(`Engine.xp` plus dare points). So the fix is to add the missing chores to the family's log, not to
change a number in a database. Since the family moved to the encrypted relay (17 Nov 2026), the
server can't read or write the log either; it has to come in through a phone.

## What was found (9 Dec 2026, read-only)

| Kid | XP from `simple_logs` (4 Jun to 17 Nov 2026) | First app's approved chores, not counted |
|---|---|---|
| bekindhearted | 4,462 | 117 (as BeKindHearted) |
| megadinolava | 3,716 | 106 (as Dino_Nerd) |

- 24 rows in `simple_logs` from 4 Jun 2026 carry the first app's points (250 to 750 a chore;
  today's chores are worth 6 to 25). They're left as they are, so nobody loses points.
- Rows the app skips as duplicates in `simple_logs` are real sync duplicates (same chore, same second).
- Chores logged after 17 Nov live only on the phones, so the totals there will be these plus those.

## The fix

`make-backup.py` turns every approved completion into an approved log in a DOYOURWORK backup file,
using today's points for the same chore (old points / 25 where there's no match; table in the
script). Every log's chore id starts with `v1-`, and the backup has no chores, so nothing is added
to the family's chore list. The backup id is fixed, so the family can only restore it once.

Checked with `Backup.mergePlan` and `Engine` from DoYourWorkCore against the old data: no new
members, no new chores, 223 new logs, and a second restore adds nothing.

| Kid | Before | After |
|---|---|---|
| bekindhearted | 4,462 (v2.8) | 6,099 (v3.2) |
| megadinolava | 3,716 (v2.6) | 5,121 (v3.0) |

To apply it: on the parent's phone, which is linked to the family, Admin → Device → Backup → "Restore from a backup…",
pick the file, check the preview says it adds 223 chores and no new players, then confirm. It
syncs to the other phones.

The export of the old tables and the backup file are kept off the repo (they hold the kids' chore
history), in `~/Projects/doyourwork-old-supabase-export-2026-12-09/`.

## The GOAT bonuses

The first app also paid a 500-point bonus for beating the week's leader, kept in its `bonuses`
table rather than with the chores. `make-bonus-backup.py` makes a second backup with those 7 bonuses
at 20 points each (500 / 25), on the day each was awarded: bekindhearted 6,099 → 6,181,
megadinolava 5,121 → 5,183. The first app's other tables carry no points (achievements, levels,
error logs of wrong passwords, two bids never completed); `player_stats` is a cache that drifted
from the chore list, which is the record used here.
