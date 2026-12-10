#!/usr/bin/env python3
"""The first app's weekly "beat the GOAT" bonuses, as a second DOYOURWORK backup file.

The first app paid a 500-point bonus (its scale, 250 to the dollar) for beating the week's leader.
Those sit in its `bonuses` table, not in chore_completions, so make-backup.py left them out.
Each becomes one approved log of 20 points (500 / 25), on the day it was awarded.

    python3 -I make-bonus-backup.py EXPORT_DIR OUT.json
"""
import json, sys, uuid
from datetime import datetime
from zoneinfo import ZoneInfo

TZ = ZoneInfo("America/Denver")
USERNAME = {"BeKindHearted": "bekindhearted", "Dino_Nerd": "megadinolava"}

def main(src, out):
    players = {p["id"]: p["name"] for p in json.load(open(f"{src}/v1_players.json"))}
    members, logs = {}, []
    for b in sorted(json.load(open(f"{src}/v1_bonuses.json")), key=lambda b: b["awarded_at"]):
        name = USERNAME[players[b["player_id"]]]
        pid = members.setdefault(name, str(len(members) + 1))
        logs.append({
            "id": str(uuid.uuid5(uuid.NAMESPACE_URL, "v1-bonus:" + b["id"])),
            "playerId": pid, "playerName": name, "choreId": "v1-beat-the-goat",
            "choreName": "Beat the GOAT (weekly bonus)", "points": round(b["bonus_amount"] / 25),
            "status": "approved", "timestamp": int(datetime.fromisoformat(b["awarded_at"]).timestamp() * 1000),
            "parentPick": False,
        })
    backup = {
        "type": "doyourwork-backup", "version": 1,
        "id": str(uuid.uuid5(uuid.NAMESPACE_URL, "doyourwork-v1-bonuses")),
        "exportedAt": int(datetime.now(TZ).timestamp() * 1000), "source": "v1-history", "appVersion": "v1",
        "members": [{"id": i, "name": n, "isAdmin": False, "plays": True} for n, i in members.items()],
        "adminCodes": [], "chores": [], "choreAdded": {}, "memberJoined": {},
        "nextPlayerId": len(members) + 1, "logs": logs, "dares": [],
    }
    json.dump(backup, open(out, "w"), ensure_ascii=False, indent=1)
    for n in members:
        mine = [l for l in logs if l["playerName"] == n]
        print(f"{n}: {len(mine)} bonuses, {sum(l['points'] for l in mine)} points before streaks")

if __name__ == "__main__":
    main(*sys.argv[1:3])
