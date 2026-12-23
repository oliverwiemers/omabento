#!/usr/bin/python3
"""The lyrics of one song from lrclib.net, as JSON.

  lyrics.py    reads {"title", "artist", "album", "length"} on stdin, length in
               seconds; as arguments, any user's ps could read them

The only part of Omabento that goes online, and only once its user has
switched lyrics on. What it sends are these four things, and that Omabento is
asking. What comes back is kept in ~/.cache/omabento/lyrics, so a song is asked for once.

Prints {"state": ..., "synced": bool, "lines": [[milliseconds, text], ...]};
state is found, instrumental, none or offline. Without times, the first of
each pair is 0.

Run with python3 -I. Standard library only.
"""

import hashlib
import http.client
import json
import os
import pathlib
import re
import signal
import stat
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

SERVER = "https://lrclib.net"
HOME = "https://github.com/oliverwiemers/omabento"
MANIFEST = pathlib.Path(__file__).resolve().parent.parent / "manifest.json"
TIMEOUT = 8
# For all of it: a server that sends a byte now and then is never late.
DEADLINE = 25
MAX_ANSWER = 1_000_000
MAX_LINES = 1000
MAX_TEXT = 300
# Someone may write them down later; until then, once a week is enough.
ASK_AGAIN = 7 * 86400
MAX_KEPT = 1000
# What is kept is named so, with something after it while it is being written.
OWN = re.compile(r"[0-9a-f]{32}\.json(\.\w+)?$")

NOISE = re.compile(
    r"\s*[(\[][^)\]]*\b(official|lyrics?|video|audio|visuali[sz]er|remaster(ed)?|hd|hq|4k|mv|explicit)\b[^)\]]*[)\]]"
    r"|\s+-\s+[^-]*\bremaster(ed)?\b[^-]*$", re.IGNORECASE)
CHANNEL = re.compile(r"\s*(-\s*topic|vevo|official)$", re.IGNORECASE)


class Offline(Exception):
    """No answer, or none that makes sense."""


class NoRedirect(urllib.request.HTTPRedirectHandler):
    """Another address is not what the user agreed to."""

    def redirect_request(self, *_):
        return None


# --- what is asked for --------------------------------------------------------

def tidy(title, artist):
    """A song's own name, out of what a video is called."""
    plain = NOISE.sub("", title).strip() or title
    who = CHANNEL.sub("", artist).strip() or artist
    before, dash, after = plain.partition(" - ")
    # "Artist - Title", put up by the artist.
    if dash and re.sub(r"\W", "", before).lower() == re.sub(r"\W", "", who).lower():
        return after.strip() or plain, before.strip()
    return plain, who


def own_name():
    """Who is asking: lrclib.net wishes for a name, a version and an address."""
    try:
        version = str(json.loads(MANIFEST.read_text(encoding="utf-8"))["version"])
    except (OSError, ValueError, KeyError, TypeError):
        version = ""
    if not re.fullmatch(r"[0-9.]{1,20}", version):
        return f"Omabento ({HOME})"
    return f"Omabento {version} ({HOME})"


def fetch(path, query):
    """The answer to one question, or None if there is none."""
    url = f"{SERVER}{path}?{urllib.parse.urlencode(query)}"
    request = urllib.request.Request(url, headers={"User-Agent": own_name(), "Accept": "application/json"})
    try:
        with urllib.request.build_opener(NoRedirect).open(request, timeout=TIMEOUT) as answer:
            body = answer.read(MAX_ANSWER + 1)
    except urllib.error.HTTPError as error:
        error.close()
        if error.code in (400, 404):
            return None
        raise Offline from error
    except (OSError, http.client.HTTPException) as error:
        raise Offline from error
    if len(body) > MAX_ANSWER:
        raise Offline
    try:
        return json.loads(body)
    except (ValueError, RecursionError) as error:
        raise Offline from error


def usable(entry):
    return isinstance(entry, dict) and (entry.get("syncedLyrics") or entry.get("plainLyrics") or entry.get("instrumental"))


def look_up(title, artist, album, length):
    exact = {"track_name": title, "artist_name": artist, "duration": length}
    if album:
        exact["album_name"] = album
    entry = fetch("/api/get", exact)
    if usable(entry):
        return entry
    # Another edition has the same words, but only one as long the same times.
    near = []
    found = fetch("/api/search", {"track_name": title, "artist_name": artist})
    for other in found if isinstance(found, list) else []:
        lasts = other.get("duration") if usable(other) else None
        if isinstance(lasts, (int, float)) and abs(lasts - length) <= 3:
            near.append((not other.get("syncedLyrics"), abs(lasts - length), len(near), other))
    return min(near)[3] if near else None


# --- what comes back ----------------------------------------------------------

def one_line(text):
    return " ".join("".join(letter if letter.isprintable() else " " for letter in text).split())[:MAX_TEXT]


def synced_lines(text):
    """[mm:ss.xx] before a line says when; a refrain can have several."""
    shift = re.search(r"^[ \t]*\[offset:[ \t]*([+-]?\d{1,6})[ \t]*\]", text, re.MULTILINE)
    shift = int(shift.group(1)) if shift else 0
    lines = []
    for line in text.splitlines():
        stamps = re.match(r"\s*((?:\[\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?\]\s*)+)", line)
        if not stamps:
            continue
        words = one_line(re.sub(r"<\d+:\d+(?:\.\d+)?>", "", line[stamps.end():]))
        for minutes, seconds, part in re.findall(r"\[(\d+):(\d+)(?:[.:](\d+))?\]", stamps.group(1)):
            at = (int(minutes) * 60 + int(seconds)) * 1000 + int((part or "0").ljust(3, "0")[:3])
            lines.append([max(0, at - shift), words])
    return sorted(lines, key=lambda line: line[0])[:MAX_LINES]


def plain_lines(text):
    return [[0, one_line(line)] for line in text.strip().splitlines()[:MAX_LINES]]


def digest(entry):
    if not entry:
        return {"state": "none", "synced": False, "lines": []}
    given = {key: entry.get(key) if isinstance(entry.get(key), str) else "" for key in ("syncedLyrics", "plainLyrics")}
    lines = synced_lines(given["syncedLyrics"])
    synced = any(words for _, words in lines)
    if not synced:
        lines = plain_lines(given["plainLyrics"])
    if any(words for _, words in lines):
        return {"state": "found", "synced": synced, "lines": lines}
    return {"state": "instrumental" if entry.get("instrumental") is True else "none", "synced": False, "lines": []}


# --- what is kept -------------------------------------------------------------

def folder():
    given = os.environ.get("XDG_CACHE_HOME", "")
    base = given if given.startswith("/") else os.path.expanduser("~/.cache")
    return os.path.join(base, "omabento", "lyrics")


def kept(path):
    try:
        descriptor = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC)
        with open(descriptor, "rb") as handle:
            found = os.fstat(descriptor)
            body = handle.read(MAX_ANSWER + 1) if stat.S_ISREG(found.st_mode) else b""
        answer = json.loads(body) if len(body) <= MAX_ANSWER else None
        if not isinstance(answer["lines"], list) or answer["state"] == "none" and time.time() - found.st_mtime > ASK_AGAIN:
            return None
        return answer
    except (OSError, ValueError, KeyError, TypeError, RecursionError):
        return None


def keep(path, answer):
    place = os.path.dirname(path)
    try:
        os.makedirs(place, mode=0o700, exist_ok=True)
        # Under a name nobody can guess, and for the user's eyes only.
        descriptor, draft = tempfile.mkstemp(prefix=os.path.basename(path) + ".", dir=place)
        try:
            with open(descriptor, "w", encoding="utf-8") as handle:
                json.dump(answer, handle, ensure_ascii=False)
            os.replace(draft, path)
        except BaseException:
            os.unlink(draft)
            raise
        # Nothing but its own, whatever else may be in there.
        others = sorted((entry for entry in os.scandir(place) if OWN.match(entry.name)),
                        key=lambda entry: entry.stat(follow_symlinks=False).st_mtime)
        for entry in others[:-MAX_KEPT]:
            os.unlink(entry.path)
    except OSError:
        pass


def lyrics(title, artist, album, length):
    title, artist = tidy(one_line(title), one_line(artist))
    album = one_line(album)
    name = hashlib.sha256(json.dumps([title, artist, album, length]).encode()).hexdigest()[:32]
    path = os.path.join(folder(), name + ".json")
    answer = kept(path)
    if answer is None:
        try:
            answer = digest(look_up(title, artist, album, length))
        except Offline:
            return {"state": "offline", "synced": False, "lines": []}
        keep(path, answer)
    return answer


def late(*_):
    raise Offline


def main():
    signal.signal(signal.SIGALRM, late)
    signal.alarm(DEADLINE)
    given = json.loads(sys.stdin.buffer.read(20000))
    print(json.dumps(lyrics(str(given["title"]), str(given["artist"]), str(given["album"]), int(given["length"]))))


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        os._exit(0)
