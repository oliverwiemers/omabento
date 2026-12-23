import contextlib
import http.server
import importlib.util
import io
import json
import os
import pathlib
import tempfile
import threading
import time
import unittest
import urllib.parse
from unittest import mock

PROGRAM = pathlib.Path(__file__).parent.parent / "libexec" / "lyrics.py"
VERSION = json.loads((PROGRAM.parent.parent / "manifest.json").read_text())["version"]
spec = importlib.util.spec_from_file_location("lyrics", PROGRAM)
lyrics = importlib.util.module_from_spec(spec)
spec.loader.exec_module(lyrics)


class Server(http.server.BaseHTTPRequestHandler):
    """lrclib.net, as far as a test needs it. Nothing here goes online."""

    answers = {}
    asked = []
    trickle = False

    def do_GET(self):
        path, _, query = self.path.partition("?")
        self.asked.append((path, dict(urllib.parse.parse_qsl(query)), self.headers["User-Agent"]))
        status, body = self.answers.get(path, (404, {"code": 404}))
        self.send_response(status)
        if status == 302:
            self.send_header("Location", body)
        self.end_headers()
        for _ in range(40 if self.trickle else 0):
            self.wfile.write(b" ")
            self.wfile.flush()
            time.sleep(0.1)
        self.wfile.write(body.encode() if isinstance(body, str) else json.dumps(body).encode())

    def log_message(self, *_):
        pass

    def handle(self):
        with contextlib.suppress(ConnectionError):
            super().handle()


class Lyrics(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Server)
        threading.Thread(target=cls.server.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()
        cls.server.server_close()

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.cache = pathlib.Path(folder.name, "omabento/lyrics")
        for patch in (mock.patch.dict(os.environ, {"XDG_CACHE_HOME": folder.name, "no_proxy": "*"}),
                      mock.patch.object(lyrics, "SERVER", f"http://127.0.0.1:{self.server.server_port}")):
            patch.start()
            self.addCleanup(patch.stop)
        Server.answers, Server.asked[:] = {}, []

    def ask(self, title="Song", artist="Band", album="", length=200):
        return lyrics.lyrics(title, artist, album, length)

    def test_found_once_and_kept(self):
        Server.answers = {"/api/get": (200, {"syncedLyrics": "[00:01.50] One\n[00:03.00]\n[01:02.5]Two", "plainLyrics": "One\nTwo"})}
        expected = {"state": "found", "synced": True, "lines": [[1500, "One"], [3000, ""], [62500, "Two"]]}
        self.assertEqual(self.ask(album="Record"), expected)
        self.assertEqual(self.ask(album="Record"), expected)
        self.assertEqual(Server.asked, [("/api/get", {"track_name": "Song", "artist_name": "Band", "duration": "200", "album_name": "Record"},
                                         f"Omabento {VERSION} (https://github.com/oliverwiemers/omabento)")])
        # The song itself isn't written down in the names of the files.
        self.assertNotIn("Song", "".join(os.listdir(self.cache)))

    def test_says_who_is_asking_without_a_version_too(self):
        with tempfile.TemporaryDirectory() as folder:
            manifest = pathlib.Path(folder, "manifest.json")
            for text in (None, "{", "[]", "{}", '{"version": "1\\r\\nX-More: 1"}'):
                if text is not None:
                    manifest.write_text(text)
                with mock.patch.object(lyrics, "MANIFEST", manifest):
                    self.assertEqual(lyrics.own_name(), "Omabento (https://github.com/oliverwiemers/omabento)")

    def test_falls_back_to_another_edition_of_the_same_length(self):
        Server.answers = {"/api/search": (200, [
            {"duration": 260, "syncedLyrics": "[00:01.00]Live"}, {"duration": 201, "plainLyrics": "Plain"}, 7,
            {"duration": 202.5, "syncedLyrics": "[00:02.00]Right"}, {"duration": 200, "instrumental": False}])}
        self.assertEqual(self.ask()["lines"], [[2000, "Right"]])

    def test_plain_instrumental_and_none(self):
        Server.answers = {"/api/get": (200, {"plainLyrics": "One\n\nTwo\n", "syncedLyrics": None})}
        self.assertEqual(self.ask(), {"state": "found", "synced": False, "lines": [[0, "One"], [0, ""], [0, "Two"]]})
        Server.answers = {"/api/get": (200, {"instrumental": True, "plainLyrics": None})}
        self.assertEqual(self.ask("Other")["state"], "instrumental")
        Server.answers = {}
        self.assertEqual(self.ask("Third")["state"], "none")
        asked = len(Server.asked)
        self.assertEqual(self.ask("Third")["state"], "none")
        self.assertEqual(len(Server.asked), asked)
        # A week later someone may have written them down.
        for entry in os.scandir(self.cache):
            os.utime(entry.path, (time.time() - 8 * 86400,) * 2)
        self.ask("Third")
        self.assertGreater(len(Server.asked), asked)

    def test_trouble_is_not_kept(self):
        for answer in ((500, {}), (200, "<html>"), (302, "http://127.0.0.1:1/elsewhere"), (200, "x" * (lyrics.MAX_ANSWER + 5))):
            Server.answers = {"/api/get": answer}
            self.assertEqual(self.ask()["state"], "offline", answer[0])
        with mock.patch.object(lyrics, "SERVER", "http://127.0.0.1:1"):
            self.assertEqual(self.ask()["state"], "offline")
        self.assertFalse(self.cache.exists())

    def test_answers_that_make_no_sense(self):
        for body in ([], 7, None, {"syncedLyrics": 7, "plainLyrics": ["x"]}, {"syncedLyrics": "no times", "plainLyrics": ""}):
            Server.answers = {"/api/get": (200, body)}
            self.assertEqual(self.ask(json.dumps(body))["state"], "none", body)

    def test_a_song_out_of_a_video(self):
        for given, expected in [
            (("Song (Official Video)", "BandVEVO"), ("Song", "Band")), (("Band - Song [Lyrics]", "Band"), ("Song", "Band")),
            (("Band – Song", "Band"), ("Band – Song", "Band")), (("Song - Remastered 2011", "Band - Topic"), ("Song", "Band")),
            (("Song (feat. Other)", "Band"), ("Song (feat. Other)", "Band")), (("(Official Video)", "VEVO"), ("(Official Video)", "VEVO")),
            (("One - Two", "Band"), ("One - Two", "Band"))]:
            self.assertEqual(lyrics.tidy(*given), expected, given)

    def test_times(self):
        self.assertEqual(lyrics.synced_lines("[ti:x]\n[offset:+500]\n[00:02.00][00:05.00] <00:02.10> Refrain \x1b[31m\n[00:03]b\n[99:99:9]c"),
                         [[1500, "Refrain [31m"], [2500, "b"], [4500, "Refrain [31m"], [6039400, "c"]])
        self.assertEqual(len(lyrics.synced_lines("[00:01.00]a\n" * 5000)), lyrics.MAX_LINES)
        # As much as an answer can hold of what takes a careless pattern forever.
        began = time.monotonic()
        for text in ("\n", " ", "[", "[00:01.00] ", "<1:2", "(official"):
            lyrics.synced_lines(text * (lyrics.MAX_ANSWER // len(text)))
        self.assertLess(time.monotonic() - began, 5)

    def test_what_it_prints(self):
        Server.answers = {"/api/get": (200, {"plainLyrics": "é"})}
        said = io.StringIO()
        song = io.TextIOWrapper(io.BytesIO(json.dumps({"title": "Sóng", "artist": "Band", "album": "", "length": 200}).encode()))
        with contextlib.redirect_stdout(said), mock.patch.object(lyrics.sys, "stdin", song):
            lyrics.main()
        lyrics.signal.alarm(0)
        self.assertEqual(json.loads(said.getvalue())["lines"], [[0, "é"]])
        self.assertEqual(Server.asked[0][1]["track_name"], "Sóng")

    def test_a_server_that_never_ends(self):
        lyrics.signal.signal(lyrics.signal.SIGALRM, lyrics.late)
        self.addCleanup(lyrics.signal.setitimer, lyrics.signal.ITIMER_REAL, 0)
        lyrics.signal.setitimer(lyrics.signal.ITIMER_REAL, 0.3)
        Server.answers = {"/api/get": (200, None)}
        began = time.monotonic()
        with mock.patch.object(Server, "trickle", True):
            self.assertEqual(self.ask()["state"], "offline")
        self.assertLess(time.monotonic() - began, 1.5)

    def test_what_is_kept_is_the_users_own_file(self):
        Server.answers = {"/api/get": (200, {"plainLyrics": "One"})}
        self.ask()
        (kept,) = self.cache.iterdir()
        self.assertEqual((kept.stat().st_mode & 0o777, self.cache.stat().st_mode & 0o777), (0o600, 0o700))
        # Something else in its place is neither read nor written through.
        elsewhere = self.cache.parent / "elsewhere"
        for plant in (lambda: kept.symlink_to(elsewhere), lambda: os.mkfifo(kept), lambda: kept.write_text("x" * (lyrics.MAX_ANSWER + 1)),
                      lambda: kept.write_text("[" * 200000)):
            elsewhere.write_text('{"state": "found", "lines": []}')
            kept.unlink()
            plant()
            self.assertEqual(self.ask()["lines"], [[0, "One"]])
            self.assertTrue(kept.is_file() and not kept.is_symlink())
            self.assertEqual(elsewhere.read_text(), '{"state": "found", "lines": []}')

    def test_only_its_own_answers_make_room(self):
        self.cache.mkdir(parents=True)
        for name in ("a" * 32 + ".json", "b" * 32 + ".json.x1", "holiday.jpg", "notes.json"):
            (self.cache / name).write_text("x")
            os.utime(self.cache / name, (1, 1))
        Server.answers = {"/api/get": (200, {"plainLyrics": "One"})}
        with mock.patch.object(lyrics, "MAX_KEPT", 1):
            self.ask()
        left = sorted(path.name for path in self.cache.iterdir())
        self.assertEqual((left[1:], len(left)), (["holiday.jpg", "notes.json"], 3))


if __name__ == "__main__":
    unittest.main()
