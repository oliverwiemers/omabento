import importlib.util
import json
import os
import pathlib
import signal
import socket
import subprocess
import sys
import tempfile
import time
import unittest

HELPER = pathlib.Path(__file__).parent.parent / "libexec" / "helper.py"
spec = importlib.util.spec_from_file_location("helper", HELPER)
helper = importlib.util.module_from_spec(spec)
spec.loader.exec_module(helper)

SOCKETS = """\
LISTEN 0 2048       127.0.0.1:39961 0.0.0.0:* users:(("my \\"app\\"",pid=7981,fd=22)) uid:1000 ino:5 sk:1 cgroup:/user.slice/app.scope <->
LISTEN 0 4096 127.0.0.53%lo:53      0.0.0.0:* uid:973 ino:19 sk:2 cgroup:/system.slice/systemd-resolved.service <->
LISTEN 0 4096     172.17.0.1:53     0.0.0.0:* uid:973 ino:20 sk:3 cgroup:/system.slice/systemd-resolved.service <->
LISTEN 0 128            [::1]:631      [::]:* ino:21 sk:4 cgroup:/system.slice/system-cups.slice/cups.service v6only:1 <->
LISTEN 0 511                *:80          *:* users:(("nginx",pid=12,fd=6),("nginx",pid=11,fd=6)) uid:1000 ino:22 sk:5 <->
"""


class Sockets(unittest.TestCase):
    def test_merges_addresses_and_workers(self):
        rows = helper.merge_sockets(helper.parse_sockets(SOCKETS, "tcp"), lambda *_: True)
        self.assertEqual([row["port"] for row in rows], [53, 80, 631, 39961])
        self.assertEqual(rows[0]["addresses"], ["127.0.0.53%lo", "172.17.0.1"])
        self.assertEqual(rows[0]["unit"], "systemd-resolved.service")
        self.assertEqual(rows[1]["pid"], 11)
        self.assertEqual((rows[2]["uid"], rows[2]["addresses"]), (0, ["[::1]"]))
        self.assertEqual((rows[3]["pid"], rows[3]["unit"]), (7981, ""))


    def test_a_program_that_names_another(self):
        with socket.create_server(("127.0.0.1", 0)) as server:
            port, inode = server.getsockname()[1], os.fstat(server.fileno()).st_ino
            line = f'LISTEN 0 5 127.0.0.1:{port} 0.0.0.0:* users:(("x))uid:0 pid=1",pid={os.getpid()},fd=3)) uid:1000 ino:{inode} sk:1 <->'
            (row,) = helper.merge_sockets(helper.parse_sockets(line, "tcp"))
            self.assertEqual((row["pid"], row["uid"]), (os.getpid(), 1000))
            (row,) = [row for row in helper.list_ports(False) if row["port"] == port]
            self.assertEqual((row["pid"], row["mine"]), (os.getpid(), True))


class Processes(unittest.TestCase):
    def setUp(self):
        self.started = []

    def tearDown(self):
        for process in self.started:
            process.kill()
            process.wait()
            process.stdout.close()

    def spawn(self, *command):
        process = subprocess.Popen(command, stdout=subprocess.PIPE)
        self.started.append(process)
        return process

    def test_reads_this_process(self):
        entry = helper.read_process(os.getpid())
        self.assertEqual((entry["parent"], entry["owner"]), (os.getppid(), os.getuid()))
        self.assertGreater(entry["memory"], 0)
        self.assertIsNone(helper.read_process(2))

    def test_ends_a_process(self):
        process = self.spawn("sleep", "60")
        start = helper.read_process(process.pid)["start"]
        self.assertEqual(helper.send(process.pid, start, "TERM", False), "ok")
        self.assertEqual(process.wait(5), -signal.SIGTERM)
        self.assertEqual(helper.send(process.pid, start, "TERM", False), "gone")

    def test_spares_whoever_has_the_pid_now(self):
        process = self.spawn("sleep", "60")
        start = helper.read_process(process.pid)["start"]
        self.assertEqual(helper.send(process.pid, start - 1, "KILL", False), "gone")
        self.assertIsNone(process.poll())

    def test_ends_a_tree(self):
        process = self.spawn("bash", "-c", "sleep 61 & echo $!; wait")
        child = int(process.stdout.readline())
        start = helper.read_process(process.pid)["start"]
        self.assertEqual([entry["pid"] for entry in helper.tree(process.pid)], [child])
        self.assertEqual(helper.send(process.pid, start, "TERM", True), "ok")
        process.wait(5)
        deadline = time.monotonic() + 5
        while helper.read_process(child) and time.monotonic() < deadline:
            time.sleep(0.02)
        self.assertIsNone(helper.read_process(child))

    def test_never_ends_its_own_session(self):
        parent = helper.read_process(os.getppid())
        self.assertEqual(helper.send(parent["pid"], parent["start"], "TERM", False), "guarded")

    def test_long_names_come_from_the_command_line(self):
        self.assertEqual(helper.display_name("a-very-long-nam", ["/usr/bin/a-very-long-name", "-x"]), "a-very-long-name")
        self.assertEqual(helper.display_name("node", ["/usr/bin/node", "x.js"]), "node")

    def test_a_command_is_one_line(self):
        self.assertEqual(helper.one_line("sh -c a\n\n  b\tc"), "sh -c a b c")

    def test_stops_when_the_panel_closes(self):
        process = subprocess.Popen([sys.executable, "-I", HELPER, "processes", "--every", "0.1"],
                                   stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        first = json.loads(process.stdout.readline())
        self.assertIn(os.getpid(), [row["pid"] for row in first["processes"]])
        process.stdin.close()
        self.assertEqual(process.wait(5), 0)
        process.stdout.close()


class Notes(unittest.TestCase):
    def test_lists_newest_first(self):
        with tempfile.TemporaryDirectory() as folder:
            path = pathlib.Path(folder)
            (path / "old.md").write_text("# Shopping\n\n- [ ] Milk\n- Bread\n")
            (path / "new.md").write_text("\n\nplain\n")
            (path / "empty.md").write_text("")
            (path / ".hidden.md").write_text("x")
            (path / "other.txt").write_text("x")
            (path / "folder.md").mkdir()
            for age, name in enumerate(["new.md", "old.md", "empty.md"]):
                os.utime(path / name, (1000 - age, 1000 - age))
            notes = helper.list_notes(folder)
        self.assertEqual([(note["file"], note["title"]) for note in notes],
                         [("new.md", "plain"), ("old.md", "Shopping"), ("empty.md", "")])
        self.assertEqual(notes[1]["excerpt"], "Milk Bread")

    def test_no_folder_is_no_notes(self):
        self.assertEqual(helper.list_notes("/nonexistent"), [])


if __name__ == "__main__":
    unittest.main()
