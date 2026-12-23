import os
import pathlib
import subprocess
import sys
import tempfile
import unittest

HELPER = pathlib.Path(__file__).parent.parent / "libexec" / "private.py"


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

    def fill(self, name, permissions=0o644):
        path = self.home / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("x")
        path.chmod(permissions)
        return path

    def test_makes_the_folders(self):
        places = [self.home / name for name in ("config/omabento", "data/omabento")]
        done = ask("close", *places)
        self.assertEqual((done.returncode, done.stderr), (0, b""))
        self.assertEqual([mode(place) for place in places], [0o700, 0o700])

    def test_closes_what_was_there(self):
        kept = [self.fill("omabento/" + name, 0o664) for name in ("config.json", "snippets.json", "notes/a.md")]
        kept[0].chmod(0o604)
        place = self.home / "omabento"
        for folder in (place, place / "notes"):
            folder.chmod(0o777)
        self.assertEqual(ask("close", place).stderr, b"")
        self.assertEqual([mode(path) for path in (place, place / "notes", *kept)], [0o700, 0o700, 0o600, 0o600, 0o600])

    def test_changes_nothing_a_link_leads_to(self):
        inside = [self.fill("dotfiles/config.json"), self.fill("dotfiles/README"), self.fill("elsewhere/a.md")]
        theirs = self.fill("theirs.json")
        for folder in ("dotfiles", "elsewhere"):
            (self.home / folder).chmod(0o755)
        (self.home / "dotfiles/snippets.json").symlink_to(theirs)
        (self.home / "dotfiles/notes").symlink_to(self.home / "elsewhere")
        (self.home / "omabento").symlink_to(self.home / "dotfiles")
        self.assertEqual(ask("close", self.home / "omabento").stderr, b"")
        self.assertEqual([mode(path) for path in (self.home / "dotfiles", self.home / "elsewhere", theirs)], [0o755, 0o755, 0o644])
        # Omabento's own file is closed wherever its folder is.
        self.assertEqual([mode(path) for path in inside], [0o600, 0o644, 0o644])

    def test_goes_on_after_a_folder_it_cannot_make(self):
        self.fill("blocked")
        done = ask("close", self.home / "blocked/omabento", self.home / "state")
        self.assertEqual(done.returncode, 0)
        self.assertIn(b"blocked", done.stderr)
        self.assertEqual(mode(self.home / "state"), 0o700)

    def test_writes_a_private_file(self):
        path = self.home / "espanso/match/omabento.yml"
        self.assertEqual(ask("write", path, given="Grüße\n".encode()).returncode, 0)
        self.assertEqual((path.read_text(), mode(path)), ("Grüße\n", 0o600))
        path.chmod(0o644)
        self.assertEqual(ask("write", path, given=b"new").returncode, 0)
        self.assertEqual((path.read_text(), mode(path)), ("new", 0o600))
        self.assertEqual(os.listdir(path.parent), [path.name])

    def test_is_private_before_anything_is_in_it(self):
        path = self.home / "snippets.json"
        writing = subprocess.Popen([sys.executable, "-I", HELPER, "write", path], stdin=subprocess.PIPE)
        self.addCleanup(lambda: (writing.kill(), writing.wait()))
        writing.stdin.write(b"x" * 5_000_000)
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
        self.assertEqual(ask("write", path, given=b"x").returncode, 0)
        self.assertEqual((path.stat().st_ino, path.stat().st_mtime_ns, mode(path)), (before.st_ino, before.st_mtime_ns, 0o600))

    def test_keeps_a_link_to_the_file(self):
        real = self.fill("dotfiles/snippets.json")
        link = self.home / "snippets.json"
        link.symlink_to(real)
        self.assertEqual(ask("write", link, given=b"new").returncode, 0)
        self.assertTrue(link.is_symlink())
        self.assertEqual((real.read_text(), mode(real)), ("new", 0o600))

    def test_failing_leaves_nothing_behind(self):
        (self.home / "folder").mkdir()
        self.assertEqual(ask("write", self.home / "folder", given=b"x").returncode, 1)
        self.assertEqual((os.listdir(self.home), ask("nonsense").returncode), (["folder"], 2))


if __name__ == "__main__":
    unittest.main()
