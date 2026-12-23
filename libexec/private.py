#!/usr/bin/python3
"""Keeps what Omabento saves for the user's own eyes.

  private.py close FOLDER...   make Omabento's folders, and shut everyone else out
                               of them and of the files it keeps there
  private.py write PATH        put standard input in a file nobody else can read

Run with python3 -I. Standard library only.
"""

import os
import signal
import stat
import sys
import tempfile

# What Omabento keeps right in its folders. Its notes have one of their own.
FILES = ("config.json", "snippets.json", "timer.json", "shelf.json")
NOTES = "notes"


def tighten(name, folder=None):
    """Leaves a file or folder to the user alone. Never what a link leads to, or what isn't theirs."""
    try:
        descriptor = os.open(name, os.O_PATH | os.O_NOFOLLOW, dir_fd=folder)
    except OSError:
        return
    try:
        found = os.fstat(descriptor)
        mode = stat.S_IMODE(found.st_mode)
        if mode & 0o077 and found.st_uid == os.getuid() and (stat.S_ISREG(found.st_mode) or stat.S_ISDIR(found.st_mode)):
            os.chmod(f"/proc/self/fd/{descriptor}", mode & 0o700)
    except OSError:
        pass
    finally:
        os.close(descriptor)


def close(place):
    os.makedirs(place, mode=0o700, exist_ok=True)
    # Someone who has put a link here decides who may look into the folder
    # behind it, but the files are Omabento's all the same.
    tighten(place)
    folder = os.open(place, os.O_RDONLY | os.O_DIRECTORY)
    try:
        for name in FILES:
            tighten(name, folder)
        tighten(NOTES, folder)
        try:
            notes = os.open(NOTES, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=folder)
        except OSError:
            return
        try:
            for name in os.listdir(notes):
                if name.endswith(".md"):
                    tighten(name, notes)
        finally:
            os.close(notes)
    finally:
        os.close(folder)


def same(path, content):
    try:
        with open(path, "rb") as handle:
            return handle.read(len(content) + 1) == content
    except OSError:
        return False


def write(path, content):
    """All at once, and private from its first byte on."""
    path = os.path.realpath(path)
    if same(path, content):
        # Whatever watches the file needn't look at it again.
        tighten(path)
        return
    place = os.path.dirname(path)
    os.makedirs(place, mode=0o700, exist_ok=True)
    descriptor, draft = tempfile.mkstemp(prefix=".omabento-", dir=place)
    try:
        with open(descriptor, "wb") as handle:
            handle.write(content)
        os.replace(draft, path)
    except BaseException:
        os.unlink(draft)
        raise


def main(arguments):
    if len(arguments) >= 2 and arguments[0] == "close":
        for place in arguments[1:]:
            try:
                close(place)
            except OSError as error:
                print(f"{place}: {error.strerror}", file=sys.stderr)
    elif len(arguments) == 2 and arguments[0] == "write":
        # Stopped halfway, it takes its draft away.
        signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
        try:
            write(arguments[1], sys.stdin.buffer.read())
        except OSError as error:
            print(f"{arguments[1]}: {error.strerror}", file=sys.stderr)
            return 1
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
