#!/usr/bin/env python3
"""Show the LODP event database as a web page that stays current while you play.

    python event_viewer.py                 open the page in your browser
    python event_viewer.py --db FILE       use another database file. If left out: LODP_events.db beside
                                           this program, else the one in the DCS folder
    python event_viewer.py --no-browser    only start it, and print the address

Only this PC can open the page. The database is only read, so this can run beside
event_collector.py. Keep event_viewer.html and event_collector.py in the same folder.
Needs only Python 3.8 or later."""
import argparse, json, os, sqlite3, sys, webbrowser
from contextlib import closing
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

from event_collector import find_folder

PAGE = Path(__file__).resolve().parent / "event_viewer.html"
# what each tab reads: table, and the columns behind each filter
TABS = {
    "kills": ("kills", {"player": ("killer_player", "target_player"), "weapon": ("weapon",), "target": ("target_type",)}),
    "hits": ("hits", {"player": ("killer_player", "target_player"), "weapon": ("weapon",), "target": ("target_type",)}),
    "shots": ("shots", {"player": ("killer_player", "target_player"), "weapon": ("weapon",), "target": ("target_type",)}),
    "flights": ("other_events", {"player": ("player",)}),
    "other": ("other_events", {"player": ("player",)}),
    "sessions": ("sessions", {}),
    "stock": ("stock", {"base": ("base",), "goods": ("item",), "type": ("kind",)}),
    "changes": ("stock_changes", {"base": ("base",), "goods": ("item",), "type": ("kind",)}),
}
ONLY = {"flights": "e.kind = 'flight'", "other": "COALESCE(e.kind, '') <> 'flight'"}


def connect(path):
    db = sqlite3.connect(f"{Path(path).resolve().as_uri()}?mode=rw", uri=True, timeout=5)  # rw: never creates the file
    db.execute("PRAGMA query_only = ON")  # reading beside the collector needs rw, but nothing here may write
    db.row_factory = sqlite3.Row
    return db


def where(tab, q):
    """The filters as SQL. Values are always passed separately, never put in the text."""
    _, columns = TABS[tab]
    parts, values = ([ONLY[tab]] if tab in ONLY else []), []
    for name, cols in columns.items():
        if q.get(name):
            parts.append("(" + " OR ".join(f"e.{c} = ?" for c in cols) + ")")
            values += [q[name]] * len(cols)
    if q.get("session"):
        parts.append("e.id = ?" if tab == "sessions" else "e.session_id = ?")
        values.append(q["session"])
    if tab == "changes" and not q.get("starts"):
        parts.append("NOT e.at_start")
    if q.get("people") and "player" in columns:
        parts.append("(" + " OR ".join(f"e.{c} IS NOT NULL" for c in columns["player"]) + ")")
    return (" WHERE " + " AND ".join(parts) if parts else ""), values


def rows(db, tab, q):
    table = TABS[tab][0]
    if not db.execute("SELECT 1 FROM sqlite_master WHERE name = ?", (table,)).fetchone():
        return {"total": 0, "rows": []}  # an older collector made this database
    cond, values = where(tab, q)
    limit = max(1, min(int(q.get("limit") or 200), 5000))
    total = db.execute(f"SELECT COUNT(*) FROM {table} e{cond}", values).fetchone()[0]
    if tab == "sessions":
        sql = f"""SELECT e.id, e.name, e.theatre, e.started, e.ended,
            (SELECT COUNT(*) FROM kills WHERE session_id = e.id) AS kills,
            (SELECT COUNT(*) FROM hits WHERE session_id = e.id) AS hits,
            (SELECT COUNT(*) FROM shots WHERE session_id = e.id) AS shots,
            (SELECT COUNT(*) FROM other_events WHERE session_id = e.id) AS other_events
            FROM sessions e{cond} ORDER BY e.id DESC LIMIT ?"""
    elif tab == "stock":
        sql = f"SELECT e.* FROM stock e{cond} ORDER BY e.base, e.kind DESC, e.item COLLATE NOCASE LIMIT ?"
    else:
        sql = f"""SELECT e.*, s.name AS session FROM {table} e JOIN sessions s ON s.id = e.session_id{cond}
            ORDER BY e.session_id DESC, e.seq DESC LIMIT ?"""
    return {"total": total, "rows": [dict(r) for r in db.execute(sql, values + [limit])]}


def summary(db, q):
    cond, values = where("kills", {**q, "people": ""})
    cond += (" AND " if cond else " WHERE ") + "e.killer_player IS NOT NULL AND NOT COALESCE(e.friendly, 0)"
    found = db.execute(f"""SELECT e.killer_player, e.weapon, e.target_type, COUNT(*) AS kills, SUM(e.points) AS points,
        SUM(e.proposed_points) AS proposed_points FROM kills e{cond}
        GROUP BY e.killer_player, e.weapon, e.target_type ORDER BY kills DESC, e.killer_player, e.weapon""", values).fetchall()
    return {"total": len(found), "rows": [dict(r) for r in found]}


def options(db):
    def pick(*columns):
        sql = " UNION ".join(f"SELECT {c} AS v FROM {t} WHERE {c} IS NOT NULL" for t, c in columns)
        return [r[0] for r in db.execute(f"SELECT DISTINCT v FROM ({sql}) ORDER BY v COLLATE NOCASE")]
    combat = ("kills", "hits", "shots")
    stock = db.execute("SELECT 1 FROM sqlite_master WHERE name = 'stock'").fetchone()
    return {
        "player": pick(*[(t, c) for t in combat for c in ("killer_player", "target_player")], ("other_events", "player")),
        "weapon": pick(*[(t, "weapon") for t in combat]), "target": pick(*[(t, "target_type") for t in combat]),
        "base": pick(("stock", "base")) if stock else [],
        "item": [dict(r) for r in db.execute("SELECT DISTINCT item, kind FROM stock ORDER BY item COLLATE NOCASE")] if stock else [],
        "session": [dict(r) for r in db.execute("SELECT id, name, started FROM sessions ORDER BY id DESC")]}


class Handler(BaseHTTPRequestHandler):
    def reply(self, code, body, kind="application/json"):
        data = body if isinstance(body, bytes) else json.dumps(body, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", f"{kind}; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        # another website open in the browser must not be able to read this through its own name
        if (self.headers.get("Host") or "").rsplit(":", 1)[0] not in ("127.0.0.1", "localhost"):
            return self.reply(403, {"error": "open this page as 127.0.0.1"})
        url = urlsplit(self.path)
        q = {k: v[-1] for k, v in parse_qs(url.query).items()}
        try:
            if url.path == "/":
                return self.reply(200, PAGE.read_bytes(), "text/html")
            if not url.path.startswith("/api/"):
                return self.reply(404, {"error": "not found"})
            if not Path(self.server.db_path).exists():
                return self.reply(503, {"error": "There is no database yet. Start the event collector and run the mission."})
            name = url.path[5:]
            with closing(connect(self.server.db_path)) as db:
                if name == "options": return self.reply(200, options(db))
                if name == "summary": return self.reply(200, summary(db, q))
                if name in TABS: return self.reply(200, rows(db, name, q))
            self.reply(404, {"error": "not found"})
        except ValueError:
            self.reply(400, {"error": "bad request"})
        except sqlite3.Error as err:
            self.reply(503, {"error": f"The database cannot be read right now: {err}"})
        except (ConnectionError, TimeoutError):
            pass  # the browser closed the page

    def log_message(self, *args): pass


class Server(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = os.name != "nt"  # on Windows this would let two programs share the port


def serve(db_path, port):
    """Start on the port, or on one of the next ones if it is taken."""
    for p in range(port, port + 20) if port else [0]:
        try:
            server = Server(("127.0.0.1", p), Handler)
        except OSError:
            continue
        server.db_path = str(db_path)
        return server
    sys.exit(f"Ports {port} to {port + 19} are all in use. Choose another with --port.")


def find_db(here=PAGE.parent):
    """The database beside this program, else the one in the DCS folder."""
    if (here / "LODP_events.db").exists():
        return here / "LODP_events.db"
    folder = find_folder()
    return folder and folder.parent.parent / "LODP_events.db"


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--db", type=Path, help="the database file")
    ap.add_argument("--port", type=int, default=8765); ap.add_argument("--no-browser", action="store_true")
    a = ap.parse_args(argv)
    db_path = a.db or find_db()
    if not db_path:
        sys.exit("No database found. Put this program beside LODP_events.db, or give --db.")
    server = serve(db_path, a.port)
    address = f"http://127.0.0.1:{server.server_address[1]}/"
    print(f"Showing {db_path}\n     at {address}\nClose this window to stop.", flush=True)
    if not a.no_browser:
        webbrowser.open(address)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("Stopped.")


if __name__ == "__main__":
    main()
