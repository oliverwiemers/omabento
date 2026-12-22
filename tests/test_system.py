import importlib.util
import io
import os
import pathlib
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

HELPER = pathlib.Path(__file__).parent.parent / "libexec" / "system.py"
spec = importlib.util.spec_from_file_location("system", HELPER)
system = importlib.util.module_from_spec(spec)
spec.loader.exec_module(system)


def fill(path, size=5000):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"x" * size)
    return path


class Home(unittest.TestCase):
    """Every test here has a home of its own."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.home = pathlib.Path(folder.name)
        patches = [mock.patch.object(system, "HOME", folder.name), mock.patch.dict(os.environ)]
        for patch in patches:
            patch.start()
            self.addCleanup(patch.stop)
        for name in [name for name in os.environ if name.startswith("XDG_")]:
            del os.environ[name]


class Files(Home):
    def test_describes(self):
        path = str(fill(self.home / "a b.txt", 7))
        self.assertEqual({**system.describe(path), "modified": 0},
                         {"path": path, "exists": True, "directory": False, "size": 7, "modified": 0})
        self.assertTrue(system.describe(str(self.home))["directory"])
        self.assertFalse(system.describe(path + "x")["exists"])


class Cleanup(Home):
    def test_lists_and_deletes_a_cache(self):
        fill(self.home / ".cache/one/deep/file")
        fill(self.home / ".cache/loose file")
        (self.home / ".cache/link").symlink_to(self.home)
        self.assertEqual([name for name, _ in system.caches()], ["one"])
        result = system.clean("cache:one")
        self.assertEqual(result["result"], "ok")
        self.assertGreater(result["freed"], 0)
        self.assertEqual(sorted(os.listdir(self.home / ".cache")), ["link", "loose file"])

    def test_deletes_what_is_read_only(self):
        elsewhere = fill(self.home / "work/file").parent
        elsewhere.chmod(0o750)
        inner = fill(self.home / ".cache/one/locked/deeper/file").parent
        (inner / "link").symlink_to(elsewhere)
        for folder in (inner, inner.parent, inner.parent.parent):
            folder.chmod(0o500)
        self.assertEqual(system.clean("cache:one")["result"], "ok")
        self.assertEqual(elsewhere.stat().st_mode & 0o777, 0o750)

    def test_stays_inside_the_cache(self):
        kept = fill(self.home / "work/file")
        (self.home / ".cache").mkdir()
        (self.home / ".cache/link").symlink_to(self.home / "work")
        for name in ["../work", "..", ".", "", "link", "absent", "/etc"]:
            self.assertEqual(system.clean("cache:" + name), {"result": "gone"}, name)
        self.assertEqual(system.clean("nonsense"), {"result": "gone"})
        self.assertTrue(kept.exists())

    def test_a_link_inside_goes_without_its_target(self):
        kept = fill(self.home / "work/file")
        fill(self.home / ".cache/one/file")
        (self.home / ".cache/one/link").symlink_to(self.home / "work")
        self.assertEqual(system.clean("cache:one")["result"], "ok")
        self.assertTrue(kept.exists())

    def test_leaves_a_cache_in_use(self):
        path = fill(self.home / ".cache/one/file")
        with path.open() as handle:
            holder = subprocess.Popen(["sleep", "60"], stdin=handle)
        self.addCleanup(lambda: (holder.kill(), holder.wait()))
        deadline = time.monotonic() + 5
        while system.in_use(str(self.home / ".cache")).get("one") != "sleep":
            self.assertLess(time.monotonic(), deadline)
        self.assertEqual(system.clean("cache:one"), {"result": "busy", "by": "sleep"})
        self.assertTrue(path.exists())

    def test_never_reaches_into_a_mounted_drive(self):
        file = fill(self.home / ".cache/one/my drive/file")
        trashed = fill(self.home / ".local/share/Trash/files/old/drive/file")
        home = os.path.realpath(self.home)
        table = "".join(f"30 20 0:50 / {home}/{path} rw shared:1 - fuse.rclone cloud: rw\n"
                        for path in (".cache/one/my\\040drive", ".local/share/Trash/files/old/drive"))
        read = open
        with mock.patch.object(system, "open", create=True, side_effect=lambda path, *rest, **more: (
                io.StringIO(table) if path == "/proc/self/mountinfo" else read(path, *rest, **more))):
            self.assertEqual(system.clean("cache:one"), {"result": "busy", "by": "fuse.rclone"})
            self.assertFalse(system.delete_tree(str(self.home / ".cache/one")))
            self.assertEqual(system.clean("trash")["result"], "partly")
        self.assertTrue(file.exists() and trashed.exists())

    def test_empties_the_trash_and_nothing_else(self):
        trash = self.home / ".local/share/Trash"
        kept = fill(self.home / "work/file")
        fill(trash / "files/folder/file")
        fill(trash / "info/folder.trashinfo")
        fill(trash / "directorysizes")
        (trash / "files/link").symlink_to(self.home / "work")
        self.assertEqual(system.clean("trash")["result"], "ok")
        self.assertEqual(sorted(str(path.relative_to(trash)) for path in trash.rglob("*")), ["files", "info"])
        self.assertTrue(kept.exists())

    def test_counts_only_closed_old_journals(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(system, "JOURNAL", folder):
            old = time.time() - 20 * 86400
            for name, when in [("system@a.journal", old), ("system.journal", old), ("user@b.journal", time.time())]:
                os.utime(fill(pathlib.Path(folder) / "id" / name), (when, when))
            self.assertEqual(system.old_journals(), (pathlib.Path(folder) / "id/system@a.journal").stat().st_blocks * 512)

    def test_spares_orphans_the_system_needs(self):
        said = {"-Qtdq": "left\nlinux-old\n", "-Rs": "left\nmesa\n"}
        with mock.patch.object(system, "run", side_effect=lambda command: mock.Mock(stdout=said[command[1]], stderr="", returncode=0)) as run, \
                mock.patch.object(system, "omarchy_defaults", return_value=set()):
            self.assertEqual(system.orphans(), [])
            self.assertNotIn("linux-old", run.call_args.args[0])
            said["-Rs"] = "left\nleftlib\n"
            self.assertEqual(system.orphans(), ["left", "leftlib"])

    def test_privileged_steps_are_plain_commands(self):
        asked = []
        with mock.patch.object(system, "as_root", side_effect=lambda command: asked.append(command) or {"result": "ok"}), \
                mock.patch.object(system, "cached_packages", return_value={"a": 5}), \
                mock.patch.object(system, "orphans", return_value=["left", "over"]), \
                mock.patch.object(system, "package_size", return_value=3):
            self.assertEqual(system.clean("packages"), {"result": "ok", "freed": 5})
            system.clean("uninstalled")
            self.assertEqual(system.clean("orphans"), {"result": "ok", "freed": 6})
            system.clean("journal")
        self.assertEqual(asked, [["/usr/bin/paccache", "-r", "-k2"], ["/usr/bin/paccache", "-r", "-uk0"],
                                 ["/usr/bin/pacman", "-Rn", "--noconfirm", "--", "left", "over"],
                                 ["/usr/bin/journalctl", "--vacuum-time=14d"]])


class Packages(Home):
    LAUNCHER = "[Desktop Entry]\nName=Brave\nStartupWMClass=brave-browser\nExec=brave %U\n[Desktop Action x]\nName=New Window\n"

    def test_reads_pacmans_files(self):
        path = self.home / "desc"
        path.write_text("%NAME%\nfolio\n\n%DEPENDS%\nglib2\nqt6-base>=6\n\n%SIZE%\n12\n")
        self.assertEqual(system.fields(path), {"NAME": ["folio"], "DEPENDS": ["glib2", "qt6-base>=6"], "SIZE": ["12"]})
        self.assertEqual(system.fields(self.home / "none"), {})

    def test_guards_what_the_system_needs(self):
        for name in ["linux", "linux-omarchy", "amd-ucode", "systemd-libs", "sudo", "omarchy", "omarchy-boot", "pipewire"]:
            self.assertEqual(system.guard(name, set()), "system", name)
        self.assertEqual(system.guard("folio", {"folio"}), "omarchy")
        self.assertEqual(system.guard("brave-bin", {"folio"}), "")

    def names(self, package, files, url=""):
        return system.names_of({"NAME": [package], "URL": [url]}, files, self.home)

    def test_finds_leftovers(self):
        launcher = self.home / "usr/share/applications/brave-browser.desktop"
        launcher.parent.mkdir(parents=True)
        launcher.write_text(self.LAUNCHER)
        names, vendors = self.names("brave-bin", ["usr/bin/brave", "usr/share/applications/brave-browser.desktop"],
                                    "https://brave.com")
        self.assertEqual(names, {"brave-bin", "brave", "brave-browser"})
        found = [".config/BraveSoftware/Brave-Browser", ".config/brave-flags.conf", ".cache/BraveSoftware/Brave-Browser",
                 ".config/autostart/brave-browser.desktop", ".local/share/brave", ".brave"]
        for path in found + [".config/bravery/x", ".config/BraveSoftware/Other", ".config/omarchy/brave", "brave"]:
            fill(self.home / path / "file")
        rows = system.leftovers(names, vendors, set())
        self.assertEqual({row["path"].removeprefix(f"{self.home}/") for row in rows}, set(found))
        self.assertEqual({row["kind"] for row in rows if "share" in row["path"] or row["path"].endswith("/.brave")}, {"data"})

    def test_a_shared_name_is_left_alone(self):
        fill(self.home / ".config/claude/file")
        fill(self.home / ".config/claude/claude-code/file")
        names, vendors = self.names("claude-code", ["usr/bin/claude"])
        self.assertEqual(system.leftovers(names, vendors, {"claude-desktop", "claude"}), [])
        self.assertEqual(len(system.leftovers(names, vendors, set())), 1)

    def test_common_names_say_nothing(self):
        names, _ = self.names("python", ["usr/bin/python"] + [f"usr/bin/tool{i}" for i in range(9)])
        self.assertEqual(names, set())

    def test_the_vendor_opens_its_folder(self):
        fill(self.home / ".config/mozilla/firefox/file")
        names, vendors = self.names("firefox", ["usr/bin/firefox"], "https://www.mozilla.org/firefox/")
        self.assertEqual([row["path"] for row in system.leftovers(names, vendors, set())],
                         [str(self.home / ".config/mozilla/firefox")])

    def uninstall(self, chosen, outcome="ok", **changes):
        agreed = {"running": [], "leftovers": [{"path": "/a"}, {"path": "/b"}], **changes}
        done = []
        with mock.patch.object(system, "plan", return_value=agreed), \
                mock.patch.object(system, "as_root", side_effect=lambda command: done.append(command) or {"result": outcome}), \
                mock.patch.object(system, "run", side_effect=lambda command: done.append(command) or mock.Mock(returncode=0)):
            return system.uninstall("x", chosen), done

    def test_only_planned_leftovers_go(self):
        result, done = self.uninstall(["/a", "/etc"])
        self.assertEqual(result, {"result": "ok", "trashed": 1, "kept": []})
        self.assertEqual(done, [["/usr/bin/pacman", "-Rns", "--noconfirm", "--", "x"], ["gio", "trash", "--", "/a"]])

    def test_leftovers_stay_when_the_package_does(self):
        result, done = self.uninstall(["/a"], outcome="denied")
        self.assertEqual((result, len(done)), ({"result": "denied"}, 1))
        result, done = self.uninstall(["/a"], running=["x"])
        self.assertEqual((result["result"], done), ("running", []))


class Command(unittest.TestCase):
    def test_wrong_use(self):
        result = subprocess.run([sys.executable, "-I", HELPER, "uninstall"], capture_output=True)
        self.assertEqual(result.returncode, 2)


if __name__ == "__main__":
    unittest.main()
