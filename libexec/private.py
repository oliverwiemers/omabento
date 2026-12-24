#!/usr/bin/python3
"""Keeps what Omabento saves for the user's own eyes.

  private.py close CONFIG DATA STATE     make Omabento's folders, shut everyone else
                                         out of them and of the files it keeps there,
                                         deliver what was left, and say as JSON which
                                         of them something may be saved in
  private.py write PATH                  put standard input, which ends with a zero
                                         byte, in a file nobody else can read
  private.py deliver CONFIG DATA STATE   put what the shell still had in hand when it
                                         went away where it belongs

Run with python3 -I. Standard library only.
"""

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
# In the state folder: what couldn't be written the usual way any more, as
# { path: content }. The shell can't choose the permissions of a file it makes,
# but keeps those of one that is there. So these are there before they are
# needed, one for each core/StoredFile.qml, in a folder nobody else can enter.
UNSAVED = "unsaved"
SLOTS = ("config", "snippets", "timer", "shelf", "note", "added")

# What write() makes first. Older than a minute, nobody is at work on it any more.
DRAFT = re.compile(r"\.omabento-\w{8,16}")

FOLDER = os.O_RDONLY | os.O_DIRECTORY | os.O_CLOEXEC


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
        for name in SLOTS:
            os.close(os.open(name, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, 0o600, dir_fd=folder))
            if not tighten(name, folder):
                return False
        return True
    finally:
        os.close(folder)


def same(name, folder, content):
    try:
        descriptor = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, dir_fd=folder)
        with open(descriptor, "rb") as handle:
            return handle.read(len(content) + 1) == content
    except OSError:
        return False


def write(path, content):
    """All at once, and private from its first byte on, or not at all."""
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
            os.replace(draft, name, src_dir_fd=folder, dst_dir_fd=folder)
        except BaseException:
            os.unlink(draft, dir_fd=folder)
            raise
    finally:
        os.close(folder)


def belongs(path, folders):
    """Whether it is one of the files Omabento keeps."""
    place, name = os.path.split(path)
    return (any(place == folders[kind] and name in FILES[kind] for kind in FILES)
            or place == os.path.join(folders["data"], NOTES) and name.endswith(".md"))


def newer(path, moment):
    """Whether someone has written the file since. What is written side by side isn't meant."""
    try:
        return os.stat(path).st_mtime > moment + 2
    except OSError:
        return False


def deliver(folders):
    try:
        folder = os.open(os.path.join(folders["state"], UNSAVED), FOLDER | os.O_NOFOLLOW)
    except OSError:
        return
    try:
        if not trusted(folder):
            return
        # The next shell may have begun with it already.
        fcntl.flock(folder, fcntl.LOCK_EX)
        for name in SLOTS:
            try:
                descriptor = os.open(name, os.O_RDWR | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, dir_fd=folder)
            except OSError:
                continue
            with open(descriptor, "r+b", buffering=0) as handle:
                moment = os.fstat(descriptor).st_mtime
                try:
                    left = json.loads(handle.readall() or b"{}")
                    files = [(path, content.encode(errors="replace")) for path, content in left.items()]
                except (ValueError, AttributeError):
                    files = []
                kept = False
                for path, content in files:
                    if not belongs(path, folders) or newer(path, moment):
                        continue
                    try:
                        write(path, content)
                    except OSError as error:
                        print(f"{path}: {error.strerror}", file=sys.stderr)
                        kept = True
                # What found no place stays for the next time.
                if files and not kept:
                    handle.truncate(0)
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
        print(json.dumps(fit))
    elif verb == "deliver" and len(arguments) == 4:
        deliver(dict(zip(FILES, arguments[1:])))
    elif verb == "write" and len(arguments) == 2:
        content = sys.stdin.buffer.read()
        # A shell that went away in the middle of it hasn't said everything.
        if not content.endswith(b"\0"):
            print(f"{arguments[1]}: cut short", file=sys.stderr)
            return 1
        try:
            write(arguments[1], content[:-1])
        except OSError as error:
            print(f"{arguments[1]}: {error.strerror}", file=sys.stderr)
            return 1
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
