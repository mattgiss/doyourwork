#!/usr/bin/env python3
"""Named cases for ranks, GOAT of the week and badges (Rewards.swift / Rewards.kt).

These rules were written for the native apps, so there's no web engine to lift answers from. This
script is a third, independent implementation: it builds the scenarios and works out the answers
itself, and both apps' tests must agree with it.

    python3 native/tools/rewards-scenarios.py

Writes native/fixtures/rewards-scenarios.json. Times are UTC; the tests use a UTC calendar.
"""
import json
from datetime import datetime, timedelta, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
UTC = timezone.utc
NOW = datetime(2026, 11, 11, 15, 30, tzinfo=UTC)  # a Wednesday; this week started Mon 9 Nov
BONUS = "v1-beat-the-goat"

TITLES = [("Beginner", 0), ("Getting Started", 400), ("Chore Learner", 600), ("Helper", 800), ("Hard Worker", 1200),
          ("Dedicated", 1600), ("Committed", 2000), ("Reliable", 2200), ("Dependable", 2400), ("Expert Helper", 2600),
          ("Pro", 2800), ("Advanced", 3000), ("Elite", 3200), ("Master", 3400), ("Veteran", 4000),
          ("Champion", 4400), ("Hero", 4800), ("All-Star", 5200), ("Super Star", 5600), ("Legend", 6000),
          ("Mythic", 7000), ("Epic", 8000), ("Immortal", 9000), ("Divine", 10000), ("Ultimate", 12000)]

BADGES = [("first-steps", "chores", 1), ("getting-started", "chores", 10), ("chore-champion", "chores", 50),
          ("hundred-club", "chores", 100), ("chore-master", "chores", 250), ("chore-legend", "chores", 500),
          ("point-starter", "points", 40), ("point-collector", "points", 200), ("point-master", "points", 400),
          ("point-legend", "points", 1000), ("first-goat", "goatWins", 1), ("goat-dynasty", "goatWins", 3),
          ("goat-domination", "goatWins", 5), ("high-roller", "bestWeek", 200), ("daily-dedication", "longestStreak", 3),
          ("weekly-warrior", "longestStreak", 7), ("unstoppable", "longestStreak", 14), ("legendary", "longestStreak", 30),
          ("early-bird", "earlyBird", 5), ("night-owl", "nightOwl", 5), ("speed-demon", "mostInADay", 5),
          ("overachiever", "personalBests", 3)]

# ── The rules, written out again ─────────────────────────────────────────────

def ms(dt): return int(dt.timestamp() * 1000)
def dt(ms_): return datetime.fromtimestamp(ms_ / 1000, UTC)
def day_of(ms_): return dt(ms_).date()
def week_start(d): return d - timedelta(days=d.weekday())
def js_round(x): return int((x + 0.5) // 1)

def once_per_day(pid, logs):
    seen, out = set(), []
    for l in sorted(logs, key=lambda l: -l["timestamp"]):  # stable: newest first, first seen wins
        if l["playerId"] != pid or l["status"] != "approved": continue
        k = (day_of(l["timestamp"]), l["choreId"])
        if k in seen: continue
        seen.add(k); out.append((k[0], l))
    return out

def xp(pid, logs):
    by_day = {}
    for d, l in once_per_day(pid, logs): by_day[d] = by_day.get(d, 0) + l["points"]
    total, run, prev = 0, 0, None
    for d in sorted(by_day):
        run = run + 1 if prev is not None and prev + timedelta(days=1) == d else 1
        total += js_round(by_day[d] * (1 + min(run - 1, 10) * 0.1))
        prev = d
    return total

def landed(d, logs):
    return any(l["playerId"] == d["target"] and l["choreId"] == d["choreId"] and l["status"] == "approved"
               and str(day_of(l["timestamp"])) == d["day"] for l in logs)

def dare_points(pid, d, logs):
    if not landed(d, logs): return 0
    return (10 if d["from"] == pid else 0) + (5 if d["target"] == pid else 0)

def today(): return str(NOW.date())

def dare_xp(pid, dares, logs):
    return sum(dare_points(pid, d, logs) for d in dares if d["day"] < today() and pid in (d["from"], d["target"]))

def weekly(pid, logs, dares):
    out = {}
    for d, l in once_per_day(pid, logs):
        k = str(week_start(d)); out[k] = out.get(k, 0) + l["points"]
    for d in dares:
        if d["day"] < today() and pid in (d["from"], d["target"]):
            p = dare_points(pid, d, logs)
            if p:
                k = str(week_start(datetime.strptime(d["day"], "%Y-%m-%d").date())); out[k] = out.get(k, 0) + p
    return {k: v for k, v in out.items() if v}

def goat_weeks(ids, logs, dares):
    this_week = str(week_start(NOW.date()))
    scores = {}
    for p in ids:
        for w, v in weekly(p, logs, dares).items(): scores.setdefault(w, {})[p] = v
    bonus = {}
    for l in logs:
        if l["choreId"] == BONUS and l["status"] == "approved" and l["playerId"] in ids:
            bonus.setdefault(str(week_start(day_of(l["timestamp"]))), set()).add(l["playerId"])
    out = []
    for w in sorted(set(scores) | set(bonus)):
        if w >= this_week: continue
        by = scores.get(w, {})
        if w in bonus:
            win = sorted(bonus[w])
            out.append({"week": w, "winners": win, "points": max(by.get(p, 0) for p in win), "bonus": True})
            continue
        top = max(by.values(), default=0)
        if top <= 0: continue
        out.append({"week": w, "winners": sorted(p for p, v in by.items() if v == top), "points": top, "bonus": False})
    return out

def week_points_now(pid, logs, dares):
    return weekly(pid, logs, dares).get(str(week_start(NOW.date())), 0)

def leaders(ids, logs, dares):
    pts = {p: week_points_now(p, logs, dares) for p in ids}
    top = max(pts.values(), default=0)
    return sorted(p for p, v in pts.items() if v == top) if top > 0 else []

def stats(pid, total_xp, weeks, logs, dares):
    done = [(d, l) for d, l in once_per_day(pid, logs) if l["choreId"] != BONUS]
    per_day, early, night = {}, 0, 0
    for d, l in done:
        per_day[d] = per_day.get(d, 0) + 1
        h = dt(l["timestamp"]).hour
        early += h < 12; night += h >= 18
    longest, run, prev = 0, 0, None
    for d in sorted(per_day):
        run = run + 1 if prev is not None and prev + timedelta(days=1) == d else 1
        longest = max(longest, run); prev = d
    best, pbs = 0, 0
    wk = weekly(pid, logs, dares)
    for w in sorted(wk):
        if wk[w] > best:
            if best > 0: pbs += 1
            best = wk[w]
    return {"chores": len(done), "points": total_xp, "goatWins": sum(pid in w["winners"] for w in weeks),
            "bestWeek": best, "longestStreak": longest, "earlyBird": early, "nightOwl": night,
            "mostInADay": max(per_day.values(), default=0), "personalBests": pbs}

# ── Scenarios ────────────────────────────────────────────────────────────────

seq = 0
def log(pid, chore, days_ago, hour=12, pts=10, status="approved", name=None):
    global seq; seq += 1
    t = datetime(2026, 11, 11, tzinfo=UTC) - timedelta(days=days_ago) + timedelta(hours=hour)
    return {"id": f"rw_{seq}", "playerId": pid, "playerName": name or {"1": "bekindhearted", "2": "megadinolava", "3": "push"}[pid],
            "choreId": chore, "choreName": chore, "points": pts, "status": status, "timestamp": ms(t)}

def dare(frm, target, chore, days_ago):
    return {"from": frm, "target": target, "choreId": chore, "day": str((NOW - timedelta(days=days_ago)).date())}

S = []
def add(name, logs, dares=(), ids=("1", "2")): S.append((name, list(ids), logs, list(dares)))

add("empty", [])

# Weeks: Mon 2 Nov (days ago 9..3), Mon 26 Oct (16..10), Mon 19 Oct (23..17). This week: 2..0.
add("plain weeks, a tie, and this week not counted", [
    log("1", "a", 9, pts=30), log("2", "a", 8, pts=20),            # wk 2 Nov: 1 wins 30-20
    log("1", "b", 16, pts=10), log("2", "b", 15, pts=25),          # wk 26 Oct: 2 wins
    log("1", "c", 23, pts=15), log("2", "c", 22, pts=15),          # wk 19 Oct: tie
    log("1", "d", 1, pts=50), log("2", "d", 0, pts=5),             # this week: 1 leads, no GOAT yet
])

add("sync duplicates and pending/rejected don't count", [
    log("1", "a", 9, pts=20), log("1", "a", 9, hour=13, pts=20), log("1", "a", 9, hour=14, pts=20),
    log("2", "a", 8, pts=30, status="pending"), log("2", "b", 8, pts=15), log("2", "c", 8, pts=50, status="rejected"),
])

add("weekly bonus decides its week, without counting twice", [
    log("1", "a", 9, pts=10), log("1", BONUS, 9, hour=20, pts=20),   # 1: 30 points incl. bonus
    log("2", "a", 8, pts=40),                                         # 2 scored more, but 1 got the bonus
    log("2", "b", 16, pts=40), log("1", "b", 16, pts=10),             # an ordinary week: 2
])

add("both got the weekly bonus", [
    log("1", BONUS, 23, pts=20), log("2", BONUS, 22, pts=20), log("2", "x", 22, pts=5),
])

add("bonus with no chores that week", [log("2", BONUS, 30, pts=20)])

add("dare points decide a week", [
    log("1", "a", 9, pts=20), log("2", "a", 8, pts=15), log("2", "b", 5, pts=5),   # 1: 20, 2: 20 before dares
    log("1", "c", 3, pts=0),
], dares=[dare("2", "1", "c", 3), dare("2", "1", "zzz", 4)])   # landed: 2 +10 guesser, 1 +5 doer; the other missed

add("non-players and players with nothing", [
    log("3", "a", 9, pts=99), log("1", "a", 9, pts=1),
], ids=("1", "2"))

streak = []
for d in range(40, 4, -1):           # 36 days in a row, 40..5 days ago
    streak.append(log("1", "s", d, hour=8 if d % 3 else 19, pts=10))
for h in (7, 9, 13, 18, 21):         # 5 chores in one day
    streak.append(log("1", f"busy{h}", 3, hour=h, pts=10))
for d, n in ((60, 1), (53, 2), (46, 1), (39, 3), (32, 4)):   # mostly rising weeks for player 2
    for k in range(n): streak.append(log("2", f"w{k}", d, hour=12, pts=60))
streak += [log("2", "first", 70, pts=30)]           # a first week is never a personal best itself
add("badges: streaks, early and late, busy day, personal bests", streak)

ladder = [log("1", f"l{k}", 200 - k * 3, pts=p) for k, p in enumerate([40, 160, 200, 400, 1500, 4000, 7000])]
add("titles along the ladder", ladder)

add("a big first week blocks later personal bests", [log("2", "big", 70, pts=500)] +
    [log("2", f"w{k}", d, pts=100 + k) for k, d in enumerate((60, 53, 46))])

out = {
    "generatedBy": "native/tools/rewards-scenarios.py",
    "now": ms(NOW),
    "timeZone": "UTC",
    "goatBonusChoreId": BONUS,
    "titles": [{"name": n, "minXp": x} for n, x in TITLES],
    "badges": [{"id": i, "measure": m, "target": t} for i, m, t in BADGES],
    "titleVectors": [],
    "scenarios": [],
}
for x_ in (0, 1, 399, 400, 2400, 2599, 2600, 5999, 6000, 6099, 11999, 12000, 50000):
    cur = [t for t in TITLES if t[1] <= x_][-1]
    nxt = next((t for t in TITLES if t[1] > x_), None)
    out["titleVectors"].append({"xp": x_, "title": cur[0], "next": nxt[0] if nxt else None, "toGo": nxt[1] - x_ if nxt else None})

for name, ids, logs, dares in S:
    weeks = goat_weeks(ids, logs, dares)
    players = []
    for p in ids:
        total = xp(p, logs) + dare_xp(p, dares, logs)
        st = stats(p, total, weeks, logs, dares)
        players.append({"playerId": p, "xp": total, "stats": st,
                        "earned": [i for i, m, t in BADGES if st[m] >= t],
                        "weekly": weekly(p, logs, dares)})
    out["scenarios"].append({"name": name, "playerIds": ids, "logs": logs, "dares": dares,
                             "goatWeeks": weeks, "leaders": leaders(ids, logs, dares), "players": players})

path = ROOT / "native/fixtures/rewards-scenarios.json"
path.write_text(json.dumps(out, indent=1, ensure_ascii=False) + "\n")
print(f"wrote {path.relative_to(ROOT)}: {len(out['scenarios'])} scenarios")
for s in out["scenarios"]:
    print(" ", s["name"], "->", [(w["week"], w["winners"], w["bonus"]) for w in s["goatWeeks"]],
          {p["playerId"]: (p["xp"], len(p["earned"])) for p in s["players"]})
