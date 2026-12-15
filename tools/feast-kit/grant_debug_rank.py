"""Give characters the Debug GM rank, which Feast commands (!feast, !classjob,
!item, ...) require. Kawari only gives it to the first character on a server.

    python tools/feast-kit/grant_debug_rank.py            # list characters
    python tools/feast-kit/grant_debug_rank.py --all      # every character
    python tools/feast-kit/grant_debug_rank.py Name "Two Words"

Stop Kawari first: the world server keeps its own copy of each character.
"""
import argparse
import sqlite3
import subprocess
import sys
from pathlib import Path

DEBUG = 90
NAMES = {0: "normal", 1: "GM", 90: "debug"}


def kawari_running():
    out = subprocess.run(["tasklist", "/FO", "CSV", "/NH"], capture_output=True, text=True).stdout
    return any(line.split(",")[0].strip('"').lower().startswith("kawari-") for line in out.splitlines())


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("names", nargs="*", help="character names (exact)")
    parser.add_argument("--all", action="store_true", help="every character")
    parser.add_argument("--db", type=Path, default=Path(__file__).resolve().parents[2] / "world.db")
    args = parser.parse_args()
    db = sqlite3.connect(args.db)
    if args.names or args.all:
        if kawari_running():
            sys.exit("Stop Kawari first (close the kawari-run window), then run this again.")
        if args.all:
            changed = db.execute("UPDATE character SET gm_rank = ?", (DEBUG,)).rowcount
        else:
            changed = 0
            for name in args.names:
                n = db.execute("UPDATE character SET gm_rank = ? WHERE name = ?", (DEBUG, name)).rowcount
                if not n:
                    print(f"No character named {name!r}.")
                changed += n
        db.commit()
        print(f"Gave debug rank to {changed} character(s).")
    for name, rank in db.execute("SELECT name, gm_rank FROM character ORDER BY name"):
        print(f"  {name:<24} {NAMES.get(rank, rank)}")


if __name__ == "__main__":
    main()
