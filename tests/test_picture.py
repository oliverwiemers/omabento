import base64
import importlib.util
import json
import os
import pathlib
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
import zlib

PROGRAM = pathlib.Path(__file__).parent.parent / "libexec" / "picture.py"
spec = importlib.util.spec_from_file_location("picture", PROGRAM)
picture = importlib.util.module_from_spec(spec)
spec.loader.exec_module(picture)
MAGICK = shutil.which("/usr/bin/magick")


def png(width=2, height=2):
    def chunk(name, body):
        return struct.pack(">I", len(body)) + name + body + struct.pack(">I", zlib.crc32(name + body))
    lines = (b"\0" + b"\x80\x40\x20" * 2) * 2
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)) \
        + chunk(b"IDAT", zlib.compress(lines)) + chunk(b"IEND", b"")


def jpeg(width, height):
    return b"\xff\xd8\xff\xe0\x00\x04ab\xff\xc4\x00\x03x\xff\xff\xc2\x00\x0b\x08" + struct.pack(">HH", height, width) + b"\x01\x01\x11\x00\xff\xd9"


def answer(address, side=32):
    """(kind, size) of the picture made, or "" for none."""
    made = picture.picture(address, side)
    if made == "":
        return ""
    head = "data:image/png;base64,"
    assert made.startswith(head), made[:40]
    return picture.look(base64.b64decode(made[len(head):]))


class Picture(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = pathlib.Path(folder.name)

    def put(self, content, name="a cover, 100%.png"):
        path = self.folder / name
        path.write_bytes(content)
        return path

    @unittest.skipUnless(MAGICK, "needs ImageMagick")
    def test_a_file_however_it_is_named(self):
        path = self.put(png())
        for address in (str(path), path.as_uri(), path.as_uri().replace("file://", "file://localhost"),
                        "data:image/png;base64," + base64.b64encode(png()).decode()):
            self.assertEqual(answer(address), ("png", (32, 32)), address)

    @unittest.skipUnless(MAGICK, "needs ImageMagick")
    def test_every_kind_becomes_a_small_square(self):
        for kind in ("png", "jpeg", "gif", "webp"):
            made = subprocess.run([MAGICK, "-size", "300x100", "xc:red", f"{kind}:-"], stdout=subprocess.PIPE, check=True).stdout
            self.assertEqual(picture.look(made), (kind, (300, 100)))
            # The name says nothing about what is in it.
            self.assertEqual(answer(str(self.put(made, "x.txt"))), ("png", (32, 32)), kind)

    def test_kinds_and_sizes(self):
        lossy = b"RIFF\0\0\0\0WEBPVP8 \0\0\0\0\0\0\0\x9d\x01\x2a" + struct.pack("<HH", 640, 480)
        lossless = b"RIFF\0\0\0\0WEBPVP8L\0\0\0\0\x2f" + (639 | 479 << 14).to_bytes(4, "little")
        extended = b"RIFF\0\0\0\0WEBPVP8X\0\0\0\0\0\0\0\0" + (639).to_bytes(3, "little") + (479).to_bytes(3, "little")
        for data, kind in ((png(640, 480), "png"), (jpeg(640, 480), "jpeg"), (b"GIF89a" + struct.pack("<HH", 640, 480), "gif"),
                           (lossy, "webp"), (lossless, "webp"), (extended, "webp")):
            self.assertEqual(picture.look(data), (kind, (640, 480)))

    def test_nothing_else(self):
        for content in (b"", b"text", b"<svg xmlns='http://www.w3.org/2000/svg'/>", b"%PDF-1.7", png()[:20], b"\xff\xd8", b"\xff\xd8\xff",
                        b"\xff\xd8\xff\xe0\0\0", jpeg(1, 1)[:20], b"RIFF\0\0\0\0WEBPVP8 ", b"RIFF\0\0\0\0WEBPJUNK" + b"\0" * 40,
                        png(picture.MAX_SIDE + 1, 1), png(0, 1), png(19000, 19000), png(500, 500), png() + b"\0" * picture.MAX_BYTES):
            self.assertEqual(answer(str(self.put(content))), "", content[:40])
        for address in ("", "x", "https://example.org/a.png", "file://example.org/a.png", "data:image/png;base64,?", "data:text/html;base64,PGI+",
                        "data:image/svg+xml;base64,PHN2Zy8+", "image://icon/x", "qrc:/x.png", str(self.folder), str(self.folder / "gone"), "/dev/zero",
                        "file:///a%00b", "/a\0b"):
            self.assertEqual(answer(address), "", address)

    def test_only_ordinary_files(self):
        path = self.put(png())
        link, pipe = self.folder / "link.png", self.folder / "pipe.png"
        link.symlink_to(path)
        os.mkfifo(pipe)
        self.assertEqual([answer(str(link)), answer(str(pipe))], ["", ""])

    def test_as_the_shell_asks(self):
        ask = lambda given: [json.loads(line) for line in subprocess.run(
            [sys.executable, "-I", PROGRAM, "32"], input=given, capture_output=True, check=True).stdout.splitlines()]
        found = ask(json.dumps(["/gone", str(self.put(png()))]).encode())
        self.assertEqual([entry["of"] for entry in found], [0, 1])
        self.assertEqual([entry["picture"][:22] for entry in found], ["", "data:image/png;base64," if MAGICK else ""])
        self.assertEqual(ask(b"[]"), [])
        self.assertEqual(ask(b'"' + b"x" * (picture.MAX_ASKED + 10) + b'"'), [])


if __name__ == "__main__":
    unittest.main()
