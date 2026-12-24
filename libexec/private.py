#!/usr/bin/python3
"""Keeps what Omabento saves for the user's own eyes.

  private.py close CONFIG DATA STATE     make Omabento's folders, shut everyone else
                                         out of them and of the files it keeps there,
                                         deliver what was left, and say as JSON which
                                         of them something may be saved in, and what
                                         was "kept" beside a file
  private.py write CONFIG DATA STATE     put what standard input says, which ends with
                                         a zero byte, in a file nobody else can read
  private.py deliver CONFIG DATA STATE   put what the shell still had in hand when it
                                         went away where it belongs

What there is to write is { path: { "text": ..., "over": [...] } }. "over" is what the
file held when the text was begun. If it holds anything else by now, someone else has
written there, and both are kept: a note gets a second one beside it, anything else a
copy in unsaved/. write then says where, as JSON, and ends with 3.

Run with python3 -I. Standard library only.
"""

import contextlib
import ctypes
import errno
import fcntl
import json
import os
import re
import signal
import stat
import sys
import time

# What Omabento keeps right in its folders. Its notes have one of their own.
FILES = {"config": ("config.json", "snippets.json"), "data": (), "state": ("timer.json", "shelf.json")}
NOTES = "notes"
# In the state folder: what couldn't be written the usual way any more. The
# shell can't choose the permissions of a file it makes, but keeps those of one
# that is there. So these are there before they are needed, one for each
# core/StoredFile.qml, in a folder nobody else can enter.
UNSAVED = "unsaved"
SLOTS = ("config", "snippets", "timer", "shelf", "note", "added")
# What found no place at one start and is tried again at the next. The shell
# needs its slots for itself.
LEFT = re.compile(r"left-[0-9a-f]{16}")
# Copies of what someone else had changed as well. They are the user's to look at.
COPY = re.compile(r"(config|snippets|timer|shelf)( \(\d+\))*\.json")

# What write() makes first. Older than a minute, nobody is at work on it any more.
DRAFT = re.compile(r"\.omabento-\w{8,16}")

FOLDER = os.O_RDONLY | os.O_DIRECTORY | os.O_CLOEXEC

# From linux/fs.h, for renameat2, and what a file system answers that can't.
NOREPLACE, EXCHANGE = 1, 2
UNABLE = (errno.EINVAL, errno.ENOSYS, errno.EOPNOTSUPP)


class Changed(Exception):
    """A file holds something else than what was to be replaced."""


def tighten(name, folder=None):
    """Leaves a file or folder to the user alone, and tells whether it is.

    Never what a link leads to, or what isn't theirs."""
    try:
        descriptor = os.open(name, os.O_PATH | os.O_NOFOLLOW | os.O_CLOEXEC, dir_fd=folder)
    except OSError:
        return False
    try:
        found = os.fstat(descriptor)
        if found.st_uid != os.getuid() or not (stat.S_ISREG(found.st_mode) or stat.S_ISDIR(found.st_mode)):
            return False
        if found.st_mode & 0o077:
            os.chmod(f"/proc/self/fd/{descriptor}", stat.S_IMODE(found.st_mode) & 0o700)
        # Some file systems take no permissions, and don't say so.
        return not os.fstat(descriptor).st_mode & 0o077
    except OSError:
        return False
    finally:
        os.close(descriptor)


def trusted(descriptor):
    """Whether a folder is the user's, and nobody else can put anything in it."""
    found = os.fstat(descriptor)
    return stat.S_ISDIR(found.st_mode) and found.st_uid == os.getuid() and not found.st_mode & 0o022


def shut(name, folder=None):
    """Closes a folder, and tells whether something may be saved in it.

    Someone who has put a link here decides who may look into the folder behind
    it. The files are Omabento's all the same, and private one by one."""
    private = tighten(name, folder)
    if not private and not stat.S_ISLNK(os.lstat(name, dir_fd=folder).st_mode):
        return False
    descriptor = os.open(name, FOLDER, dir_fd=folder)
    try:
        return trusted(descriptor)
    finally:
        os.close(descriptor)


def sweep(folder):
    """Takes away drafts of a write() that was killed."""
    for name in filter(DRAFT.fullmatch, os.listdir(folder)):
        try:
            found = os.lstat(name, dir_fd=folder)
            if stat.S_ISREG(found.st_mode) and found.st_mtime < time.time() - 60:
                os.unlink(name, dir_fd=folder)
        except FileNotFoundError:
            # It was finished just now.
            pass


def close(kind, place):
    os.makedirs(place, mode=0o700, exist_ok=True)
    fit = shut(place)
    folder = os.open(place, FOLDER)
    try:
        sweep(folder)
        for name in FILES[kind]:
            tighten(name, folder)
        if kind != "data":
            return fit
        try:
            fit = shut(NOTES, folder) and fit
        except FileNotFoundError:
            return fit
        try:
            notes = os.open(NOTES, FOLDER | os.O_NOFOLLOW, dir_fd=folder)
        except NotADirectoryError:
            # A link, and what is behind it is let be.
            return fit
        try:
            sweep(notes)
            for name in os.listdir(notes):
                if name.endswith(".md"):
                    tighten(name, notes)
        finally:
            os.close(notes)
        return fit
    finally:
        os.close(folder)


def prepare(state):
    """Has the files ready for what is left, and tells whether they are."""
    place = os.path.join(state, UNSAVED)
    try:
        os.mkdir(place, 0o700)
    except FileExistsError:
        pass
    if not tighten(place):
        return False
    folder = os.open(place, FOLDER | os.O_NOFOLLOW)
    try:
        sweep(folder)
        for name in SLOTS:
            os.close(os.open(name, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, 0o600, dir_fd=folder))
            if not tighten(name, folder):
                return False
        return True
    finally:
        os.close(folder)


def kept(state):
    """The copies that wait for the user."""
    place = os.path.join(state, UNSAVED)
    return [os.path.join(place, name) for name in sorted(os.listdir(place)) if COPY.fullmatch(name)]


def same(name, folder, content):
    try:
        descriptor = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, dir_fd=folder)
        with open(descriptor, "rb") as handle:
            return handle.read(len(content) + 1) == content
    except OSError:
        return False


def readable(content):
    """Text without what isn't any. Qt and Python don't put the same in its place."""
    return content.decode("utf-8-sig", "ignore").replace("\ufffd", "")


def replaceable(name, folder, over):
    """Whether a file holds one of these. If there is none, nothing is lost either."""
    try:
        descriptor = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, dir_fd=folder)
        with open(descriptor, "rb") as handle:
            # The shell doesn't see the mark some editors begin a file with.
            if os.fstat(descriptor).st_size > max(map(len, over), default=0) + 3:
                return False
            return readable(handle.read()) in map(readable, over)
    except FileNotFoundError:
        return True
    except OSError:
        return False


def move(one, other, folder, how):
    """Renames a file in one step with the look at what is there, which Python has no word for."""
    if ctypes.CDLL(None, use_errno=True).renameat2(folder, os.fsencode(one), folder, os.fsencode(other), how):
        raise OSError(ctypes.get_errno(), os.strerror(ctypes.get_errno()))


def create(draft, name, folder):
    """Gives the draft its name, if nothing else has it."""
    try:
        move(draft, name, folder, NOREPLACE)
    except FileExistsError:
        raise Changed(name) from None
    except OSError as error:
        if error.errno not in UNABLE:
            raise
        if name in os.listdir(folder):
            raise Changed(name) from None
        os.rename(draft, name, src_dir_fd=folder, dst_dir_fd=folder)


def replace(draft, name, folder, over):
    """Puts the draft in a file's place, if that is one of these also at the very moment it goes."""
    if not replaceable(name, folder, over):
        raise Changed(name)
    there = os.lstat(draft, dir_fd=folder).st_ino
    try:
        move(draft, name, folder, EXCHANGE)
    except FileNotFoundError:
        return create(draft, name, folder)
    except OSError as error:
        if error.errno not in UNABLE:
            raise
        return os.replace(draft, name, src_dir_fd=folder, dst_dir_fd=folder)
    if replaceable(draft, folder, over):
        return os.unlink(draft, dir_fd=folder)
    # Someone was quicker, and gets the place back. Should they have written once
    # more by then, that comes out here, and is the one to go back.
    while True:
        out = os.lstat(draft, dir_fd=folder).st_ino
        try:
            move(draft, name, folder, EXCHANGE)
        except FileNotFoundError:
            create(draft, name, folder)
            raise Changed(name) from None
        if os.lstat(draft, dir_fd=folder).st_ino == there:
            raise Changed(name)
        there = out


def write(path, content, over=None):
    """All at once, and private from its first byte on, or not at all.

    Only in place of what is in `over`, or without it, where there is nothing."""
    place, name = os.path.split(os.path.realpath(path))
    os.makedirs(place, mode=0o700, exist_ok=True)
    folder = os.open(place, FOLDER | os.O_NOFOLLOW)
    try:
        if not trusted(folder):
            raise PermissionError(errno.EPERM, "its folder isn't the user's alone to write to")
        # Whatever watches the file needn't look at it again.
        if same(name, folder, content) and tighten(name, folder):
            return
        draft = f".omabento-{os.urandom(8).hex()}"
        descriptor = os.open(draft, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600, dir_fd=folder)
        try:
            with open(descriptor, "wb") as handle:
                if os.fstat(descriptor).st_mode & 0o077:
                    raise PermissionError(errno.EPERM, "nothing can be kept private there")
                handle.write(content)
                handle.flush()
                os.fsync(descriptor)
            # Not to be stopped while what comes out may have to go back.
            signal.pthread_sigmask(signal.SIG_BLOCK, {signal.SIGTERM})
            try:
                if over is None:
                    create(draft, name, folder)
                else:
                    replace(draft, name, folder, over)
            finally:
                signal.pthread_sigmask(signal.SIG_UNBLOCK, {signal.SIGTERM})
        except BaseException:
            # Stopped right after the exchange, there is none any more.
            with contextlib.suppress(FileNotFoundError):
                os.unlink(draft, dir_fd=folder)
            raise
    finally:
        os.close(folder)


def belongs(path, folders):
    """Whether it is one of the files Omabento keeps."""
    place, name = os.path.split(path)
    return (any(place == folders[kind] and name in FILES[kind] for kind in FILES)
            or place == os.path.join(folders["data"], NOTES) and name.endswith(".md")
            or place == os.path.join(folders["state"], UNSAVED) and COPY.fullmatch(name) is not None)


def aside(path, content, folders):
    """Keeps what has lost its place, never over anything else, and says where."""
    place, name = os.path.split(path)
    stem, ending = os.path.splitext(name)
    if place != os.path.join(folders["data"], NOTES):
        place = os.path.join(folders["state"], UNSAVED)
    # A name can be 255 bytes long, and a note's not much shorter.
    stem = os.fsencode(stem)[:190].decode(errors="ignore")
    for number in range(1, 1000):
        other = os.path.join(place, (f"{stem} ({number})" if number > 1 else stem) + ending)
        if other != path:
            try:
                # If it is there from the last time, stopped halfway, that is fine.
                write(other, content)
                return other
            except Changed:
                pass
    raise FileExistsError(errno.EEXIST, "there are too many copies of it")


def put(path, content, over, folders):
    """Writes a file, or keeps both if someone else has changed it. Says where it went."""
    try:
        write(path, content, over)
        return path
    except Changed:
        # What isn't Omabento's own can be made again.
        return aside(path, content, folders) if belongs(path, folders) else ""


def understood(message):
    """{ path: (content, over) } of what the shell says there is to write."""
    try:
        found = {}
        for path, entry in json.loads(message or b"{}").items():
            # 0.5.3 left the text alone, and nobody knows what it was to replace.
            text, over = (entry, []) if isinstance(entry, str) else (entry["text"], entry["over"])
            if os.path.isabs(path) and b"\0" not in os.fsencode(path):
                found[path] = text.encode(errors="replace"), [ground.encode(errors="replace") for ground in over]
        return found
    except (ValueError, AttributeError, KeyError, TypeError):
        return {}


def deliver(folders):
    place = os.path.join(folders["state"], UNSAVED)
    try:
        folder = os.open(place, FOLDER | os.O_NOFOLLOW)
    except OSError:
        return
    try:
        if not trusted(folder):
            return
        # The next shell may have begun with it already.
        fcntl.flock(folder, fcntl.LOCK_EX)
        # What has waited longest comes first.
        for name in [*filter(LEFT.fullmatch, sorted(os.listdir(folder))), *SLOTS]:
            try:
                descriptor = os.open(name, os.O_RDWR | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, dir_fd=folder)
            except OSError:
                continue
            with open(descriptor, "r+b", buffering=0) as handle:
                files = {path: entry for path, entry in understood(handle.readall()).items() if belongs(path, folders)}
                if not files:
                    continue
                lost = {}
                for path, (content, over) in files.items():
                    try:
                        put(path, content, over, folders)
                    except OSError as error:
                        print(f"{path}: {error.strerror}", file=sys.stderr)
                        lost[path] = {"text": content.decode(), "over": [ground.decode() for ground in over]}
                if lost and (name in SLOTS or len(lost) < len(files)):
                    try:
                        write(os.path.join(place, f"left-{os.urandom(8).hex()}"), json.dumps(lost).encode())
                    except OSError as error:
                        print(f"{place}: {error.strerror}", file=sys.stderr)
                        continue
                if name in SLOTS:
                    handle.truncate(0)
                elif len(lost) < len(files):
                    os.unlink(name, dir_fd=folder)
    finally:
        os.close(folder)


def main(arguments):
    # Stopped halfway, it takes its draft away.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    verb = arguments[0] if arguments else ""
    if verb == "close" and len(arguments) == 4:
        folders = dict(zip(FILES, arguments[1:]))
        fit = {}
        for kind, place in folders.items():
            try:
                fit[kind] = close(kind, place)
            except OSError as error:
                print(f"{place}: {error.strerror}", file=sys.stderr)
                fit[kind] = False
        try:
            fit[UNSAVED] = fit["state"] and prepare(folders["state"])
        except OSError as error:
            print(f"{folders['state']}: {error.strerror}", file=sys.stderr)
            fit[UNSAVED] = False
        deliver(folders)
        print(json.dumps({**fit, "kept": kept(folders["state"]) if fit[UNSAVED] else []}))
    elif verb == "deliver" and len(arguments) == 4:
        deliver(dict(zip(FILES, arguments[1:])))
    elif verb == "write" and len(arguments) == 4:
        message = sys.stdin.buffer.read()
        # A shell that went away in the middle of it hasn't said everything.
        files = understood(message[:-1]) if message.endswith(b"\0") else {}
        if len(files) != 1:
            print("cut short, or not one file", file=sys.stderr)
            return 1
        [(path, (content, over))] = files.items()
        try:
            where = put(path, content, over, dict(zip(FILES, arguments[1:])))
        except OSError as error:
            print(f"{path}: {error.strerror}", file=sys.stderr)
            return 1
        if where != path:
            print(json.dumps(where))
            return 3
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
