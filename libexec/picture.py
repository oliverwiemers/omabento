#!/usr/bin/python3
"""Small square pictures for the shell to draw: a song's cover, a photo on the shelf.

  picture.py SIDE    reads a JSON list on stdin: paths, file: addresses, or
                     data: addresses

Prints a line for each as it is done: {"of": its place in the list, "picture":
a data: address, or "" for what isn't a picture}.

A player says where its cover is, and anyone can call a file photo.png. A
picture made to be difficult can take a decoder all the memory there is, or
never end, so none is decoded in the shell: ImageMagick does it, told which kind
it is, with little memory and little time. The shell only sees its answer.

Run with python3 -I. Standard library only.
"""

import base64
import binascii
import json
import os
import re
import stat
import struct
import subprocess
import sys
import urllib.parse

MAX_BYTES = 30_000_000
MAX_ASKED = 8_000_000
MAX_SIDE = 20_000
MAX_PIXELS = 120_000_000
MAX_ANSWER = 2_000_000
LIMITS = ["-limit", "memory", "512MiB", "-limit", "map", "512MiB", "-limit", "disk", "0", "-limit", "thread", "2", "-limit", "time", "10"]


def png(data):
    return "png", struct.unpack(">II", data[16:24])


def gif(data):
    return "gif", struct.unpack("<HH", data[6:10])


def jpeg(data):
    at = 2
    while True:
        if data[at] != 0xFF:
            raise ValueError("no marker")
        marker = data[at + 1]
        if marker == 0xFF:
            at += 1
        elif 0xC0 <= marker <= 0xCF and marker not in (0xC4, 0xC8, 0xCC):
            height, width = struct.unpack(">HH", data[at + 5:at + 9])
            return "jpeg", (width, height)
        elif marker in (0xD9, 0xDA):
            raise ValueError("no size")
        else:
            at += 2 + struct.unpack(">H", data[at + 2:at + 4])[0]


def webp(data):
    kind = data[12:16]
    if kind == b"VP8X":
        return "webp", (1 + int.from_bytes(data[24:27], "little"), 1 + int.from_bytes(data[27:30], "little"))
    if kind == b"VP8L":
        bits = int.from_bytes(data[21:25], "little")
        return "webp", (1 + (bits & 0x3FFF), 1 + (bits >> 14 & 0x3FFF))
    if kind == b"VP8 ":
        width, height = struct.unpack("<HH", data[26:30])
        return "webp", (width & 0x3FFF, height & 0x3FFF)
    raise ValueError("not a picture")


def look(data):
    """(kind, (width, height)), or ValueError for all but the four kinds."""
    try:
        if data.startswith(b"\x89PNG\r\n\x1a\n") and data[12:16] == b"IHDR":
            return png(data)
        if data.startswith((b"GIF87a", b"GIF89a")):
            return gif(data)
        if data.startswith(b"\xff\xd8"):
            return jpeg(data)
        if data.startswith(b"RIFF") and data[8:12] == b"WEBP":
            return webp(data)
    except (IndexError, struct.error) as error:
        raise ValueError("cut short") from error
    raise ValueError("not a picture")


def read(path):
    """An ordinary file's content. What is checked is what is read: the file is opened once."""
    descriptor = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC)
    with open(descriptor, "rb") as handle:
        found = os.fstat(descriptor)
        if not stat.S_ISREG(found.st_mode) or found.st_size > MAX_BYTES:
            raise ValueError("not a small file")
        return handle.read(MAX_BYTES + 1)


def content(address):
    given = re.match(r"data:image/[a-z]+;base64,", address)
    if given:
        return base64.b64decode(address[given.end():], validate=True)
    here = re.match(r"(?:file://(?:localhost)?)?(/.*)", address, re.DOTALL)
    if not here:
        raise ValueError("not on this computer")
    path = here.group(1)
    return read(urllib.parse.unquote(path) if address.startswith("file:") else path)


def shrunk(data, kind, side):
    """The middle of the picture as a square PNG, or nothing."""
    square = f"{side}x{side}"
    command = ["/usr/bin/magick", *LIMITS, "-define", f"jpeg:size={side * 2}x{side * 2}", f"{kind}:-[0]", "-auto-orient",
               "-thumbnail", square + "^", "-background", "none", "-gravity", "center", "-extent", square, "-strip", "png:-"]
    result = subprocess.run(command, input=data, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=15)
    return result.stdout if result.returncode == 0 and len(result.stdout) <= MAX_ANSWER else b""


def picture(address, side):
    try:
        data = content(address)
        kind, (width, height) = look(data)
        if len(data) > MAX_BYTES or not 0 < width <= MAX_SIDE or not 0 < height <= MAX_SIDE or width * height > MAX_PIXELS:
            return ""
        small = shrunk(data, kind, side)
    except (OSError, ValueError, binascii.Error, subprocess.TimeoutExpired):
        return ""
    return "data:image/png;base64," + base64.b64encode(small).decode() if small else ""


def main(side):
    asked = sys.stdin.buffer.read(MAX_ASKED + 1)
    for place, address in enumerate(json.loads(asked) if len(asked) <= MAX_ASKED else []):
        print(json.dumps({"of": place, "picture": picture(str(address), side)}), flush=True)


if __name__ == "__main__":
    try:
        main(max(16, min(1024, int(sys.argv[1]))))
    except BrokenPipeError:
        os._exit(0)
