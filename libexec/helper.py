#!/usr/bin/python3
"""Reads /proc, sockets and the notes folder for Omabento, as JSON.

  helper.py processes [--every SECONDS]   one reading, or a line for each until
                                          stdin closes
  helper.py ports [--udp]                 listening ports, once
  helper.py signal PID START TERM|KILL [--tree]
  helper.py notes FOLDER                  titles and dates, newest first

Run with python3 -I. Standard library only.
"""

import json
import os
import pwd
import re
import select
import signal
import subprocess
import sys
import time

HZ = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
ME = os.getuid()

# Ending one of these ends the session, whatever else it was meant to do.
SESSION = {
    "Hyprland", "start-hyprland", "systemd", "dbus-broker", "dbus-broker-launch", "dbus-daemon",
    "greetd", "sddm", "login", "uwsm", "Xwayland",
}

MAX_NOTES = 500
# More than any one screen of notes; a longer one is for an editor.
MAX_NOTE = 100_000
MAX_ROWS = 5000


class Gone(Exception):
    """The process ended, or its pid belongs to another one by now."""


# --- processes ---------------------------------------------------------------

def read(path, limit=65536):
    with open(path, "rb") as handle:
        return handle.read(limit)


def read_process(pid):
    """One process's /proc entry, or None if it is gone or a kernel thread."""
    try:
        stat = read(f"/proc/{pid}/stat").decode("utf-8", "replace")
        owner = os.stat(f"/proc/{pid}").st_uid
    except OSError:
        return None
    # The name is in brackets and may hold spaces and brackets of its own.
    end = stat.rfind(")")
    comm = stat[stat.find("(") + 1:end]
    fields = stat[end + 2:].split()
    state, parent = fields[0], int(fields[1])
    if pid == 2 or parent == 2 or state in "ZX":
        return None
    return {
        "pid": pid, "parent": parent, "comm": comm, "owner": owner,
        "ticks": int(fields[11]) + int(fields[12]), "start": int(fields[19]),
        "memory": int(fields[21]) * PAGE,
    }


def one_line(text):
    """A script given with -c has line breaks, and any program may rename itself."""
    return " ".join(text.split())


def command_line(pid):
    try:
        raw = read(f"/proc/{pid}/cmdline", 4096)
    except OSError:
        return []
    return [part.decode("utf-8", "replace") for part in raw.rstrip(b"\0").split(b"\0") if part]


def display_name(comm, arguments):
    """The kernel cuts names at 15 characters; the command line has the rest."""
    if len(comm) >= 15:
        for argument in arguments[:2]:
            base = os.path.basename(argument.split(" ")[0])
            if base.startswith(comm):
                return base
    return comm


def user_name(uid, cache={}):
    if uid not in cache:
        try:
            cache[uid] = pwd.getpwuid(uid).pw_name
        except KeyError:
            cache[uid] = str(uid)
    return cache[uid]


def ancestors():
    """This helper's parents: the shell showing the panel, and what runs it."""
    found = {1}
    pid = os.getpid()
    while pid > 1 and pid not in found:
        found.add(pid)
        entry = read_process(pid)
        pid = entry["parent"] if entry else 0
    return found


def is_guarded(entry, parents):
    return entry["pid"] in parents or entry["comm"] in SESSION


def scan():
    found = {}
    for name in os.listdir("/proc"):
        if name.isdigit():
            entry = read_process(int(name))
            if entry:
                found[entry["pid"]] = entry
    return found


def describe(entry, parents):
    arguments = command_line(entry["pid"])
    return {
        "pid": entry["pid"], "parent": entry["parent"], "start": entry["start"],
        "name": one_line(display_name(entry["comm"], arguments))[:200], "command": one_line(" ".join(arguments))[:1000],
        "user": user_name(entry["owner"]), "mine": entry["owner"] == ME,
        "guarded": is_guarded(entry, parents), "memory": entry["memory"],
    }


def reading(before, after, seconds, parents):
    rows = []
    for pid, entry in after.items():
        if pid == os.getpid():
            continue
        row = describe(entry, parents)
        old = before.get(pid)
        spent = entry["ticks"] - old["ticks"] if old and old["start"] == entry["start"] else 0
        # As top counts it: 100 is one core kept busy.
        row["cpu"] = round(max(0, spent) / HZ / seconds * 100, 1) if seconds > 0 else 0
        rows.append(row)
        if len(rows) == MAX_ROWS:
            break
    return rows


def watch_processes(every):
    parents = ancestors()
    before, then = scan(), time.monotonic()
    # A first reading soon, so the list isn't empty for a whole interval.
    wait = 0.25
    while True:
        if every > 0:
            # Closing stdin is how the panel says it is done with the list.
            ready, _, _ = select.select([sys.stdin], [], [], wait)
            if ready and not sys.stdin.buffer.read1(1024):
                return
        else:
            time.sleep(wait)
        after, now = scan(), time.monotonic()
        print(json.dumps({"processes": reading(before, after, now - then, parents)}), flush=True)
        if every <= 0:
            return
        before, then, wait = after, now, every


# --- signals -----------------------------------------------------------------

def hold(pid, start):
    """A pidfd for exactly this process; it can't come to mean another one."""
    try:
        descriptor = os.pidfd_open(pid)
    except OSError as error:
        raise Gone from error
    # Checked after opening, so the pid can't change hands in between.
    entry = read_process(pid)
    if not entry or entry["start"] != start:
        os.close(descriptor)
        raise Gone
    return descriptor, entry


def tree(pid):
    """pid's descendants, children after their parents."""
    children = {}
    everything = scan()
    for entry in everything.values():
        children.setdefault(entry["parent"], []).append(entry)
    found, queue = [], [pid]
    while queue:
        for entry in children.get(queue.pop(0), []):
            found.append(entry)
            queue.append(entry["pid"])
    return found


def send(pid, start, name, whole_tree):
    """What happened, as a word: ok, gone, guarded, denied."""
    parents = ancestors()
    number = getattr(signal, "SIG" + name)
    try:
        descriptor, entry = hold(pid, start)
    except Gone:
        return "gone"
    if is_guarded(entry, parents):
        return "guarded"

    held = [(descriptor, entry)]
    if whole_tree:
        for child in tree(pid):
            if is_guarded(child, parents):
                return "guarded"
            try:
                held.append(hold(child["pid"], child["start"]))
            except Gone:
                pass

    denied = []
    for descriptor, entry in held:
        try:
            signal.pidfd_send_signal(descriptor, number)
        except ProcessLookupError:
            pass
        except PermissionError:
            denied.append(f"{entry['pid']}:{os.fstat(descriptor).st_ino}")
    if not denied:
        return "ok"
    # Someone else's process needs an administrator. kill takes the pidfd's
    # inode with the pid, and refuses if the pid has moved on by the time the
    # password is typed. Nothing the user can write to runs as root.
    result = subprocess.run(["/usr/bin/pkexec", "/usr/bin/kill", "-s", name, "--", *denied],
                            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return "ok" if result.returncode == 0 else "denied"


# --- ports -------------------------------------------------------------------

def parse_sockets(text, protocol):
    """The lines of `ss -Hlnpe`, one entry per socket."""
    entries = []
    for line in text.splitlines():
        fields = line.split()
        if len(fields) < 5:
            continue
        address, _, port = fields[3].rpartition(":")
        if not port.isdigit():
            continue
        # Programs name themselves, and could put anything between the brackets.
        users, _, rest = " ".join(fields[5:]).rpartition("))")
        owner = re.search(r"\buid:(\d+)", rest)
        unit = re.search(r"\bcgroup:(\S+)", rest)
        inode = re.search(r"\bino:(\d+)", rest)
        name = unit.group(1).rstrip("/").rsplit("/", 1)[-1] if unit else ""
        entries.append({
            "protocol": protocol, "port": int(port), "address": address,
            "pids": sorted({int(pid) for pid in re.findall(r"\bpid=(\d{1,9})", users)}),
            "inode": int(inode.group(1)) if inode else 0,
            # ss leaves the uid out when it is root's.
            "uid": int(owner.group(1)) if owner else 0,
            "unit": name if name.endswith(".service") else "",
        })
    return entries


def holds(pid, inode):
    """Whether the process really has this socket."""
    try:
        with os.scandir(f"/proc/{pid}/fd") as descriptors:
            return any(os.readlink(entry.path) == f"socket:[{inode}]" for entry in descriptors)
    except OSError:
        return False


def merge_sockets(entries, holds=holds):
    """One row per port and program, however many addresses it listens on."""
    rows = {}
    for entry in entries:
        # Workers forked after listening share the socket; the first pid is
        # the one that opened it.
        pid = next((pid for pid in entry["pids"][:50] if holds(pid, entry["inode"])), 0)
        key = (entry["protocol"], entry["port"], pid or (entry["unit"], entry["uid"]))
        row = rows.setdefault(key, {**entry, "pid": pid, "addresses": []})
        if entry["address"] not in row["addresses"]:
            row["addresses"].append(entry["address"])
    return sorted(rows.values(), key=lambda row: (row["port"], row["protocol"], row["pid"]))


def list_ports(udp):
    entries = []
    for protocol, flag in [("tcp", "t")] + ([("udp", "u")] if udp else []):
        result = subprocess.run(["ss", f"-Hlnpe{flag}"], capture_output=True, text=True, timeout=5,
                                env={**os.environ, "LC_ALL": "C"})
        entries += parse_sockets(result.stdout, protocol)

    parents = ancestors()
    ports = []
    for row in merge_sockets(entries)[:MAX_ROWS]:
        port = {
            "protocol": row["protocol"], "port": row["port"], "addresses": row["addresses"],
            "unit": row["unit"], "user": user_name(row["uid"]), "mine": row["uid"] == ME,
            "pid": 0, "start": 0, "name": "", "command": "", "guarded": False,
        }
        entry = read_process(row["pid"]) if row["pid"] else None
        if entry:
            about = describe(entry, parents)
            port.update({key: about[key] for key in ("pid", "start", "name", "command", "user", "mine", "guarded")})
        ports.append(port)
    return ports


# --- notes -------------------------------------------------------------------

def summarize(text):
    """The first line that says something, without its Markdown, and the next."""
    lines = [re.sub(r"^(#+|[-*+>]|\d+\.)\s+(\[[ xX]\]\s+)?", "", line.strip()) for line in text.splitlines()]
    lines = [line for line in lines if line]
    return (lines[0] if lines else "")[:200], " ".join(lines[1:4])[:300]


def list_notes(folder):
    notes = []
    try:
        entries = list(os.scandir(folder))
    except FileNotFoundError:
        return notes
    for entry in entries:
        if entry.name.startswith(".") or not entry.name.endswith(".md"):
            continue
        try:
            if not entry.is_file():
                continue
            found = entry.stat()
            title, excerpt = summarize(read(entry.path, 4096).decode("utf-8", "replace"))
        except OSError:
            continue
        notes.append({"file": entry.name, "title": title, "excerpt": excerpt, "modified": found.st_mtime,
                      "long": found.st_size > MAX_NOTE})
    notes.sort(key=lambda note: note["modified"], reverse=True)
    return notes[:MAX_NOTES]


# -----------------------------------------------------------------------------

def main(arguments):
    command, rest = (arguments[0], arguments[1:]) if arguments else ("", [])
    if command == "processes":
        every = float(rest[rest.index("--every") + 1]) if "--every" in rest else 0
        watch_processes(every)
    elif command == "ports":
        print(json.dumps({"ports": list_ports("--udp" in rest)}))
    elif command == "signal" and len(rest) >= 3 and rest[2] in ("TERM", "KILL"):
        print(json.dumps({"result": send(int(rest[0]), int(rest[1]), rest[2], "--tree" in rest)}))
    elif command == "notes" and rest:
        print(json.dumps({"notes": list_notes(rest[0])}))
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except BrokenPipeError:
        os._exit(0)
