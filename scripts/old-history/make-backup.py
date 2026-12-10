#!/usr/bin/env python3
"""Turn the original app's chore history into a DOYOURWORK backup file the family can restore.

The first version of the app (Dec 2025 - Apr 2026) kept chores in its own Supabase tables
(players, chores, chore_completions) in the old project ukshxdoqgwoxobjdclpx. Later versions never
read them, so those chores never counted. This makes a backup with one approved log per completion.
Restored on a phone that is linked to the family, it adds the logs to the family's history (see
Backup.mergePlan): members are matched by username, and a file can only be restored once.

    python3 -I make-backup.py EXPORT_DIR OUT.json

EXPORT_DIR holds v1_players.json, v1_chores.json and v1_chore_completions.json, as the REST API
returns them (select=*). Points use today's value for the same chore, else the old value / 25
(the old app's points were 250 to the dollar; today's chores are worth 6 to 25).

Every log's chore id starts with "v1-", so these rows can be found again, and no chore is added to
the family's list: the backup has no chores, and the logs carry their own chore names.
"""
import json, re, sys, uuid
from datetime import datetime
from zoneinfo import ZoneInfo

TZ = ZoneInfo("America/Denver")
# Old chore name -> today's points. Matched to today's chore where there is one; otherwise old / 25.
POINTS = {
    "Feed Chevy": 10, "Feed Alfred": 10, "Get Mail": 10, "Set Table": 10,          # no match: 250 / 25
    "Clear Table": 10,                       # wipe dining table
    "Take Out Trash": 10, "Take Out Recycling": 10, "Take Recyclables to Curb": 10,  # take out trash/recycling
    "Take Trash to Curb": 15,                # no match: 375 / 25
    "Unload Dishwasher": 15, "Load Dishwasher": 15, "Pick up Poop": 15,
    "Wipe Counters": 10, "Water Plants": 10,
    "Fold Laundry": 25, "Vacuum Living Room": 25,
    "Wash Dishes": 20, "Clean Room": 30, "Clean Bathroom": 30,                       # no match: old / 25
    "🚶🏻‍♀️walk Alfred 🐕": 16, "🚶🏻‍♀️walk Chevy 🐕": 18, "Pull weeds🍄": 14,
}
# Old player name -> username in today's family.
USERNAME = {"BeKindHearted": "bekindhearted", "Dino_Nerd": "megadinolava"}

def main(src, out):
    load = lambda n: json.load(open(f"{src}/{n}"))
    players = {p["id"]: p["name"] for p in load("v1_players.json")}
    chores = {c["id"]: c for c in load("v1_chores.json")}
    members, logs = {}, []
    for c in sorted(load("v1_chore_completions.json"), key=lambda c: c["completed_at"]):
        if c["status"] != "approved":
            continue
        name = USERNAME[players[c["player_id"]]]
        pid = members.setdefault(name, str(len(members) + 1))
        chore = chores[c["chore_id"]]["name"]
        done = datetime.fromisoformat(c["completed_at"]).astimezone(TZ)
        if done.date().isoformat() != c["completed_date"]:  # logged on a later day: keep the day it was done
            done = datetime.fromisoformat(c["completed_date"] + "T12:00:00").replace(tzinfo=TZ)
        logs.append({
            "id": str(uuid.uuid5(uuid.NAMESPACE_URL, "v1-completion:" + c["id"])),
            "playerId": pid, "playerName": name,
            "choreId": "v1-" + re.sub(r"[^a-z]+", "-", chore.lower()).strip("-"),
            "choreName": chore.strip(), "points": POINTS[chore], "status": "approved",
            "timestamp": int(done.timestamp() * 1000), "parentPick": False,
        })
    backup = {
        "type": "doyourwork-backup", "version": 1,
        "id": str(uuid.uuid5(uuid.NAMESPACE_URL, "doyourwork-v1-history")),  # same file every run
        "exportedAt": int(datetime.now(TZ).timestamp() * 1000), "source": "v1-history", "appVersion": "v1",
        "members": [{"id": i, "name": n, "isAdmin": False, "plays": True} for n, i in members.items()],
        "adminCodes": [], "chores": [], "choreAdded": {}, "memberJoined": {},
        "nextPlayerId": len(members) + 1, "logs": logs, "dares": [],
    }
    json.dump(backup, open(out, "w"), ensure_ascii=False, indent=1)
    for n in members:
        mine = [l for l in logs if l["playerName"] == n]
        print(f"{n}: {len(mine)} chores, {sum(l['points'] for l in mine)} points before streaks")

if __name__ == "__main__":
    main(*sys.argv[1:3])
