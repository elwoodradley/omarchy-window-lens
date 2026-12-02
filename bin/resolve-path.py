#!/usr/bin/env python3
"""Best-effort lookup of the file a window is showing.

Usage: resolve-path.py <pid>   (stdin: one JSON line {"title", "class"})

The title and class come over stdin, not argv, so they never appear in
/proc/<pid>/cmdline where other local users could read them.

Prints one JSON object: {"path", "source", "cwd"}. Reads only local data:
/proc/<pid>/{fd,cmdline,cwd} and ~/.local/share/recently-used.xbel. Never
runs anything. A window only reports its title, so the path is matched by
file name against what the process has open, was launched with, or recently
used; when nothing matches, path is empty.
"""
import json
import os
import sys
import xml.etree.ElementTree as ET
from urllib.parse import unquote, urlparse

SEPARATORS = (" - ", " — ", " – ", " | ")
SKIP_PREFIXES = ("/proc/", "/sys/", "/dev/", "/usr/", "/etc/", "/var/", "/run/", "/opt/", "/memfd:")
SKIP_PARTS = ("/.cache/", "/.local/share/", "/.config/", "/.mozilla/", "/.var/", "/node_modules/", "/.git/")
SKIP_EXT = (".so", ".db", ".sqlite", ".lock", ".log", ".ttf", ".otf", ".cache", ".mo", ".xbel")
MAX_FDS = 4096
MAX_XBEL = 8 * 1024 * 1024


def out(path="", source="", cwd=""):
    print(json.dumps({"path": path, "source": source, "cwd": cwd}))
    sys.exit(0)


def title_names(title):
    t = title.strip()
    best, sep_len = -1, 0
    for sep in SEPARATORS:
        i = t.rfind(sep)
        if i > best:
            best, sep_len = i, len(sep)
    if best > 0:
        tail = t[best + sep_len:].strip()
        if tail and len(tail) <= 40:
            t = t[:best].strip()
    t = t.lstrip("*• ").rstrip("*").strip()
    # Some apps show a path or ~/path in the title.
    t = os.path.basename(t.rstrip("/")) if "/" in t else t
    if not t:
        return set()
    names = {t.lower()}
    stem, ext = os.path.splitext(t)
    if ext and stem:
        names.add(stem.lower())
    return names


def matches(path, names):
    base = os.path.basename(path).lower()
    stem = os.path.splitext(base)[0]
    return base in names or stem in names


def interesting(path):
    if not path.startswith("/") or path.startswith(SKIP_PREFIXES):
        return False
    if any(p in path for p in SKIP_PARTS) or path.lower().endswith(SKIP_EXT):
        return False
    return os.path.isfile(path)


def from_fds(pid, names):
    fd_dir = f"/proc/{pid}/fd"
    try:
        entries = os.listdir(fd_dir)[:MAX_FDS]
    except OSError:
        return ""
    for fd in entries:
        try:
            target = os.readlink(os.path.join(fd_dir, fd))
        except OSError:
            continue
        if interesting(target) and matches(target, names):
            return target
    return ""


def from_cmdline(pid, names, cwd):
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            args = f.read(65536).split(b"\0")[1:]
    except OSError:
        return ""
    for raw in args:
        arg = raw.decode("utf-8", "replace")
        if not arg or arg.startswith("-"):
            continue
        if arg.startswith("file://"):
            arg = unquote(urlparse(arg).path)
        path = os.path.normpath(os.path.join(cwd, arg)) if cwd and not arg.startswith("/") else arg
        if interesting(path) and matches(path, names):
            return path
    return ""


def app_matches(name, app_class):
    a, c = name.lower(), app_class.lower()
    if not a or not c:
        return False
    return a == c or a in c or c in a or a == c.rsplit(".", 1)[-1]


def from_recent(names, app_class):
    xbel = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "recently-used.xbel")
    try:
        if os.path.getsize(xbel) > MAX_XBEL:
            return ""
        root = ET.parse(xbel).getroot()
    except (OSError, ET.ParseError):
        return ""
    best, best_stamp = "", ""
    for bm in root.iter("bookmark"):
        href = bm.get("href", "")
        if not href.startswith("file://"):
            continue
        path = unquote(urlparse(href).path)
        if not matches(path, names):
            continue
        stamp = ""
        app_ok = False
        for app in bm.iter("{http://www.freedesktop.org/standards/desktop-bookmarks}application"):
            if app_matches(app.get("name", ""), app_class) or app_matches(app.get("exec", "").strip("'\" ").split(" ")[0], app_class):
                app_ok = True
                stamp = max(stamp, app.get("modified", ""))
        if app_ok and stamp >= best_stamp and os.path.isfile(path):
            best, best_stamp = path, stamp
    return best


def read_request():
    try:
        line = sys.stdin.readline(16384)
        o = json.loads(line) if line.strip() else {}
    except (OSError, ValueError):
        return "", ""
    if not isinstance(o, dict):
        return "", ""
    title, app_class = o.get("title", ""), o.get("class", "")
    title = title[:1024] if isinstance(title, str) else ""
    app_class = app_class[:256] if isinstance(app_class, str) else ""
    return title, app_class


def main():
    if len(sys.argv) != 2:
        out()
    pid_s = sys.argv[1]
    title, app_class = read_request()
    if not pid_s.isdigit() or not (1 < int(pid_s) < 4194304):
        out()
    pid = int(pid_s)
    try:
        cwd = os.readlink(f"/proc/{pid}/cwd")
    except OSError:
        cwd = ""
    names = title_names(title)
    if not names:
        out(cwd=cwd)
    path = from_fds(pid, names)
    if path:
        out(path, "open-file", cwd)
    path = from_cmdline(pid, names, cwd)
    if path:
        out(path, "command-line", cwd)
    path = from_recent(names, app_class)
    if path:
        out(path, "recent-files", cwd)
    out(cwd=cwd)


if __name__ == "__main__":
    main()
