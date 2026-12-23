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
        for folder, mode in ((inner, 0o000), (inner.parent, 0o500), (inner.parent.parent, 0o500)):
            folder.chmod(mode)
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
            with system.opened(str(self.home / ".cache")) as folder:
                self.assertFalse(system.delete_tree("one", folder))
            self.assertEqual(system.clean("trash")["result"], "partly")
        self.assertTrue(file.exists() and trashed.exists())

    def offered(self):
        """What cleanup lists of the home folder."""
        said = []
        with mock.patch.object(system, "say", said.append), mock.patch.object(system, "WORTHWHILE", 1), \
                mock.patch.object(system, "run", side_effect=self.only_du), mock.patch.object(system, "old_journals", return_value=0):
            system.cleanup()
        return sorted(row["id"] for row in said if "id" in row)

    real_run = staticmethod(system.run)

    def only_du(self, command, **more):
        return self.real_run(command, **more) if command[0] == "du" else mock.Mock(stdout="", stderr="", returncode=1)

    def assertRefused(self, *kept):
        self.assertEqual(self.offered(), [])
        self.assertEqual(system.clean("cache:one")["result"], "failed")
        self.assertEqual(system.clean("trash")["result"], "failed")
        for path in kept:
            self.assertTrue(path.exists(), path)

    def test_deletes_nothing_where_a_link_leads(self):
        # The folders themselves, and one above them.
        for links in ({".cache": "work", ".local/share/Trash": "work/Trash"}, {".cache": "work", ".local/share": "work"},
                      {".cache": "work", ".local": "work/local"}):
            with self.subTest(links=links), tempfile.TemporaryDirectory() as folder, mock.patch.object(system, "HOME", folder):
                home = pathlib.Path(folder)
                kept = [fill(home / "work" / name) for name in
                        ("one/file", "Trash/files/two", "Trash/info/two.trashinfo", "local/share/Trash/files/three")]
                for link, target in links.items():
                    (home / link).parent.mkdir(parents=True, exist_ok=True)
                    (home / link).symlink_to(home / target)
                self.assertRefused(*kept)

    def test_keeps_the_entries_of_a_redirected_trash(self):
        trash = self.home / ".local/share/Trash"
        kept = [fill(self.home / "work/file"), fill(trash / "info/file.trashinfo")]
        (trash / "files").symlink_to(self.home / "work")
        self.assertEqual(self.offered(), [])
        self.assertEqual(system.clean("trash")["result"], "partly")
        self.assertTrue(all(path.exists() for path in kept))

    def test_deletes_nothing_without_the_list_of_mounts(self):
        kept = [fill(self.home / ".cache/one/drive/file"), fill(self.home / ".local/share/Trash/files/two")]
        read = open

        def answer(table):
            def fake(path, *rest, **more):
                if path != "/proc/self/mountinfo":
                    return read(path, *rest, **more)
                if table is None:
                    raise PermissionError(path)
                return io.StringIO(table)
            return fake

        for table in (None, "", "not a mount\n"):
            with self.subTest(table=table), mock.patch.object(system, "open", create=True, side_effect=answer(table)):
                self.assertIsNone(system.mounts())
                self.assertRefused(*kept)
        # Nor when it is gone by the time it matters.
        with system.opened(str(self.home / ".cache")) as folder, mock.patch.object(system, "mounts", return_value=None):
            self.assertFalse(system.delete_tree("one", folder))
        self.assertTrue(kept[0].exists())

    def test_leaves_a_drive_in_place_of_the_trash(self):
        files = fill(self.home / ".local/share/Trash/files/two").parent
        with mock.patch.object(system, "mounts", return_value=[("ext4", os.path.realpath(files))]):
            self.assertEqual(self.offered(), [])
            self.assertEqual(system.clean("trash")["result"], "partly")
        self.assertTrue((files / "two").exists())

    def test_a_cache_folder_that_holds_more_than_caches(self):
        kept = [fill(self.home / "one/file"), fill(self.home / ".local/one/file"), fill(self.home / ".config/one/file")]
        for place in (self.home, self.home / ".local", self.home / ".config", self.home.parent, "/"):
            os.environ["XDG_CACHE_HOME"] = str(place)
            with self.subTest(place=place):
                self.assertRefused(*kept)

    def test_someone_elses_cache(self):
        kept = fill(self.home / ".cache/one/file")
        with mock.patch.object(system.os, "getuid", return_value=os.getuid() + 1):
            self.assertRefused(kept)

    def test_a_cache_on_another_drive_and_a_linked_home(self):
        with tempfile.TemporaryDirectory() as elsewhere:
            os.environ["XDG_CACHE_HOME"] = elsewhere + "/cache/"
            fill(pathlib.Path(elsewhere) / "cache/one/file")
            self.assertEqual(self.offered(), ["cache:one"])
            self.assertEqual(system.clean("cache:one")["result"], "ok")
            del os.environ["XDG_CACHE_HOME"]
            link = pathlib.Path(elsewhere) / "home"
            link.symlink_to(self.home)
            fill(self.home / ".cache/one/file")
            fill(self.home / ".local/share/Trash/files/two")
            with mock.patch.object(system, "HOME", str(link)):
                self.assertEqual(self.offered(), ["cache:one", "trash"])
                self.assertEqual([system.clean(name)["result"] for name in ("cache:one", "trash")], ["ok", "ok"])
        self.assertEqual(os.listdir(self.home / ".cache"), [])

    def test_a_folder_swapped_for_a_link_meanwhile(self):
        cache = self.home / ".cache"
        kept = fill(self.home / "work/one/file")
        fill(cache / "one/file")
        with system.opened(str(cache)) as folder:
            cache.rename(self.home / "moved")
            cache.symlink_to(self.home / "work")
            self.assertTrue(system.delete_tree("one", folder))
        self.assertTrue(kept.exists())
        self.assertFalse((self.home / "moved/one").exists())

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

    def uninstall(self, chosen, outcome="ok", shown=("x", "y"), **changes):
        agreed = {"running": [], "leftovers": [{"path": "/a"}, {"path": "/b"}], "packages": [{"name": "x"}, {"name": "y"}], **changes}
        done = []
        with mock.patch.object(system, "plan", return_value=agreed), \
                mock.patch.object(system, "as_root", side_effect=lambda command: done.append(command) or {"result": outcome}), \
                mock.patch.object(system, "run", side_effect=lambda command: done.append(command) or mock.Mock(returncode=0)):
            return system.uninstall(shown, chosen), done

    def test_only_planned_leftovers_go(self):
        result, done = self.uninstall(["/a", "/etc"])
        self.assertEqual(result, {"result": "ok", "trashed": 1, "kept": []})
        self.assertEqual(done, [["/usr/bin/pacman", "-Rns", "--noconfirm", "--", "x"], ["gio", "trash", "--", "/a"]])

    def test_leftovers_stay_when_the_package_does(self):
        result, done = self.uninstall(["/a"], outcome="denied")
        self.assertEqual((result, len(done)), ({"result": "denied"}, 1))
        result, done = self.uninstall(["/a"], running=["x"])
        self.assertEqual((result["result"], done), ("running", []))

    def test_only_what_was_shown_goes(self):
        for shown in (["x"], ["x", "y", "z"]):
            self.assertEqual(self.uninstall(["/a"], shown=shown), ({"result": "changed"}, []))

    def test_without_omarchys_list_everything_is_omarchys(self):
        for answer in (subprocess.CompletedProcess([], 1, "", "no"), subprocess.CompletedProcess([], 1, "grim\n", ""),
                       subprocess.CompletedProcess([], 0, "", "")):
            with mock.patch.object(system, "run", return_value=answer):
                self.assertEqual(system.guard("anything", system.omarchy_defaults()), "omarchy")
        with mock.patch.object(system, "run", return_value=subprocess.CompletedProcess([], 0, "grim\nobsidian\n", "")):
            defaults = system.omarchy_defaults()
        self.assertEqual([system.guard(name, defaults) for name in ("grim", "obsidian", "folio")], ["omarchy", "", ""])


class Command(unittest.TestCase):
    def test_wrong_use(self):
        result = subprocess.run([sys.executable, "-I", HELPER, "uninstall"], capture_output=True)
        self.assertEqual(result.returncode, 2)


class Keyd(Home):
    def setUp(self):
        super().setUp()
        self.etc = self.home / "etc"
        self.etc.mkdir()
        self.root = []

        def run(command, given="", **_):
            """keyd and the service as they answer; what would run as root, noted."""
            if command[0] == "/usr/bin/pkexec":
                self.root.append((command[1:], given))
            return subprocess.CompletedProcess(command, 1 if command[:2] == ["keyd", "check"] and self.wrong else 0, "", "line 3: no\n" if self.wrong else "")

        self.wrong = False
        for patch in (mock.patch.object(system, "KEYD", str(self.etc)), mock.patch.object(system, "run", run),
                      mock.patch.object(system.shutil, "which", lambda name: "/usr/bin/" + name if name == "keyd" else None)):
            patch.start()
            self.addCleanup(patch.stop)

    def test_lines(self):
        for given, expected in [
            ("capslock:esc:control", "capslock = overload(control, esc)"), ("capslock:same:hyper", "capslock = overload(hyper, capslock)"),
            ("capslock:none:same", "capslock = noop"), ("capslock:esc:same", "capslock = esc"), ("capslock:none:meta", "capslock = layer(meta)"),
            ("space:same:shift", "space = overloadt2(shift, space, 200)"), ("leftalt:same:meta", "leftalt = layer(meta)"),
            ("rightalt:esc:same", "rightalt = overload(altgr, esc)"), ("leftshift:none:shift", None), ("esc:esc:same", None), ("tab:same:same", None),
        ]:
            self.assertEqual(system.keyd_line(*system.rule(given)), expected, given)

    def test_only_known_words(self):
        for given in ("capslock", "capslock:esc", "x:esc:control", "capslock:rm:control", "capslock:esc:layer", "space:esc:same",
                      "capslock:esc:control\ninclude /etc/passwd", "capslock:esc:control:x"):
            with self.assertRaises(ValueError, msg=given):
                system.keyd_apply([given])
        with self.assertRaises(ValueError):
            system.keyd_apply(["tab:esc:same", "tab:enter:same"])
        self.assertEqual(self.root, [])

    @staticmethod
    def after(command):
        return [word.partition("ExecStartPost=")[2] for word in command if word.startswith("--property=ExecStartPost=")]

    def really(self, command, text):
        """The first of the programs, as this user and in a folder of its own."""
        first = next(place for place, word in enumerate(command[1:], 1) if not word.startswith("--"))
        self.assertTrue(command[first].startswith("/usr/bin/"))
        subprocess.run([word.replace("/etc/keyd", str(self.etc)) for word in command[first:]], input=text, text=True, check=True)

    def test_writes_and_reads_back(self):
        self.assertEqual(system.keyd_state(), {"installed": True, "running": True, "others": [], "rules": []})
        self.assertEqual(system.keyd_apply([]), {"result": "ok"})
        self.assertEqual(self.root, [])
        self.assertEqual(system.keyd_apply(["capslock:esc:control", "tab:same:same"]), {"result": "ok"})
        ((command, text),) = self.root
        self.assertEqual(command, system.KEYD_WRITE)
        self.assertEqual(self.after(command), ["/usr/bin/systemctl enable keyd.service", "/usr/bin/systemctl restart keyd.service"])
        self.really(command, text)
        self.assertEqual((self.etc / "omabento.conf").read_text(), text)
        self.assertEqual((self.etc / "omabento.conf").stat().st_mode & 0o777, 0o644)
        self.assertEqual(os.listdir(self.etc), ["omabento.conf"])
        self.assertEqual(system.keyd_state()["rules"], [["capslock", "esc", "control"]])
        system.keyd_apply([])
        self.assertEqual(self.root[1], (system.KEYD_REMOVE, ""))
        self.assertEqual(self.after(system.KEYD_REMOVE), ["/usr/bin/systemctl disable --now keyd.service", "-/usr/bin/systemctl reset-failed keyd.service"])
        self.really(system.KEYD_REMOVE, "")
        self.assertEqual(os.listdir(self.etc), [])

    def test_leaves_others_alone(self):
        fill(self.etc / "default.conf")
        fill(self.etc / "notes.txt")
        self.assertEqual(system.keyd_state()["others"], [str(self.etc / "default.conf")])
        self.assertEqual(system.keyd_apply(["capslock:esc:control"])["result"], "failed")
        (self.etc / "default.conf").rename(self.etc / "omabento.conf")
        self.assertEqual(system.keyd_state()["others"], [str(self.etc / "omabento.conf")])
        self.assertEqual(system.keyd_apply([])["result"], "failed")
        self.assertEqual(self.root, [])

    def test_what_keyd_refuses(self):
        self.wrong = True
        self.assertEqual(system.keyd_apply(["capslock:esc:control"]), {"result": "failed", "message": "line 3: no"})
        self.assertEqual(self.root, [])


if __name__ == "__main__":
    unittest.main()
