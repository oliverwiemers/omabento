#!/usr/bin/env python3
"""The lyrics of one song from lrclib.net, as JSON.

  lyrics.py --title TITLE --artist ARTIST --length SECONDS [--album ALBUM]

The only part of Omabento that goes online, and only once its user has
switched lyrics on. What it sends are these four things. What comes back is
kept in ~/.cache/omabento/lyrics, so a song is asked for once.

Prints {"state": ..., "synced": bool, "lines": [[milliseconds, text], ...]};
state is found, instrumental, none or offline. Without times, the first of
each pair is 0.

Run with python3 -I. Standard library only.
"""

import argparse
import hashlib
import http.client
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

SERVER = os.environ.get("OMABENTO_LYRICS_SERVER", "https://lrclib.net")
TIMEOUT = 8
MAX_ANSWER = 1_000_000
MAX_LINES = 1000
MAX_TEXT = 300
# Someone may write them down later; until then, once a week is enough.
ASK_AGAIN = 7 * 86400
MAX_KEPT = 1000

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


def fetch(path, query):
    """The answer to one question, or None if there is none."""
    url = f"{SERVER}{path}?{urllib.parse.urlencode(query)}"
    request = urllib.request.Request(url, headers={"User-Agent": "lyrics-client", "Accept": "application/json"})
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
    except ValueError as error:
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
    shift = re.search(r"^\s*\[offset:\s*([+-]?\d{1,6})\s*\]", text, re.MULTILINE)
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
        age = time.time() - os.stat(path).st_mtime
        with open(path, encoding="utf-8") as handle:
            answer = json.load(handle)
        if not isinstance(answer["lines"], list) or answer["state"] == "none" and age > ASK_AGAIN:
            return None
        return answer
    except (OSError, ValueError, KeyError, TypeError):
        return None


def keep(path, answer):
    try:
        os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
        with open(path + ".new", "w", encoding="utf-8") as handle:
            json.dump(answer, handle, ensure_ascii=False)
        os.replace(path + ".new", path)
        others = sorted(os.scandir(os.path.dirname(path)), key=lambda entry: entry.stat().st_mtime)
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


def main(arguments):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--title", required=True)
    parser.add_argument("--artist", required=True)
    parser.add_argument("--album", default="")
    parser.add_argument("--length", type=int, required=True)
    given = parser.parse_args(arguments)
    print(json.dumps(lyrics(given.title, given.artist, given.album, given.length)))


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except BrokenPipeError:
        os._exit(0)
