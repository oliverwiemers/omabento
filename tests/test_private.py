import json
import os
import pathlib
import subprocess
import sys
import tempfile
import time
import unittest

HELPER = pathlib.Path(__file__).parent.parent / "libexec" / "private.py"
FIT = {"config": True, "data": True, "state": True, "unsaved": True}


def ask(*arguments, given=b""):
    return subprocess.run([sys.executable, "-I", HELPER, *map(str, arguments)], input=given, capture_output=True, timeout=20)


def mode(path):
    return path.stat().st_mode & 0o777


class Private(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.home = pathlib.Path(folder.name)
        self.addCleanup(os.umask, os.umask(0o022))
        self.folders = [self.home / kind / "omabento" for kind in ("config", "data", "state")]
        self.config, self.data, self.state = self.folders

    def fill(self, path, permissions=0o644, content="x"):
        path = self.home / path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
        path.chmod(permissions)
        return path

    def close(self, **unfit):
        done = ask("close", *self.folders)
        self.assertEqual((done.returncode, json.loads(done.stdout)), (0, {**FIT, **unfit}), done.stderr)
        return done.stderr

    def write(self, path, content):
        return ask("write", path, given=content + b"\0").returncode

    def leave(self, slot, **files):
        """What the shell leaves behind, as it does: a new file with the old one's permissions."""
        path = self.state / "unsaved" / slot
        self.assertEqual(mode(path), 0o600)
        path.write_text(json.dumps({str(self.home / name): content for name, content in files.items()}))
        return path


class Close(Private):
    def test_makes_the_folders(self):
        self.assertEqual(self.close(), b"")
        self.assertEqual({mode(place) for place in (*self.folders, self.state / "unsaved")}, {0o700})
        self.assertEqual({(mode(path), path.stat().st_size) for path in (self.state / "unsaved").iterdir()}, {(0o600, 0)})

    def test_closes_what_was_there(self):
        kept = [self.fill(path, 0o664) for path in (self.config / "config.json", self.config / "snippets.json", self.state / "timer.json",
                                                    self.data / "notes/a.md", self.state / "unsaved/note")]
        kept[0].chmod(0o604)
        places = [*self.folders, self.data / "notes", self.state / "unsaved"]
        for folder in places:
            folder.chmod(0o777)
        self.close()
        self.assertEqual([mode(path) for path in places + kept], [0o700] * 5 + [0o600] * 5)

    def test_takes_old_drafts_away(self):
        names = (".omabento-0123456789abcdef", ".omabento-new_one1", ".omabento-mine.txt", "a.md")
        for folder in (self.config, self.data / "notes"):
            for name in names:
                path = self.fill(folder / name)
                if "new" not in name:
                    os.utime(path, (time.time() - 120,) * 2)
        self.close()
        self.assertEqual([sorted(os.listdir(folder)) for folder in (self.config, self.data / "notes")], [sorted(names[1:])] * 2)

    def test_changes_nothing_a_link_leads_to(self):
        inside = [self.fill("dotfiles/config.json"), self.fill("dotfiles/README"), self.fill("elsewhere/a.md")]
        theirs = self.fill("theirs.json")
        for folder in ("dotfiles", "elsewhere"):
            (self.home / folder).chmod(0o755)
        (self.home / "dotfiles/snippets.json").symlink_to(theirs)
        for link, target in ((self.config, "dotfiles"), (self.data / "notes", "elsewhere")):
            link.parent.mkdir(parents=True)
            link.symlink_to(self.home / target)
        self.close()
        self.assertEqual([mode(path) for path in (self.home / "dotfiles", self.home / "elsewhere", theirs)], [0o755, 0o755, 0o644])
        # Omabento's own file is closed wherever its folder is.
        self.assertEqual([mode(path) for path in inside], [0o600, 0o644, 0o644])

    def test_says_where_nothing_may_be_saved(self):
        self.fill("data")
        self.assertIn(b"data", self.close(data=False))
        for folder, unfit in ((self.config, {"config": False}), (self.state, {"state": False, "unsaved": False})):
            with self.subTest(folder=folder.parent.name):
                folder.rename(self.home / "shared")
                (self.home / "shared").chmod(0o777)
                folder.symlink_to(self.home / "shared")
                self.close(data=False, **unfit)
                (self.home / "shared").chmod(0o755)
                self.close(data=False)
                folder.unlink()
                (self.home / "shared").rename(folder)

    def test_notes_others_can_write_to(self):
        (self.home / "shared").mkdir()
        (self.home / "shared").chmod(0o775)
        self.data.mkdir(parents=True)
        (self.data / "notes").symlink_to(self.home / "shared")
        self.close(data=False)
        (self.data / "notes").unlink()
        self.fill(self.data / "notes")
        self.close(data=False)

    def test_waiting_room_is_its_own(self):
        (self.home / "elsewhere").mkdir()
        self.state.mkdir(parents=True)
        (self.state / "unsaved").symlink_to(self.home / "elsewhere")
        self.close(unsaved=False)
        self.assertEqual(os.listdir(self.home / "elsewhere"), [])

    def test_a_slot_that_is_a_link(self):
        theirs = self.fill("theirs")
        (self.state / "unsaved").mkdir(parents=True)
        (self.state / "unsaved/note").symlink_to(theirs)
        self.close(unsaved=False)
        self.assertEqual((theirs.read_text(), mode(theirs)), ("x", 0o644))


class Write(Private):
    def test_writes_a_private_file(self):
        path = self.home / "espanso/match/omabento.yml"
        self.assertEqual(self.write(path, "Grüße\n".encode()), 0)
        self.assertEqual((path.read_text(), mode(path)), ("Grüße\n", 0o600))
        path.chmod(0o644)
        self.assertEqual(self.write(path, b"new"), 0)
        self.assertEqual((path.read_text(), mode(path)), ("new", 0o600))
        self.assertEqual(os.listdir(path.parent), [path.name])

    def test_is_private_before_anything_is_in_it(self):
        path = self.home / "snippets.json"
        writing = subprocess.Popen([sys.executable, "-I", HELPER, "write", path], stdin=subprocess.PIPE)
        self.addCleanup(lambda: (writing.kill(), writing.wait()))
        writing.stdin.write(b"x" * 5_000_000 + b"\0")
        seen = set()
        writing.stdin.close()
        while writing.poll() is None:
            for name in os.listdir(self.home):
                try:
                    seen.add(mode(self.home / name))
                except FileNotFoundError:
                    pass
        self.assertEqual((writing.returncode, mode(path)), (0, 0o600))
        self.assertLessEqual(seen, {0o600})

    def test_only_closes_a_file_that_is_right(self):
        path = self.fill("omabento.yml")
        before = path.stat()
        self.assertEqual(self.write(path, b"x"), 0)
        self.assertEqual((path.stat().st_ino, path.stat().st_mtime_ns, mode(path)), (before.st_ino, before.st_mtime_ns, 0o600))

    def test_keeps_a_link_to_the_file(self):
        real = self.fill("dotfiles/snippets.json")
        link = self.home / "snippets.json"
        link.symlink_to(real)
        self.assertEqual(self.write(link, b"new"), 0)
        self.assertTrue(link.is_symlink())
        self.assertEqual((real.read_text(), mode(real)), ("new", 0o600))

    def test_not_where_others_can_write(self):
        path = self.fill("shared/snippets.json")
        for permissions in (0o777, 0o775, 0o757):
            path.parent.chmod(permissions)
            self.assertEqual(self.write(path, b"new"), 1)
        path.parent.chmod(0o755)
        self.assertEqual((path.read_text(), os.listdir(path.parent)), ("x", [path.name]))

    def test_not_what_was_cut_short(self):
        path = self.fill("note.md")
        for given in (b"", b"half a no"):
            self.assertEqual(ask("write", path, given=given).returncode, 1)
        self.assertEqual(path.read_text(), "x")
        self.assertEqual((self.write(path, b""), path.read_text()), (0, ""))

    def test_failing_leaves_nothing_behind(self):
        (self.home / "folder").mkdir()
        self.assertEqual(self.write(self.home / "folder", b"x"), 1)
        self.assertEqual((os.listdir(self.home), ask("nonsense").returncode), (["folder"], 2))


class Deliver(Private):
    def setUp(self):
        super().setUp()
        self.close()

    def test_brings_what_was_left(self):
        for verb in ("deliver", "close"):
            with self.subTest(verb=verb):
                slots = [self.leave("note", **{f"data/omabento/notes/{verb}.md": "Grüße\ud800"}),
                         self.leave("config", **{"config/omabento/config.json": verb})]
                self.assertEqual(ask(verb, *self.folders).stderr, b"")
                note = self.data / "notes" / f"{verb}.md"
                self.assertEqual((note.read_text(), mode(note)), ("Grüße?", 0o600))
                self.assertEqual((self.config / "config.json").read_text(), verb)
                self.assertEqual([(slot.stat().st_size, mode(slot)) for slot in slots], [(0, 0o600)] * 2)

    def test_not_over_something_newer(self):
        path = self.fill(self.config / "config.json", content="by hand")
        slot = self.leave("config", **{"config/omabento/config.json": "older"})
        os.utime(slot, (time.time() - 60,) * 2)
        ask("deliver", *self.folders)
        self.assertEqual((path.read_text(), slot.stat().st_size), ("by hand", 0))

    def test_only_files_of_its_own(self):
        others = ("config/other.json", "config/omabento/other.json", "data/omabento/notes/a.sh", "data/omabento/notes/../../../b.md", "c.md")
        self.leave("note", **{name: "x" for name in others})
        ask("deliver", *self.folders)
        self.assertEqual([name for name in others if (self.home / name).exists()], [])

    def test_keeps_what_finds_no_place(self):
        slot = self.leave("note", **{"data/omabento/notes/a.md": "words"})
        self.data.rename(self.home / "shared")
        self.data.symlink_to(self.home / "shared")
        (self.home / "shared/notes").mkdir()
        (self.home / "shared/notes").chmod(0o777)
        self.assertIn(b"a.md", ask("deliver", *self.folders).stderr)
        self.assertIn("words", slot.read_text())
        # At the next start, notes/ has been closed, and it finds one.
        self.close()
        self.assertEqual(((self.data / "notes/a.md").read_text(), slot.stat().st_size), ("words", 0))

    def test_nonsense_harms_nothing(self):
        for content in ("{", "[]", '{"a": 1}', '"x"'):
            (self.state / "unsaved/note").write_text(content)
            self.assertEqual((ask("deliver", *self.folders).returncode, os.listdir(self.data)), (0, []))


if __name__ == "__main__":
    unittest.main()
