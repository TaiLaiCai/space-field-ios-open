"""Exercise the production SQLite schema and statements, without emulating the Swift adapter."""
import re
import sqlite3
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
STORAGE = ROOT / "App" / "Storage"
BUILD = ROOT / ".build"
SCHEMA = (STORAGE / "Schema.sql").read_text(encoding="utf-8")
SWIFT = (STORAGE / "Database.swift").read_text(encoding="utf-8")
SQL = {
    name: multiline or single
    for name, multiline, single in re.findall(
        r'static let (\w+) = (?:"""(.*?)"""|"([^"]*)")', SWIFT, re.DOTALL
    )
}

HOME = ("A", "小屋", "", None, 0)
SAMPLE = ("B", "合成示例", "一室一厅", 360, 1)
DOOR = ("D", "A", "door", "前门", None, None, None, None, None, "")
WINDOW = ("W", "A", "window", "北窗", 1, 1, 0, None, 1, "窗台有水渍")
ROOM = ("R", "B", "room", "客厅", 4, 0, 1, 1, 0, "")


class StorageTests(unittest.TestCase):
    def connect(self):
        self.db = sqlite3.connect(self.path, isolation_level=None, timeout=0)
        self.db.execute("PRAGMA foreign_keys = ON")

    def setUp(self):
        BUILD.mkdir(exist_ok=True)
        temp = tempfile.TemporaryDirectory(dir=BUILD)
        self.addCleanup(temp.cleanup)
        self.path = Path(temp.name) / "住宅.sqlite"
        self.connect()
        self.addCleanup(lambda: self.db.close())
        self.db.executescript(f"BEGIN IMMEDIATE;\n{SCHEMA}\nCOMMIT;")

    def write(self, key, *rows):
        self.db.executemany(SQL[key], rows)

    def read(self, key):
        return self.db.execute(SQL[key]).fetchall()

    def test_empty_create_edit_reopen_delete(self):
        self.assertEqual(self.read("homes"), [])
        self.write("saveHome", HOME)
        self.write("saveSpot", DOOR, WINDOW)
        self.assertEqual(self.read("homes"), [HOME])
        self.assertEqual(self.read("spots"), [DOOR, WINDOW])
        edit = ("A", "住处 '甲'", "两室一厅", 0, 0)
        update = (*DOOR[:4], 8, None, 0, 1, None, "引号 '); DROP TABLE homes; --")
        self.write("saveHome", edit)
        self.write("saveSpot", update)
        self.write("check", ("D", "path"))
        self.db.close()
        self.connect()
        self.assertEqual(self.db.execute("PRAGMA user_version").fetchone(), (1,))
        self.assertEqual(self.read("homes"), [edit])
        self.assertEqual(self.read("spots"), [update, WINDOW])
        self.assertEqual(self.read("done"), [("D", "path")])
        self.write("deleteSpot", ("D",))
        self.assertEqual(self.read("spots"), [WINDOW])
        self.assertEqual(self.read("done"), [])
        self.write("deleteHome", ("A",))
        self.assertEqual(self.read("homes"), [])
        self.assertEqual(self.read("spots"), [])

    def test_completion_recomputed_for_all_four_issues(self):
        self.write("saveHome", HOME)
        issues = ["light", "air", "path", "damp"]
        for index, issue in enumerate(issues):
            for cleared in (None, 0):
                with self.subTest(issue=issue, cleared=cleared):
                    key = ("W", issue)
                    spot = [*WINDOW[:5], 1, 1, 1, 1, ""]
                    self.write("saveSpot", spot)
                    self.write("check", key, key)
                    spot[-1] = "复查"
                    self.write("saveSpot", spot)
                    self.assertEqual(self.read("done"), [key])
                    spot[5 + index] = cleared
                    self.write("saveSpot", spot)
                    self.assertEqual(self.read("done"), [])
                    with self.assertRaises(sqlite3.IntegrityError):
                        self.write("check", key)
                    spot[5 + index] = 1
                    self.write("saveSpot", spot)
                    self.assertEqual(self.read("done"), [])

    def test_uncheck_and_independent_actions(self):
        self.write("saveHome", HOME)
        self.write("saveSpot", WINDOW)
        self.write("check", ("W", "light"), ("W", "damp"))
        self.write("saveSpot", (*WINDOW[:8], None, WINDOW[-1]))
        self.assertEqual(self.read("done"), [("W", "light")])
        self.write("saveSpot", WINDOW)
        self.write("check", ("W", "damp"))
        self.write("uncheck", ("W", "damp"))
        self.assertEqual(self.read("done"), [("W", "light")])
        for key in (("W", "air"), ("W", "path"), ("W", "other"), ("?", "damp")):
            with self.assertRaises(sqlite3.IntegrityError):
                self.write("check", key)
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute("UPDATE completions SET issue = 'air'")

    def test_sample_isolated_removable_and_repeatable(self):
        self.write("saveHome", HOME, SAMPLE)
        self.write("saveSpot", WINDOW, ROOM)
        self.write("check", ("W", "damp"), ("R", "air"))
        for bad in ((*SAMPLE[:-1], 0), ("C", *SAMPLE[1:]), (*HOME[:-1], 1)):
            with self.assertRaises(sqlite3.IntegrityError):
                self.write("saveHome", bad)
        with self.assertRaises(sqlite3.IntegrityError):
            self.write("saveSpot", ("W", "B", *WINDOW[2:]))
        self.write("deleteHome", ("B",))
        self.assertEqual(self.read("spots"), [WINDOW])
        self.write("saveHome", SAMPLE)
        self.write("saveSpot", ROOM)
        self.assertEqual(self.read("done"), [("W", "damp")])
        self.assertEqual(self.db.execute("PRAGMA foreign_key_check").fetchall(), [])

    def test_rejected_input_leaves_original_intact(self):
        self.write("saveHome", HOME)
        self.write("saveSpot", DOOR)
        for row in (("A", " \t　", "", None, 0), (*HOME[:3], -1, 0), (*HOME[:3], 360.1, 0)):
            with self.assertRaises(sqlite3.IntegrityError):
                self.write("saveHome", row)
        for index, value in [(1, "missing"), (2, "tree"), (3, ""), (4, -1), (4, 9),
                             (4, 1.5), (5, 2), (6, -1), (7, 5), (8, "unknown")]:
            bad = list(DOOR)
            bad[index] = value
            with self.assertRaises(sqlite3.IntegrityError):
                self.write("saveSpot", bad)
        self.assertEqual(self.read("homes"), [HOME])
        self.assertEqual(self.read("spots"), [DOOR])

    def test_failed_sample_rolls_back_and_retries(self):
        self.write("saveHome", HOME)
        with self.assertRaises(sqlite3.IntegrityError), self.db:
            self.db.execute("BEGIN IMMEDIATE")
            self.write("saveHome", SAMPLE)
            self.write("saveSpot", ROOM, ("X", "B", "room", "", *ROOM[4:]))
        self.assertEqual(self.read("homes"), [HOME])
        self.assertEqual(self.read("spots"), [])
        with self.db:
            self.db.execute("BEGIN IMMEDIATE")
            self.write("saveHome", SAMPLE)
            self.write("saveSpot", ROOM)
        self.assertEqual(self.read("homes"), [HOME, SAMPLE])
        self.assertEqual(self.read("spots"), [ROOM])

    def test_locked_write_does_not_replace_data(self):
        self.write("saveHome", HOME)
        other = sqlite3.connect(self.path)
        try:
            other.execute("BEGIN IMMEDIATE")
            with self.assertRaisesRegex(sqlite3.OperationalError, "locked"):
                self.write("deleteHome", ("A",))
        finally:
            other.close()
        self.assertEqual(self.read("homes"), [HOME])
        self.write("deleteHome", ("A",))
        self.assertEqual(self.read("homes"), [])


if __name__ == "__main__":
    print("SQLite", sqlite3.sqlite_version, flush=True)
    unittest.main(verbosity=2)
