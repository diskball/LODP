"""Tests for tools/event_viewer.py. Run from the repository root:
    python3 tests/test_event_viewer.py"""
import http.client, json, shutil, sys, tempfile, threading, unittest
from pathlib import Path
from urllib.parse import urlencode

ROOT = Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / "tools"), str(ROOT / "tests")]
import event_collector as ec, event_viewer as ev
from test_event_collector import kill


class Viewer(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp()); self.addCleanup(shutil.rmtree, self.dir)
        self.db = self.dir / "e v#1.db"  # a path with characters that matter in an address
        self.server = ev.serve(self.db, 0); self.addCleanup(self.server.server_close)
        threading.Thread(target=self.server.serve_forever, args=(0.05,), daemon=True).start(); self.addCleanup(self.server.shutdown)

    def store(self, *events, name="a"):
        path = self.dir / f"{name}.jsonl"
        with open(path, "a") as f: f.writelines(json.dumps(e) + "\n" for e in events)
        s = ec.Store(self.db); s.load(path); s.db.close()

    def get(self, path, host=None, **q):
        c = http.client.HTTPConnection("127.0.0.1", self.server.server_address[1], timeout=10)
        c.request("GET", path + ("?" + urlencode(q) if q else ""), headers={"Host": host} if host else {})
        r = c.getresponse(); body = r.read(); c.close()
        return r.status, (json.loads(body) if "json" in r.headers["Content-Type"] else body)

    def test_it_waits_for_a_database_and_does_not_make_one(self):
        self.assertEqual(self.get("/api/kills")[0], 503); self.assertFalse(self.db.exists())
        self.store(kill(1)); self.assertEqual(self.get("/api/kills")[1]["total"], 1)

    def test_filters(self):
        self.store({"kind": "session", "seq": 1, "clock": 5}, kill(2), kill(3, killer_player="O'Neil; --", weapon="M_61"),
                   kill(4, killer_player=None, target_player="Pilot", weapon="AIM_120C"), kill(5, killer_player=None))
        self.store(kill(1, target_type="BMP-1"), name="b")
        def seqs(**q): return [r["seq"] for r in self.get("/api/kills", **q)[1]["rows"]]
        self.assertEqual(seqs(), [1, 5, 4, 3, 2]); self.assertEqual(seqs(people=1), [1, 4, 3, 2])
        self.assertEqual(seqs(player="O'Neil; --"), [3]); self.assertEqual(seqs(player="Pilot"), [1, 4, 2])
        self.assertEqual(seqs(weapon="M_61"), [3]); self.assertEqual(seqs(target="BMP-1"), [1]); self.assertEqual(seqs(session=1, people=1), [4, 3, 2])
        self.assertEqual(self.get("/api/kills", limit=2)[1]["total"], 5); self.assertEqual(seqs(limit=2), [1, 5])
        self.assertEqual(self.get("/api/options")[1]["player"], ["O'Neil; --", "Pilot"])
        self.assertEqual([r["kills"] for r in self.get("/api/summary", player="Pilot")[1]["rows"]], [1, 1])

    def test_flights_other_events_and_runs(self):
        self.store({"kind": "flight", "seq": 1, "killer_player": "Pilot", "what": "land", "place": "Batumi"}, {"kind": "duplicate_kill", "seq": 2},
                   {"kind": "shot", "seq": 3, "weapon": "M_61"}, {"kind": "hit", "seq": 4, "hits": 9})
        self.assertEqual([r["place"] for r in self.get("/api/flights")[1]["rows"]], ["Batumi"])
        self.assertEqual([r["kind"] for r in self.get("/api/other")[1]["rows"]], ["duplicate_kill"])
        self.assertEqual({k: self.get("/api/sessions")[1]["rows"][0][k] for k in ("kills", "hits", "shots", "other_events")}, {"kills": 0, "hits": 1, "shots": 1, "other_events": 2})

    def test_it_reads_while_the_collector_writes_and_cannot_write(self):
        self.store(kill(1)); s = ec.Store(self.db); self.addCleanup(s.db.close)
        s.db.execute("BEGIN IMMEDIATE"); s.db.execute("DELETE FROM kills")
        self.assertEqual(self.get("/api/kills")[1]["total"], 1); s.db.rollback()
        with ev.closing(ev.connect(self.db)) as db:
            with self.assertRaises(ev.sqlite3.OperationalError): db.execute("DELETE FROM kills")

    def test_only_this_pc_can_read_it(self):
        self.assertEqual(self.server.server_address[0], "127.0.0.1"); self.store(kill(1))
        self.assertEqual(self.get("/api/kills", host="evil.example:8765")[0], 403); self.assertEqual(self.get("/", host="localhost:1")[0], 200)
        self.assertEqual(self.get("/../event_viewer.py")[0], 404)

    def test_stock(self):
        def s(seq, full, base, **weapon): return {"kind": "stock", "seq": seq, "base": base, "full": full, "weapon": weapon, "aircraft": {"F-16C_50": 4} if full else {}}
        self.store(s(1, True, "Batumi", AIM=10), s(2, True, "Senaki", AIM=10), s(3, False, "Batumi", AIM=7))
        def q(tab, **q): return [(r["base"], r["item"], r["amount"]) for r in self.get("/api/" + tab, **q)[1]["rows"]]
        self.assertEqual(q("stock", type="weapon"), [("Batumi", "AIM", 7), ("Senaki", "AIM", 10)]); self.assertEqual(len(q("stock")), 4)
        self.assertEqual(q("changes"), [("Batumi", "AIM", 7)]); self.assertEqual([a for *_, a in q("changes", starts=1, base="Batumi", goods="AIM", type="weapon")], [7, 10])
        self.assertEqual(self.get("/api/options")[1]["base"], ["Batumi", "Senaki"])

    def test_a_database_from_an_older_collector_still_opens(self):
        self.store(kill(1)); db = ev.sqlite3.connect(self.db); db.executescript("DROP TABLE stock; DROP TABLE stock_changes"); db.close()
        self.assertEqual(self.get("/api/stock"), (200, {"total": 0, "rows": []})); self.assertEqual(self.get("/api/changes")[0], 200)
        self.assertEqual((self.get("/api/options")[1]["base"], self.get("/api/kills")[1]["total"]), ([], 1))

    def test_the_database_beside_the_program_is_used(self):
        self.assertNotEqual(ev.find_db(self.dir), self.dir / "LODP_events.db"); (self.dir / "LODP_events.db").touch()
        self.assertEqual(ev.find_db(self.dir), self.dir / "LODP_events.db")

    def test_bad_requests(self):
        self.store(kill(1)); self.assertEqual(self.get("/api/kills", limit="x")[0], 400); self.assertEqual(self.get("/api/sqlite_master")[0], 404)


if __name__ == "__main__":
    unittest.main()
