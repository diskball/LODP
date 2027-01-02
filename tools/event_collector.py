#!/usr/bin/env python3
"""Store LODP events in a SQLite database while the mission runs.

    python event_collector.py              watch and store events until Ctrl+C
    python event_collector.py --once       store what is there and stop
    python event_collector.py --report     show kills by player, weapon and target

killLog.lua writes each event to a small buffer file in Saved Games\\DCS...\\Logs\\
LODP_events. This program moves the events into LODP_events.db, one second behind the
game, and deletes a buffer once a newer mission has started and all of it is stored.
It can start late or be restarted: nothing is lost or stored twice.
Needs only Python 3.8 or later. The database holds player names: keep it out of git."""
import argparse, json, os, sqlite3, sys, time
from pathlib import Path

SCHEMA = """
CREATE TABLE IF NOT EXISTS sessions (
    id INTEGER PRIMARY KEY, name TEXT UNIQUE NOT NULL, theatre TEXT,
    started INTEGER,            -- Unix time
    ended INTEGER,              -- empty if DCS stopped without ending the mission
    offset INTEGER NOT NULL DEFAULT 0);
CREATE TABLE IF NOT EXISTS kills (
    session_id INTEGER NOT NULL REFERENCES sessions(id), seq INTEGER NOT NULL,
    t REAL, clock INTEGER,      -- mission seconds, Unix time
    killer_player TEXT, killer_unit TEXT, killer_type TEXT, killer_side INTEGER,
    weapon TEXT, weapon_class TEXT, weapon_raw TEXT,
    weapon_source TEXT,         -- kill, hit, shot_at_target, only_weapon or none
    target_player TEXT, target_unit TEXT, target_type TEXT, target_side INTEGER, target_class TEXT,
    friendly INTEGER,
    credit TEXT,                -- kill_event, last_hit when no kill event named a killer, or unknown_killer
    seconds_since_hit REAL,
    points REAL,                -- given in the game. Empty if the game gave none
    base_points REAL,           -- before the weapon factor
    factor REAL, proposed_points REAL,
    awards INTEGER,             -- times the game gave points. More than 1 is a double award
    table_factor REAL,
    PRIMARY KEY (session_id, seq));
CREATE TABLE IF NOT EXISTS hits (
    session_id INTEGER NOT NULL REFERENCES sessions(id), seq INTEGER NOT NULL, t REAL, clock INTEGER,
    killer_player TEXT, killer_unit TEXT, killer_type TEXT, killer_side INTEGER,
    weapon TEXT, weapon_class TEXT, weapon_raw TEXT, weapon_source TEXT, hits INTEGER,
    target_player TEXT, target_unit TEXT, target_type TEXT, target_side INTEGER, target_class TEXT,
    PRIMARY KEY (session_id, seq));
CREATE TABLE IF NOT EXISTS shots (
    session_id INTEGER NOT NULL REFERENCES sessions(id), seq INTEGER NOT NULL, t REAL, clock INTEGER,
    killer_player TEXT, killer_unit TEXT, killer_type TEXT, killer_side INTEGER,
    weapon TEXT, weapon_class TEXT, weapon_raw TEXT,
    target_player TEXT, target_unit TEXT, target_type TEXT, target_side INTEGER,
    PRIMARY KEY (session_id, seq));
CREATE TABLE IF NOT EXISTS other_events (  -- flights, repeated kills, anything newer than this program
    session_id INTEGER NOT NULL REFERENCES sessions(id), seq INTEGER NOT NULL, t REAL, clock INTEGER,
    kind TEXT, player TEXT, what TEXT, place TEXT, data TEXT, PRIMARY KEY (session_id, seq));
CREATE TABLE IF NOT EXISTS stock (         -- warehouse stock now
    base TEXT NOT NULL, kind TEXT NOT NULL,    -- weapon, aircraft or fuel (kg)
    item TEXT NOT NULL, amount INTEGER NOT NULL,
    session_id INTEGER NOT NULL REFERENCES sessions(id), seq INTEGER NOT NULL, clock INTEGER,  -- of the last change
    PRIMARY KEY (base, kind, item));
CREATE TABLE IF NOT EXISTS stock_changes ( -- one row each time an amount changed
    session_id INTEGER NOT NULL REFERENCES sessions(id), seq INTEGER NOT NULL, t REAL, clock INTEGER,
    base TEXT NOT NULL, kind TEXT NOT NULL, item TEXT NOT NULL,
    before INTEGER,             -- empty the first time an item is seen
    amount INTEGER NOT NULL,
    at_start INTEGER NOT NULL,  -- 1 if found when a mission started, not during play
    PRIMARY KEY (session_id, seq, kind, item));
CREATE INDEX IF NOT EXISTS stock_changes_by_item ON stock_changes (base, kind, item);
CREATE INDEX IF NOT EXISTS kills_by_player ON kills (killer_player);
CREATE VIEW IF NOT EXISTS kill_list AS
    SELECT datetime(k.clock, 'unixepoch', 'localtime') AS time, k.killer_player AS player, k.killer_type AS aircraft,
        k.weapon, k.weapon_source, COALESCE(k.target_player || ' in ', '') || k.target_type AS target, k.target_class,
        k.friendly, k.points, k.proposed_points, s.name AS session
    FROM kills k JOIN sessions s ON s.id = k.session_id
    WHERE k.killer_player IS NOT NULL ORDER BY k.session_id, k.seq;
CREATE VIEW IF NOT EXISTS player_weapon_target AS
    SELECT killer_player AS player, weapon, target_type AS target, COUNT(*) AS kills,
        SUM(points) AS points, SUM(proposed_points) AS proposed_points
    FROM kills WHERE killer_player IS NOT NULL AND NOT friendly
    GROUP BY killer_player, weapon, target_type;
"""
TABLES = {"kill": "kills", "hit": "hits", "shot": "shots"}


class Store:
    def __init__(self, path):
        self.db = sqlite3.connect(str(path), timeout=30)
        self.db.execute("PRAGMA journal_mode=WAL")  # reports can read while events are stored
        self.db.executescript(SCHEMA)
        self.columns = {t: {r[1] for r in self.db.execute(f"PRAGMA table_info({t})")} for t in TABLES.values()}

    def add(self, session_id, e):
        """Store one event. Returns it if it is a new kill."""
        kind, seq = e.get("kind"), e["seq"]
        if kind == "session":
            self.db.execute("UPDATE sessions SET theatre=?, started=? WHERE id=?", (e.get("theatre"), e.get("clock"), session_id))
        elif kind == "end":
            self.db.execute("UPDATE sessions SET ended=? WHERE id=?", (e.get("clock"), session_id))
        elif kind == "stock":
            self.add_stock(session_id, e)
        elif kind in TABLES:
            row = {k: v for k, v in e.items() if k in self.columns[TABLES[kind]]}
            row["session_id"] = session_id
            self.db.execute(f"INSERT OR IGNORE INTO {TABLES[kind]} ({','.join(row)}) VALUES ({','.join('?' * len(row))})", list(row.values()))
        else:
            self.db.execute("INSERT OR IGNORE INTO other_events VALUES (?,?,?,?,?,?,?,?,?)", (
                session_id, seq, e.get("t"), e.get("clock"), kind, e.get("killer_player"), e.get("what"), e.get("place"),
                json.dumps(e, ensure_ascii=False)))
        return e if kind == "kill" else None

    def add_stock(self, session_id, e):
        """Store the amounts that differ from the last ones known, also from an earlier mission run."""
        base, place = e["base"], (session_id, e["seq"])
        known = {(k, i): (amount, (s, n)) for k, i, amount, s, n in self.db.execute(
            "SELECT kind, item, amount, session_id, seq FROM stock WHERE base=?", (base,))}
        new = {(kind, item): amount for kind in ("weapon", "aircraft", "fuel") for item, amount in (e.get(kind) or {}).items()}
        if e.get("full"):  # everything the base has: what is missing has run out
            new = {**{key: 0 for key in known if key[0] in e}, **new}
            for kind in {k for k, _ in known} - e.keys():  # now unlimited, so no longer counted
                self.db.execute("DELETE FROM stock WHERE base=? AND kind=?", (base, kind))
        for (kind, item), amount in new.items():
            before, last = known.get((kind, item), (None, (0, 0)))
            if before == amount or place <= last:
                continue
            self.db.execute("INSERT OR IGNORE INTO stock_changes VALUES (?,?,?,?,?,?,?,?,?,?)",
                            (*place, e.get("t"), e.get("clock"), base, kind, item, before, amount, bool(e.get("full"))))
            self.db.execute("INSERT OR REPLACE INTO stock VALUES (?,?,?,?,?,?,?)", (base, kind, item, amount, *place, e.get("clock")))

    def load(self, path):
        """Store the new events of one buffer file. Returns its new kills."""
        with self.db:  # the events and the place reached are saved together, or not at all
            self.db.execute("INSERT OR IGNORE INTO sessions (name) VALUES (?)", (path.stem,))
            session_id, offset = self.db.execute("SELECT id, offset FROM sessions WHERE name=?", (path.stem,)).fetchone()
            with open(path, "rb") as f:
                f.seek(offset)
                data = f.read()
            data = data[:data.rfind(b"\n") + 1]  # the last line may still be being written
            kills = []
            for line in data.splitlines():
                try:
                    event = json.loads(line.decode("utf-8", "replace"))
                    kills.append(self.add(session_id, event))
                except (ValueError, KeyError, TypeError, AttributeError, sqlite3.InterfaceError, sqlite3.ProgrammingError, sqlite3.IntegrityError) as err:
                    print(f"skipped a damaged line in {path.name}: {err}", file=sys.stderr)
            self.db.execute("UPDATE sessions SET offset=? WHERE id=?", (offset + len(data), session_id))
        return [k for k in kills if k]


def collect(store, folder, keep=False):
    """One pass over the folder. The newest file is the running mission."""
    files = sorted(folder.glob("*.jsonl"), key=lambda p: (p.stat().st_mtime, p.name))
    kills = []
    for path in files:
        kills += store.load(path)
        if path != files[-1] and not keep:
            stored = store.db.execute("SELECT offset FROM sessions WHERE name=?", (path.stem,)).fetchone()[0]
            if stored == path.stat().st_size:
                try:
                    path.unlink()
                except OSError:
                    pass  # still open somewhere: the next pass tries again
    return kills


def sentence(k):
    who = k.get("killer_player") or (f"AI {k['killer_type']}" if k.get("killer_type") else "An unknown killer")
    target = k.get("target_type") or "unknown"
    if k.get("target_player"):
        target = f"{k['target_player']} in {target}"
    weapon = k.get("weapon") or "unknown"
    if weapon == "unknown":
        weapon = "an unknown weapon"
    if k.get("weapon_source") in ("shot_at_target", "only_weapon"):
        weapon += " (worked out from shots)"
    points = "" if k.get("points") is None else f": {k['points']:g} points"
    return f"{who} used {weapon} to kill {target}{points}"


def report(db):
    rows = db.execute("SELECT * FROM player_weapon_target ORDER BY player, kills DESC, weapon").fetchall()
    table = [("Player", "Weapon", "Target", "Kills", "Points", "With weapon factors")]
    table += [tuple("" if v is None else f"{v:g}" if isinstance(v, (int, float)) else str(v) for v in r) for r in rows]
    widths = [max(len(r[i]) for r in table) for i in range(6)]
    for r in table:
        print("  ".join(v.ljust(w) for v, w in zip(r, widths)).rstrip())
    total, unknown = db.execute("SELECT COUNT(*), COALESCE(SUM(weapon_source='none'),0) FROM kills WHERE killer_player IS NOT NULL").fetchone()
    print(f"\n{total} player kills, {unknown} with an unknown weapon")


def find_folder():
    """The DCS folder in Saved Games that killLog used last."""
    found = list((Path.home() / "Saved Games").glob("DCS*/Logs/LODP_events"))
    return max(found, key=lambda p: p.stat().st_mtime) if found else None


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--folder", type=Path, help="where killLog writes. Found in Saved Games if left out")
    ap.add_argument("--db", type=Path, help="the database file. LODP_events.db in the DCS folder if left out")
    ap.add_argument("--once", action="store_true"); ap.add_argument("--report", action="store_true")
    ap.add_argument("--keep", action="store_true", help="do not delete stored buffer files")
    a = ap.parse_args(argv)
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(errors="replace")  # player names can hold characters the console cannot show
    folder = a.folder or find_folder()
    if not folder and not (a.report and a.db):
        sys.exit("No LODP_events folder yet. Run the mission with killLog once, or give --folder.")
    db_path = a.db or folder.parent.parent / "LODP_events.db"
    if a.report:
        if not db_path.exists():
            sys.exit(f"No database at {db_path}")
        return report(Store(db_path).db)
    store = Store(db_path)
    print(f"Storing events from {folder}\n               in {db_path}", flush=True)
    try:
        while True:
            try:
                for k in collect(store, folder, a.keep):
                    print(sentence(k), flush=True)
            except (OSError, sqlite3.OperationalError) as err:  # a locked file or database: try again
                print(f"will try again: {err}", file=sys.stderr)
            if a.once:
                break
            time.sleep(1)
    except KeyboardInterrupt:
        print("Stopped. Start it again at any time: it carries on where it left off.")


if __name__ == "__main__":
    main()
