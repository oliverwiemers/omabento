import errno
import importlib.machinery
import importlib.util
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import time
import unittest

SLOTS = ("config", "snippets", "timer", "shelf", "note", "added")
HELPER = pathlib.Path(__file__).parent.parent / "libexec" / "private.py"
FIT = {"config": True, "data": True, "state": True, "unsaved": True, "kept": []}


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

    def send(self, path, text, *over):
        """How it ended, and where it went if not where it was to go."""
        done = ask("write", *self.folders, given=json.dumps({str(path): {"text": text, "over": over}}).encode() + b"\0")
        return done.returncode, json.loads(done.stdout or "null")

    def write(self, path, text):
        """Over whatever is there."""
        return self.send(path, text, path.read_text() if path.is_file() else "")[0]

    def leave(self, slot, name, text, *over):
        """What the shell leaves behind, as it does: a new file with the old one's permissions."""
        path = self.state / "unsaved" / slot
        self.assertEqual(mode(path), 0o600)
        path.write_text(json.dumps({str(self.home / name): {"text": text, "over": over}}))
        return path

    def waiting(self):
        """What is in unsaved/, but for empty slots."""
        return sorted(path.name for path in (self.state / "unsaved").iterdir() if path.stat().st_size or path.name not in SLOTS)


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
        self.assertEqual(self.write(path, "Grüße\n"), 0)
        self.assertEqual((path.read_text(), mode(path)), ("Grüße\n", 0o600))
        path.chmod(0o644)
        self.assertEqual(self.write(path, "new"), 0)
        self.assertEqual((path.read_text(), mode(path)), ("new", 0o600))
        self.assertEqual(os.listdir(path.parent), [path.name])

    def test_is_private_before_anything_is_in_it(self):
        path = self.home / "snippets.json"
        writing = subprocess.Popen([sys.executable, "-I", HELPER, "write", *self.folders], stdin=subprocess.PIPE)
        self.addCleanup(lambda: (writing.kill(), writing.wait()))
        writing.stdin.write(json.dumps({str(path): {"text": "x" * 5_000_000, "over": []}}).encode() + b"\0")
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
        self.assertEqual(self.send(path, "x"), (0, None))
        self.assertEqual((path.stat().st_ino, path.stat().st_mtime_ns, mode(path)), (before.st_ino, before.st_mtime_ns, 0o600))

    def test_keeps_a_link_to_the_file(self):
        real = self.fill("dotfiles/snippets.json")
        link = self.home / "snippets.json"
        link.symlink_to(real)
        self.assertEqual(self.write(link, "new"), 0)
        self.assertTrue(link.is_symlink())
        self.assertEqual((real.read_text(), mode(real)), ("new", 0o600))

    def test_not_where_others_can_write(self):
        path = self.fill("shared/snippets.json")
        for permissions in (0o777, 0o775, 0o757):
            path.parent.chmod(permissions)
            self.assertEqual(self.write(path, "new"), 1)
        path.parent.chmod(0o755)
        self.assertEqual((path.read_text(), os.listdir(path.parent)), ("x", [path.name]))

    def test_not_what_was_cut_short(self):
        path = self.fill("note.md")
        whole = json.dumps({str(path): {"text": "half a note", "over": ["x"]}}).encode()
        for given in (b"", b"\0", whole, whole[:-9] + b"\0", b"{}\0"):
            self.assertEqual(ask("write", *self.folders, given=given).returncode, 1)
        self.assertEqual(path.read_text(), "x")
        self.assertEqual((self.write(path, ""), path.read_text()), (0, ""))

    def test_failing_leaves_nothing_behind(self):
        (self.home / "folder").mkdir()
        self.assertEqual(self.write(self.home / "folder", "x"), 3)
        (self.home / "folder").chmod(0o500)
        self.assertEqual(self.write(self.home / "folder/a.md", "x"), 1)
        self.assertEqual((os.listdir(self.home), os.listdir(self.home / "folder"), ask("nonsense").returncode), (["folder"], [], 2))


class Conflict(Private):
    """Someone else has written to a file since the text for it was begun."""

    def setUp(self):
        super().setUp()
        self.close()
        self.note = self.data / "notes/a.md"
        self.settings = self.config / "config.json"

    def test_replaces_only_what_it_was_made_from(self):
        for number, there in enumerate(("begun", "sent before", "", "begun\n", "beg", "theirs")):
            with self.subTest(there=there):
                path = self.fill(self.data / f"notes/{number}.md", content=there)
                known = there in ("begun", "sent before")
                other = self.data / f"notes/{number} (2).md"
                self.assertEqual(self.send(path, "mine", "begun", "sent before"), (0, None) if known else (3, str(other)))
                self.assertEqual((path.read_text(), other.exists()), ("mine", False) if known else (there, True))
                self.assertFalse(other.exists() and (other.read_text(), mode(other)) != ("mine", 0o600))

    def test_when_does_not_matter(self):
        for verb in ("deliver", "close"):
            for moment in (-100_000, -1, 0, 1, 1.9, 5, 100_000):
                with self.subTest(verb=verb, moment=moment):
                    self.fill(self.settings, content="theirs")
                    slot = self.leave("config", "config/omabento/config.json", "mine", "begun")
                    left = slot.stat().st_mtime + moment
                    os.utime(self.settings, (left, left))
                    self.assertEqual(ask(verb, *self.folders).stderr, b"")
                    self.assertEqual((self.settings.read_text(), self.waiting()), ("theirs", ["config.json"]))
                    copy = self.state / "unsaved/config.json"
                    self.assertEqual((copy.read_text(), mode(copy)), ("mine", 0o600))
                    copy.unlink()

    def test_without_a_file_nothing_is_lost(self):
        self.assertEqual(self.send(self.note, "mine", "begun"), (0, None))
        self.assertEqual(self.note.read_text(), "mine")

    def test_the_same_from_both_is_none(self):
        self.fill(self.note, content="alike")
        self.assertEqual(self.send(self.note, "alike", "begun"), (0, None))
        self.assertEqual((os.listdir(self.note.parent), mode(self.note)), (["a.md"], 0o600))

    def test_copies_never_replace_one_another(self):
        self.fill(self.note, content="theirs")
        self.fill(self.data / "notes/a (2).md", content="another")
        names = [self.send(self.note, text, "begun")[1] for text in ("one", "two", "one")]
        self.assertEqual([os.path.basename(name) for name in names], ["a (3).md", "a (4).md", "a (3).md"])
        self.assertEqual([(self.data / f"notes/a{number}.md").read_text() for number in ("", " (2)", " (3)", " (4)")],
                         ["theirs", "another", "one", "two"])
        self.fill(self.settings, content="theirs")
        for text in ("one", "two"):
            self.assertEqual(self.send(self.settings, text, "begun")[0], 3)
        # The box says so until the user has had a look.
        self.close(kept=[str(self.state / "unsaved" / name) for name in ("config (2).json", "config.json")])
        self.assertEqual((self.state / "unsaved/config (2).json").read_text(), "two")

    def test_a_copy_can_go_on_being_written(self):
        self.fill(self.settings, content="theirs")
        copy = pathlib.Path(self.send(self.settings, "one", "begun")[1])
        self.leave("config", copy, "one and two", "one")
        self.close(kept=[str(copy)])
        self.assertEqual(copy.read_text(), "one and two")

    def test_long_names(self):
        for name in ("ä" * 125, "n" * 197):
            path = self.fill(self.data / f"notes/{name}.md", content="theirs")
            code, other = self.send(path, "mine", "begun")
            self.assertEqual((code, pathlib.Path(other).read_text(), path.read_text()), (3, "mine", "theirs"))
            # As tools/notes/Model.js will have them.
            self.assertRegex(os.path.basename(other), r"^[^/]{1,200}\.md$")

    def test_what_is_no_text(self):
        # Each as Qt reads it: a mark at the start is gone, and what is broken replaced.
        for there, read in ((b"\xef\xbb\xbfa", "a"), (b"a\xffb", "a\ufffdb"), (b"a\xe2\x82b", "a\ufffd\ufffdb"), (b"a?", "a\ud800")):
            with self.subTest(there=there):
                self.note.parent.mkdir(exist_ok=True)
                self.note.write_bytes(there)
                self.assertEqual((self.send(self.note, "mine", read), self.note.read_text()), ((0, None), "mine"))

    def test_what_cannot_be_read_is_not_replaced(self):
        self.fill(self.note, 0, "theirs")
        self.assertEqual(self.send(self.note, "mine", "")[0], 3)
        self.note.chmod(0o600)
        self.assertEqual(self.note.read_text(), "theirs")

    def test_files_of_others_have_no_copy(self):
        path = self.fill("espanso/match/omabento.yml", content="theirs")
        self.assertEqual(self.send(path, "mine", "begun"), (3, ""))
        self.assertEqual((path.read_text(), os.listdir(path.parent), self.waiting()), ("theirs", ["omabento.yml"], []))


class Meanwhile(unittest.TestCase):
    """Someone else writes in the very moment the file is replaced."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = pathlib.Path(folder.name) / "a.md"
        self.path.write_text("begun")
        # Afresh each time, as some of it is replaced.
        spec = importlib.util.spec_from_loader("private", importlib.machinery.SourceFileLoader("private", str(HELPER)))
        self.private = importlib.util.module_from_spec(spec)
        sys.dont_write_bytecode = True
        spec.loader.exec_module(self.private)
        self.move = self.private.move

    def theirs(self, text):
        new = self.path.with_name("new")
        new.write_text(text)
        new.replace(self.path)

    def before_each(self, *actions):
        """Each is done right before one more step."""
        waiting = list(actions)

        def move(*how):
            if waiting:
                waiting.pop(0)()
            self.move(*how)

        self.private.move = move
        self.addCleanup(lambda: self.assertEqual(waiting, []))

    def ends(self, there, changed=True):
        if changed:
            with self.assertRaises(self.private.Changed):
                self.private.write(str(self.path), b"mine", [b"begun"])
        else:
            self.private.write(str(self.path), b"mine", [b"begun"])
        self.assertEqual((os.listdir(self.path.parent), self.path.read_text()), (["a.md"], there))

    def test_nobody(self):
        self.before_each(lambda: None)
        self.ends("mine", changed=False)

    def test_a_new_file(self):
        self.before_each(lambda: self.theirs("theirs"))
        self.ends("theirs")

    def test_in_the_same_file(self):
        self.before_each(lambda: self.path.write_text("theirs"))
        self.ends("theirs")

    def test_again_and_again(self):
        self.before_each(*(lambda text=text: self.theirs(text) for text in ("one", "two", "three")))
        self.ends("three")

    def test_deleted(self):
        self.before_each(self.path.unlink)
        self.ends("mine", changed=False)
        self.path.write_text("begun")
        self.before_each(lambda: self.theirs("theirs"), self.path.unlink)
        self.ends("theirs")

    def test_made_where_there_was_none(self):
        self.path.unlink()
        self.before_each(lambda: None, lambda: self.theirs("theirs"))
        self.ends("theirs")

    def test_where_names_cannot_be_exchanged(self):
        def cannot(*_):
            raise OSError(errno.EINVAL, "")

        self.private.move = cannot
        self.ends("mine", changed=False)
        self.theirs("theirs")
        self.ends("theirs")
        with self.assertRaises(self.private.Changed):
            self.private.write(str(self.path), b"mine")
        self.path.unlink()
        self.private.write(str(self.path), b"new")
        self.assertEqual(self.path.read_text(), "new")


class Deliver(Private):
    def setUp(self):
        super().setUp()
        self.close()

    def test_brings_what_was_left(self):
        for verb in ("deliver", "close"):
            with self.subTest(verb=verb):
                slots = [self.leave("note", f"data/omabento/notes/{verb}.md", "Grüße\ud800"),
                         self.leave("config", "config/omabento/config.json", verb, "", "deliver")]
                self.assertEqual(ask(verb, *self.folders).stderr, b"")
                note = self.data / "notes" / f"{verb}.md"
                self.assertEqual((note.read_text(), mode(note)), ("Grüße?", 0o600))
                self.assertEqual((self.config / "config.json").read_text(), verb)
                self.assertEqual([(slot.stat().st_size, mode(slot)) for slot in slots], [(0, 0o600)] * 2)

    def test_only_files_of_its_own(self):
        others = ("config/other.json", "config/omabento/other.json", "data/omabento/notes/a.sh", "data/omabento/notes/../../../b.md",
                  "state/omabento/unsaved/other.json", "c.md")
        for name in others:
            self.leave("note", name, "x")
            ask("deliver", *self.folders)
        self.assertEqual([name for name in others if (self.home / name).exists()], [])

    def test_keeps_what_finds_no_place(self):
        self.data.rename(self.home / "shared")
        self.data.symlink_to(self.home / "shared")
        (self.home / "shared/notes").mkdir()
        (self.home / "shared/notes").chmod(0o777)
        # Not even what the next shell leaves takes its place.
        for text in ("words", "more words"):
            slot = self.leave("note", "data/omabento/notes/a.md", text)
            for _ in range(2):
                self.assertIn(b"a.md", ask("deliver", *self.folders).stderr)
            self.assertEqual(slot.stat().st_size, 0)
        self.assertRegex(" ".join(self.waiting()), r"^left-\w{16} left-\w{16}$")
        self.assertEqual({mode(self.state / "unsaved" / name) for name in self.waiting()}, {0o600})
        # At the next start, notes/ has been closed, and it finds one.
        self.close()
        self.assertEqual({path.read_text() for path in (self.data / "notes").iterdir()}, {"words", "more words"})
        self.assertEqual(self.waiting(), [])

    def test_only_what_found_no_place_waits(self):
        (self.home / "shared").mkdir(0o777)
        (self.home / "shared").chmod(0o777)
        (self.data / "notes").symlink_to(self.home / "shared")
        slot = self.state / "unsaved/note"
        slot.write_text(json.dumps({str(path): {"text": "mine", "over": []} for path in (self.config / "config.json", self.data / "notes/a.md")}))
        ask("deliver", *self.folders)
        # Changed since, it must not come back as a copy.
        (self.config / "config.json").write_text("later")
        (self.home / "shared").chmod(0o700)
        self.close()
        self.assertEqual(((self.data / "notes/a.md").read_text(), (self.config / "config.json").read_text(), self.waiting()), ("mine", "later", []))

    def test_from_a_version_that_did_not_say_over_what(self):
        there = self.fill(self.data / "notes/a.md", content="there")
        for path in (there, there.with_name("b.md")):
            (self.state / "unsaved/note").write_text(json.dumps({str(path): "mine"}))
            self.close()
        self.assertEqual({path.name: path.read_text() for path in there.parent.iterdir()}, {"a.md": "there", "a (2).md": "mine", "b.md": "mine"})

    def test_nonsense_harms_nothing(self):
        path = str(self.data / "notes/a.md")
        for content in ("{", "[]", '{"a": 1}', '"x"', *(json.dumps(entry) for entry in (
                {path: {}}, {path: {"text": 1, "over": []}}, {path: {"text": "x", "over": None}}, {path: {"text": "x", "over": [1]}},
                {path[:-3] + "\0.md": {"text": "x", "over": []}}, {path[:-3] + "\ud800.md": {"text": "x", "over": []}}, {"notes/a.md": "x"}))):
            with self.subTest(content=content):
                (self.state / "unsaved/note").write_text(content)
                done = ask("deliver", *self.folders)
                self.assertEqual((done.returncode, done.stderr, os.listdir(self.data)), (0, b"", []))


if __name__ == "__main__":
    unittest.main()
