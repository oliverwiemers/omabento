#!/usr/bin/env python3
"""Files and packages for Omabento, as JSON.

  system.py files PATH...                size and kind of each
  system.py cleanup                      what could go, a line each as it is found
  system.py clean ID                     remove one of those for good
  system.py programs                     the packages installed on purpose
  system.py plan PACKAGE                 what goes with it, and what it leaves
  system.py uninstall PACKAGE [PATH...]  remove it, and put these leftovers of
                                         its plan in the trash

Run with python3 -I. Standard library only. What needs an administrator is a
single command through pkexec, and nothing the user can write to runs as root.
"""

import collections
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
LOCAL_DB = "/var/lib/pacman/local"
JOURNAL = "/var/log/journal"
JOURNAL_DAYS = 14
# Below this, a cache isn't worth a row.
WORTHWHILE = 10_000_000

# Without one of these the machine may not start, or not get back online.
VITAL = re.compile(
    r"^(base|linux(-.*)?|.*-ucode|limine|grub|refind|systemd(-.*)?|btrfs-progs|efibootmgr|mkinitcpio|dracut"
    r"|networkmanager|iwd|sudo|polkit|pacman|yay|paru|glibc|bash|mesa|(lib32-)?(vulkan|nvidia).*|cryptsetup|snapper"
    r"|kernel-modules-hook|sddm|greetd|pipewire(-.*)?|wireplumber|omarchy(-.*)?)$")
# Omarchy's base list has these too, but Omarchy itself offers to remove them.
OPTIONAL = {
    "aether", "cliamp", "libreoffice-fresh", "pinta", "obsidian", "omacut", "monologue", "omacalc", "omawrite",
    "hype", "signed", "fantasi", "flowtunes", "chromium", "papers", "gnome-disk-utility", "localsend",
}

# Names too common to tell whose a folder is.
COMMON = {
    "app", "applications", "autostart", "bin", "cache", "config", "data", "dbus-1", "dconf", "desktop", "electron",
    "environment.d", "fontconfig", "fonts", "git", "gtk-3.0", "gtk-4.0", "gvfs-metadata", "icons", "java", "keyrings",
    "local", "menus", "mime", "node", "npm", "omarchy", "pki", "pulse", "python", "python3", "share", "sh", "ssh",
    "gnupg", "systemd", "themes", "thumbnails", "trash", "user",
}
SUFFIXES = re.compile(r"-(bin|git|appimage|desktop|stable|beta|nightly|fresh|still|cli|qt|gtk|browser)$")


def say(value):
    print(json.dumps(value), flush=True)


def xdg(variable, fallback):
    given = os.environ.get(variable, "")
    return given if given.startswith("/") else os.path.join(HOME, fallback)


def cache_home():
    return xdg("XDG_CACHE_HOME", ".cache")


def data_home():
    return xdg("XDG_DATA_HOME", ".local/share")


def run(command, **options):
    return subprocess.run(command, capture_output=True, text=True, errors="replace", stdin=subprocess.DEVNULL,
                          env={**os.environ, "LC_ALL": "C"}, **options)


def disk_usage(path):
    """What du says, so hard links count once; 0 when it is gone."""
    result = run(["du", "-xsB1", "--", path])
    size = result.stdout.split("\t")[0]
    return int(size) if size.isdigit() else 0


def as_root(command):
    """ok, denied when the password wasn't given, or failed with the last line of what it said."""
    result = run(["pkexec", *command])
    if result.returncode == 0:
        return {"result": "ok"}
    if result.returncode in (126, 127):
        return {"result": "denied"}
    lines = [line for line in result.stderr.splitlines() if line.strip()]
    return {"result": "failed", "message": lines[-1][:300] if lines else ""}


# --- files -------------------------------------------------------------------

def describe(path):
    try:
        found = os.stat(path)
    except OSError:
        return {"path": path, "exists": False, "directory": False, "size": 0, "modified": 0}
    directory = stat.S_ISDIR(found.st_mode)
    return {"path": path, "exists": True, "directory": directory,
            "size": 0 if directory else found.st_size, "modified": found.st_mtime}


# --- cleaning up -------------------------------------------------------------

def open_paths():
    """(program, path) for every file one of the user's programs has open or mapped."""
    for pid in os.listdir("/proc"):
        if not pid.isdigit() or int(pid) == os.getpid():
            continue
        base = f"/proc/{pid}"
        paths = set()
        try:
            for descriptor in os.listdir(base + "/fd"):
                try:
                    paths.add(os.readlink(f"{base}/fd/{descriptor}"))
                except OSError:
                    pass
            with open(base + "/maps", errors="replace") as maps:
                paths.update(line[line.index("/"):].rstrip("\n") for line in maps if "/" in line)
            with open(base + "/comm", errors="replace") as comm:
                name = comm.read().strip()
        except OSError:
            continue
        for path in paths:
            yield name, path


def mounts():
    """(kind, path) for every file system in use."""
    try:
        with open("/proc/self/mountinfo", errors="surrogateescape") as table:
            lines = table.read().splitlines()
    except OSError:
        return []
    found = []
    for line in lines:
        before, _, after = line.partition(" - ")
        path = re.sub(r"\\([0-7]{3})", lambda code: chr(int(code[1], 8)), before.split()[4])
        found.append((after.split()[0], path))
    return found


def in_use(folder):
    """{entry of folder: a program that has something in it open, or what is mounted there}"""
    prefix = os.path.realpath(folder) + "/"
    users = {}
    for name, path in [*mounts(), *open_paths()]:
        if path.startswith(prefix):
            users.setdefault(path[len(prefix):].split("/")[0], name)
    return users


def caches():
    """Every folder in the cache folder with its size, as du finds them."""
    folder = cache_home()
    command = ["du", "-x0B1", "-d1", "--", folder]
    rest = b""
    with subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as du:
        while chunk := du.stdout.read1(65536):
            *lines, rest = (rest + chunk).split(b"\0")
            for line in lines:
                size, _, path = os.fsdecode(line).partition("\t")
                if path != folder and size.isdigit() and not os.path.islink(path):
                    yield os.path.basename(path), int(size)


def trash_folder():
    return os.path.join(data_home(), "Trash")


def cached_packages(options):
    """The files paccache would delete, and their size."""
    result = run(["paccache", "-dv", *options])
    folders = run(["pacman-conf", "CacheDir"]).stdout.split() or ["/var/cache/pacman/pkg/"]
    found = {}
    for line in result.stdout.splitlines():
        if ".pkg.tar" not in line or "/" in line:
            continue
        for folder in folders:
            try:
                found[line] = os.stat(os.path.join(folder, line)).st_size
                break
            except OSError:
                pass
    return found


def removal(packages):
    """(everything `pacman -Rs` would take, "") or ([], why it can't)."""
    result = run(["pacman", "-Rs", "--print", "--print-format", "%n", "--", *packages])
    if result.returncode == 0:
        return result.stdout.split(), ""
    # The reasons come on standard output, the error itself on the other.
    needed = re.findall(r"required by (\S+)", result.stdout + result.stderr)
    lines = [line for line in result.stderr.splitlines() if line.strip()]
    return [], ", ".join(dict.fromkeys(needed)) or (lines[-1][:300] if lines else "pacman")


def orphans():
    """Packages that came for another one's sake and that nothing needs any more."""
    defaults = omarchy_defaults()
    alone = [name for name in run(["pacman", "-Qtdq"]).stdout.split() if not guard(name, defaults)]
    names = removal(alone)[0] if alone else []
    return [] if any(guard(name, defaults) for name in names) else names


def old_journals():
    """Archived journals whose last entry is older than the two weeks that stay."""
    limit = time.time() - JOURNAL_DAYS * 86400
    size = 0
    for folder, _, files in os.walk(JOURNAL):
        for name in files:
            try:
                found = os.stat(os.path.join(folder, name))
            except OSError:
                continue
            # Only what has an @ is closed; the rest is being written to.
            if "@" in name and found.st_mtime < limit:
                size += found.st_blocks * 512
    return size


def cleanup():
    trash = trash_folder()
    try:
        count = len(os.listdir(trash + "/files"))
    except OSError:
        count = 0
    if count:
        say({"id": "trash", "size": disk_usage(trash), "count": count})

    gone = cached_packages(["-uk0"])
    if gone:
        say({"id": "uninstalled", "size": sum(gone.values()), "count": len([n for n in gone if not n.endswith(".sig")])})
    old = {name: size for name, size in cached_packages(["-k2"]).items() if name not in gone}
    if old:
        say({"id": "packages", "size": sum(old.values()), "count": len([n for n in old if not n.endswith(".sig")])})

    unneeded = orphans()
    if unneeded:
        say({"id": "orphans", "size": sum(package_size(name) for name in unneeded), "count": len(unneeded),
             "names": unneeded})

    journals = old_journals()
    if journals:
        say({"id": "journal", "size": journals, "count": 0})

    users = in_use(cache_home())
    for name, size in caches():
        if size >= WORTHWHILE:
            say({"id": "cache:" + name, "size": size, "count": 0, "by": users.get(name, "")})
    say({"done": True})


def delete_tree(path):
    """All of path, also what is marked read-only. True when nothing is left."""
    if os.path.islink(path) or not os.path.isdir(path):
        try:
            os.unlink(path)
        except OSError:
            pass
        return not os.path.lexists(path)
    real = os.path.realpath(path)
    if any(mount == real or mount.startswith(real + "/") for _, mount in mounts()):
        # A drive or a cloud folder: what is on it isn't part of this.
        return False
    shutil.rmtree(path, ignore_errors=True)
    if os.path.lexists(path):
        # A folder must be writable to be emptied. Never through a link: that
        # would change something elsewhere.
        try:
            os.chmod(path, 0o700)
            for folder, inner, _ in os.walk(path):
                for name in inner:
                    if not os.path.islink(os.path.join(folder, name)):
                        os.chmod(os.path.join(folder, name), 0o700)
        except OSError:
            pass
        shutil.rmtree(path, ignore_errors=True)
    return not os.path.lexists(path)


def clean_cache(name):
    folder = cache_home()
    path = os.path.join(folder, name)
    # Only what was listed: a folder of its own right inside the cache.
    if name in ("", ".", "..") or "/" in name or os.path.islink(path) or not os.path.isdir(path):
        return {"result": "gone"}
    user = in_use(folder).get(name)
    if user:
        return {"result": "busy", "by": user}
    size = disk_usage(path)
    if delete_tree(path):
        return {"result": "ok", "freed": size}
    return {"result": "partly", "freed": max(0, size - disk_usage(path))}


def empty_trash():
    trash = trash_folder()
    size = disk_usage(trash)
    complete = True
    # The files first: an entry without its file is forgotten, a file without
    # its entry is still there to be found.
    for part in ("files", "info"):
        folder = os.path.join(trash, part)
        if os.path.islink(folder) or not os.path.isdir(folder):
            continue
        for name in os.listdir(folder):
            complete = delete_tree(os.path.join(folder, name)) and complete
    try:
        os.unlink(os.path.join(trash, "directorysizes"))
    except OSError:
        pass
    return {"result": "ok" if complete else "partly", "freed": max(0, size - disk_usage(trash))}


def clean(name):
    if name == "trash":
        return empty_trash()
    if name.startswith("cache:"):
        return clean_cache(name[len("cache:"):])
    if name in ("packages", "uninstalled"):
        options = ["-k2"] if name == "packages" else ["-uk0"]
        size = sum(cached_packages(options).values())
        return {**as_root(["/usr/bin/paccache", "-r", *options]), "freed": size}
    if name == "orphans":
        names = orphans()
        if not names:
            return {"result": "gone"}
        size = sum(package_size(name) for name in names)
        return {**as_root(["/usr/bin/pacman", "-Rn", "--noconfirm", "--", *names]), "freed": size}
    if name == "journal":
        size = old_journals()
        return {**as_root(["/usr/bin/journalctl", f"--vacuum-time={JOURNAL_DAYS}d"]), "freed": size}
    return {"result": "gone"}


# --- packages ----------------------------------------------------------------

def fields(path):
    """One of pacman's local files: %NAME% lines, each followed by its values."""
    values, name = {}, None
    try:
        with open(path, errors="replace") as handle:
            for line in handle:
                line = line.rstrip("\n")
                if len(line) > 2 and line[0] == line[-1] == "%":
                    name = line[1:-1]
                    values[name] = []
                elif line and name:
                    values[name].append(line)
    except OSError:
        pass
    return values


def package_folder(name):
    for folder in os.listdir(LOCAL_DB):
        # <name>-<version>-<release>
        if folder.rsplit("-", 2)[0] == name:
            return os.path.join(LOCAL_DB, folder)
    return ""


def package_size(name):
    folder = package_folder(name)
    size = fields(folder + "/desc").get("SIZE", ["0"])[0] if folder else "0"
    return int(size) if size.isdigit() else 0


def installed():
    """{name: what pacman knows about it, with its folder}"""
    found = {}
    for folder in os.listdir(LOCAL_DB):
        about = fields(f"{LOCAL_DB}/{folder}/desc")
        if about.get("NAME"):
            found[about["NAME"][0]] = {**about, "folder": f"{LOCAL_DB}/{folder}"}
    return found


def package_files(about):
    return fields(about["folder"] + "/files").get("FILES", [])


def desktop_entries(files, root="/"):
    """What a package's launchers say about themselves, hidden ones too."""
    entries = []
    for path in files:
        if not re.fullmatch(r"usr/(local/)?share/applications/[^/]+\.desktop", path):
            continue
        entry = {"id": os.path.basename(path)[:-len(".desktop")]}
        try:
            with open(os.path.join(root, path), errors="replace") as handle:
                section = ""
                for line in handle:
                    line = line.strip()
                    if line.startswith("["):
                        section = line
                    elif section == "[Desktop Entry]":
                        key, _, value = line.partition("=")
                        entry.setdefault(key.strip(), value.strip())
        except OSError:
            continue
        entries.append(entry)
    return entries


def omarchy_defaults():
    try:
        return set(run(["omarchy-pkg-defaults"]).stdout.split()) - OPTIONAL
    except OSError:
        return set()


def plain_name(package):
    while True:
        shorter = SUFFIXES.sub("", package)
        if shorter == package:
            return package
        package = shorter


def guard(name, defaults):
    if VITAL.match(name):
        return "system"
    return "omarchy" if name in defaults else ""


def programs():
    packages = installed()
    defaults = omarchy_defaults()
    needed_by = collections.defaultdict(list)
    for name, about in packages.items():
        for wanted in about.get("DEPENDS", []):
            needed_by[re.split(r"[<>=]", wanted)[0]].append(name)
    rows = []
    for name, about in packages.items():
        if about.get("REASON", ["0"])[0] == "1":
            continue
        shown = [entry for entry in desktop_entries(package_files(about))
                 if entry.get("NoDisplay", "").lower() != "true" and entry.get("Name")]
        # Of several launchers, the one called like the package, or the plainest.
        shown.sort(key=lambda entry: (entry["id"].lower() not in (name, plain_name(name)), len(entry["Name"])))
        rows.append({
            "package": name, "name": shown[0]["Name"][:200] if shown else name, "app": bool(shown),
            "about": about.get("DESC", [""])[0][:300], "version": about.get("VERSION", [""])[0],
            "size": int(about.get("SIZE", ["0"])[0]), "guard": guard(name, defaults),
            "neededBy": sorted(needed_by[name])[:5],
        })
    return rows


# --- leftovers ---------------------------------------------------------------

def names_of(about, files, root="/"):
    """What a program's own folders may be called, in lower case, and whose folder they may be in."""
    package = about["NAME"][0]
    names = {package, plain_name(package)}
    for entry in desktop_entries(files, root):
        names.add(entry["id"])
        names.add(entry.get("StartupWMClass", ""))
        names.add(entry.get("Name", ""))
    commands = [os.path.basename(path) for path in files if re.fullmatch(r"usr/bin/[^/]+", path)]
    # A package with a drawer full of commands isn't called after any of them.
    if len(commands) <= 6:
        names.update(commands)
    names = {name.lower() for name in names if len(name) >= 2} - COMMON
    vendors = {name for name in names if len(name) >= 4}
    site = re.match(r"https?://(?:[^/]*\.)?([^./]+)\.[a-z]+(?:/|$)", about.get("URL", [""])[0])
    if site and len(site.group(1)) >= 4 and site.group(1) not in ("github", "gitlab"):
        vendors.add(site.group(1).lower())
    return names, vendors


def leftover_places():
    """(folder, kind); data may be the user's own work, so nothing ticks that by itself."""
    return [
        (xdg("XDG_CONFIG_HOME", ".config"), "settings"),
        (cache_home(), "cache"),
        (xdg("XDG_STATE_HOME", ".local/state"), "settings"),
        (data_home(), "data"),
    ]


def leftovers(names, vendors, taken):
    """Files and folders called just like the program. `taken` are names another program goes by."""
    names = names - taken
    found = []

    def entries(folder):
        try:
            return sorted(os.scandir(folder), key=lambda entry: entry.name)
        except OSError:
            return []

    def add(entry, kind):
        found.append({"path": entry.path, "kind": kind, "size": disk_usage(entry.path)})

    def matches(name):
        name = name.lower()
        return name in names or re.sub(r"\.(desktop|conf|json|toml|ini)$", "", name) in names \
            or re.sub(r"-flags\.conf$", "", name) in names

    for folder, kind in leftover_places():
        for entry in entries(folder):
            if matches(entry.name):
                add(entry, kind)
            elif entry.is_dir(follow_symlinks=False) and entry.name.lower() not in taken and (
                    entry.name in ("autostart", "applications")
                    or any(entry.name.lower().startswith(vendor) for vendor in vendors)):
                # BraveSoftware/Brave-Browser, autostart/signal.desktop
                for inner in entries(entry.path):
                    if matches(inner.name):
                        add(inner, "settings" if entry.name in ("autostart", "applications") else kind)
    for entry in entries(HOME):
        if entry.name.startswith(".") and entry.name.lower()[1:] in names:
            add(entry, "data")
    return found


def running(files):
    """The programs of a package that run right now."""
    names = set()
    paths = {"/" + path for path in files}
    for pid in os.listdir("/proc"):
        if pid.isdigit():
            try:
                # Updated while it ran, it still runs the old file.
                path = os.readlink(f"/proc/{pid}/exe").removesuffix(" (deleted)")
            except OSError:
                continue
            if path in paths:
                names.add(os.path.basename(path))
    return sorted(names)


def plan(package):
    packages = installed()
    if package not in packages:
        return {"error": "gone"}
    defaults = omarchy_defaults()
    if guard(package, defaults):
        return {"error": guard(package, defaults)}
    names, reason = removal([package])
    if not names:
        return {"error": "needed", "by": reason}
    # Nothing of Omarchy's leaves as someone's dependency either.
    kept = [name for name in names if guard(name, defaults)]
    if kept:
        return {"error": "omarchy", "by": ", ".join(kept)}
    about = packages[package]
    files = package_files(about)
    own, vendors = names_of(about, files)
    taken = set()
    for name in packages:
        if name not in names:
            taken.update((name, plain_name(name)))
    return {
        "package": package,
        "packages": [{"name": name, "size": int(packages[name].get("SIZE", ["0"])[0])}
                     for name in names if name in packages],
        "running": running(files),
        "leftovers": leftovers(own, vendors, taken),
    }


def uninstall(package, chosen):
    agreed = plan(package)
    if "error" in agreed:
        return {"result": "failed", "message": agreed.get("by", agreed["error"])}
    if agreed["running"]:
        return {"result": "running", "by": ", ".join(agreed["running"])}
    # Only what the plan found itself, whatever was asked for.
    known = {entry["path"] for entry in agreed["leftovers"]}
    result = as_root(["/usr/bin/pacman", "-Rns", "--noconfirm", "--", package])
    if result["result"] != "ok":
        return result
    kept = []
    for path in chosen:
        if path in known and run(["gio", "trash", "--", path]).returncode != 0:
            kept.append(path)
    return {"result": "ok", "trashed": len(known & set(chosen)) - len(kept), "kept": kept}


# -----------------------------------------------------------------------------

def main(arguments):
    command, rest = (arguments[0], arguments[1:]) if arguments else ("", [])
    if command == "files":
        say({"files": [describe(path) for path in rest]})
    elif command == "cleanup":
        cleanup()
    elif command == "clean" and len(rest) == 1:
        say(clean(rest[0]))
    elif command == "programs":
        say({"programs": programs()})
    elif command == "plan" and len(rest) == 1:
        say(plan(rest[0]))
    elif command == "uninstall" and rest:
        say(uninstall(rest[0], rest[1:]))
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except BrokenPipeError:
        os._exit(0)
