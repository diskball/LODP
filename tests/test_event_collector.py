"""Tests for tools/event_collector.py. Run from the repository root:
    python3 tests/test_event_collector.py"""
import json, os, shutil, sqlite3, subprocess, sys, tempfile, unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import event_collector as ec


def kill(seq, **more):
    return {"kind": "kill", "seq": seq, "t": 10.5, "clock": 1700000000 + seq, "killer_player": "Pilot", "killer_type": "UH-1H",
            "weapon": "HYDRA_70_M151", "weapon_class": "rocket", "weapon_source": "hit", "target_type": "T-55",
            "friendly": False, "points": 10, "proposed_points": 15, **more}


class Collector(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp()); self.addCleanup(shutil.rmtree, self.dir)
        self.folder = self.dir / "Logs" / "LODP_events"; self.folder.mkdir(parents=True)
        self.store = ec.Store(self.dir / "e.db"); self.addCleanup(lambda: self.store.db.close())

    def put(self, name, *events, raw=b"", age=0):
        path = self.folder / f"{name}.jsonl"
        with open(path, "ab") as f:
            for e in events: f.write(json.dumps(e, ensure_ascii=False).encode() + b"\n")
            f.write(raw)
        if age: os.utime(path, (path.stat().st_mtime - age,) * 2)
        return path

    def count(self, table="kills"): return self.store.db.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]

    def test_events_are_stored_as_the_file_grows(self):
        self.put("a", {"kind": "session", "seq": 1, "clock": 5, "theatre": "Caucasus"}, kill(2))
        self.assertEqual(len(ec.collect(self.store, self.folder)), 1)
        self.put("a", kill(3, killer_player="Zoë"), {"kind": "end", "seq": 4, "clock": 9})
        new = ec.collect(self.store, self.folder)
        self.assertEqual([k["killer_player"] for k in new], ["Zoë"])
        self.assertEqual(self.store.db.execute("SELECT theatre, started, ended FROM sessions").fetchall(), [("Caucasus", 5, 9)])
        self.assertEqual(self.store.db.execute("SELECT player, weapon, target, kills FROM player_weapon_target WHERE player='Pilot'").fetchall(),
                         [("Pilot", "HYDRA_70_M151", "T-55", 1)])

    def test_a_half_written_line_waits(self):
        line = json.dumps(kill(1)).encode()
        self.put("a", raw=line[:30]); ec.collect(self.store, self.folder); self.assertEqual(self.count(), 0)
        self.put("a", raw=line[30:] + b"\n"); ec.collect(self.store, self.folder); self.assertEqual(self.count(), 1)

    def test_a_restart_stores_nothing_twice(self):
        self.put("a", kill(1)); ec.collect(self.store, self.folder)
        ec.collect(ec.Store(self.dir / "e.db"), self.folder); self.assertEqual(self.count(), 1)
        self.store.db.execute("UPDATE sessions SET offset=0"); self.store.db.commit()
        ec.collect(self.store, self.folder); self.assertEqual(self.count(), 1)

    def test_a_damaged_line_is_skipped(self):
        self.put("a", kill(1), raw=b'{"kind": "kill", oops\n[1]\n{"kind":"kill"}\n\xff\xfe\n'); self.put("a", kill(2))
        ec.collect(self.store, self.folder); self.assertEqual(self.count(), 2)

    def test_old_files_are_deleted_once_stored_and_the_newest_is_kept(self):
        old = self.put("a", kill(1), age=100); cut = self.put("b", kill(1), raw=b'{"half', age=50); new = self.put("c", kill(1))
        ec.collect(self.store, self.folder)
        self.assertEqual((old.exists(), cut.exists(), new.exists(), self.count()), (False, True, True, 3))

    def test_keep_leaves_files_alone(self):
        old = self.put("a", kill(1), age=100); self.put("b", kill(1))
        ec.collect(self.store, self.folder, keep=True); self.assertTrue(old.exists())

    def test_unknown_fields_and_events_do_no_harm(self):
        self.put("a", kill(1, brand_new="x"), {"kind": "flight", "seq": 2, "killer_player": "Pilot", "what": "land"})
        ec.collect(self.store, self.folder); self.assertEqual((self.count(), self.count("other_events")), (1, 1))

    def stock(self): return dict(self.store.db.execute("SELECT base||'/'||item, amount FROM stock"))

    def test_stock_keeps_only_changes_also_across_restarts(self):
        def s(seq, full, **weapon): return {"kind": "stock", "seq": seq, "clock": seq, "base": "Batumi", "full": full, "weapon": weapon, "aircraft": {}, "fuel": {"jet fuel": 900} if full else {}}
        self.put("a", s(1, True, AIM=10, MK=50), s(2, False, AIM=8), age=100); ec.collect(self.store, self.folder)
        self.assertEqual(self.stock(), {"Batumi/AIM": 8, "Batumi/MK": 50, "Batumi/jet fuel": 900}); self.assertEqual(self.count("stock_changes"), 4)
        self.put("b", s(1, True, AIM=8, MK=50)); ec.collect(self.store, self.folder); self.assertEqual(self.count("stock_changes"), 4)
        self.put("c", s(1, True, AIM=8), s(2, False, AIM=9)); ec.collect(self.store, self.folder)  # MK has run out
        self.assertEqual(self.stock()["Batumi/MK"], 0)
        self.assertEqual(self.store.db.execute("SELECT item, before, amount, at_start FROM stock_changes WHERE session_id=3 ORDER BY seq").fetchall(), [("MK", 50, 0, 1), ("AIM", 8, 9, 0)])
        self.store.db.execute("UPDATE sessions SET offset=0"); self.store.db.commit(); ec.collect(self.store, self.folder)
        self.assertEqual((self.stock()["Batumi/AIM"], self.count("stock_changes")), (9, 6))
        self.put("d", {"kind": "stock", "seq": 1, "clock": 1, "base": "Batumi", "full": True, "weapon": {"AIM": 9}}); ec.collect(self.store, self.folder)  # fuel is unlimited now
        self.assertEqual((self.stock(), self.count("stock_changes")), ({"Batumi/AIM": 9, "Batumi/MK": 0}, 6))

    def test_a_database_from_before_stock_keeps_its_records(self):
        self.put("a", kill(1)); ec.collect(self.store, self.folder)
        for name in ("stock", "stock_changes"): self.store.db.execute(f"DROP TABLE {name}")
        self.store.db.commit(); newer = ec.Store(self.dir / "e.db"); self.addCleanup(newer.db.close)
        self.assertEqual((self.count(), self.count("stock")), (1, 0))

    def test_sentences(self):
        self.assertEqual(ec.sentence(kill(1)), "Pilot used HYDRA_70_M151 to kill T-55: 10 points")
        self.assertEqual(ec.sentence(kill(1, weapon="unknown", weapon_source="none", target_player="Bo", points=None)),
                         "Pilot used an unknown weapon to kill Bo in T-55")
        self.assertEqual(ec.sentence(kill(1, killer_player=None, killer_type=None, points=None)), "An unknown killer used HYDRA_70_M151 to kill T-55")

    @unittest.skipUnless(shutil.which("lua5.1"), "needs lua5.1")
    def test_a_kill_goes_from_the_mission_script_to_the_database(self):
        """killLog.lua, with stand-in DCS events, writes a real file and the program stores it."""
        script = self.dir / "t.lua"
        script.write_text(r'''
            local M = dofile("tests/mock_dcs.lua")
            M.setMission({})
            M.useFakeFiles(); M.dirs["SG\\Logs"] = true
            M.load("dcsCommon", "cfxZones", "killPoints", "killLog")
            local p = M.addGroup({ name = "p", side = 2, category = 1, type = "UH-1H", x = 0, z = 0, player = 'A "quoted\\" \195\169' }).units[1]
            local t = M.addGroup({ name = "t", side = 1, type = "T-55", x = 0, z = 0 }).units[1]
            M.event("S_EVENT_BIRTH", p)
            M.combat("S_EVENT_SHOT", p, { weapon = M.weapon("weapons.nurs.HYDRA_70_M151", { category = 2 }) })
            M.combat("S_EVENT_KILL", p, { target = t }); M.run(5)
            M.combat("S_EVENT_MISSION_END")
            local f = M.realOpen(arg[1], "wb"); f:write(M.content[killLog.path]); f:close()''')
        subprocess.run(["lua5.1", str(script), str(self.folder / "x.jsonl")], cwd=ROOT, check=True)
        new = ec.collect(self.store, self.folder)
        self.assertEqual(ec.sentence(new[0]), 'A "quoted\\" é used HYDRA_70_M151 (worked out from shots) to kill T-55')
        self.assertEqual(self.store.db.execute("SELECT ended IS NOT NULL FROM sessions").fetchone()[0], 1)
        self.assertEqual((self.count("shots"), self.count("other_events")), (1, 1))


if __name__ == "__main__":
    unittest.main()
