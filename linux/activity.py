"""Desktop signals. No subprocess receives user input or keystrokes."""
import ctypes as c
import json
import os
import re
import stat
import subprocess
import time
from datetime import datetime, timedelta
from pathlib import Path


class Keyboard:
    """Listen only for the occurrence of XI_RawKeyPress, never decode its payload."""
    class Mask(c.Structure):
        _fields_ = [('device', c.c_int), ('length', c.c_int), ('bits', c.POINTER(c.c_ubyte))]

    def __init__(self):
        self.x = x = c.CDLL("libX11.so.6")
        xi = c.CDLL("libXi.so.6")
        ptr, integer = c.c_void_p, c.c_int
        x.XOpenDisplay.argtypes = [c.c_char_p]
        x.XOpenDisplay.restype = ptr
        x.XDefaultRootWindow.argtypes = [ptr]
        x.XDefaultRootWindow.restype = c.c_ulong
        x.XCloseDisplay.argtypes = x.XPending.argtypes = x.XFlush.argtypes = [ptr]
        x.XNextEvent.argtypes = [ptr, ptr]
        x.XQueryExtension.argtypes = [ptr, c.c_char_p] + [c.POINTER(integer)] * 3
        xi.XIQueryVersion.argtypes = [ptr, c.POINTER(integer), c.POINTER(integer)]
        xi.XISelectEvents.argtypes = [ptr, c.c_ulong, c.POINTER(self.Mask), integer]
        self.display = d = x.XOpenDisplay(None)
        if not d:
            raise OSError("X11 недоступен")
        major, minor = integer(2), integer(0)
        self.opcode = integer()
        if (not x.XQueryExtension(d, b"XInputExtension", c.byref(self.opcode),
                                  c.byref(integer()), c.byref(integer()))
                or xi.XIQueryVersion(d, c.byref(major), c.byref(minor)) != 0):
            self.close()
            raise OSError("XInput 2 недоступен")
        bits = (c.c_ubyte * 2)(0, 1 << (13 - 8))
        mask = self.Mask(1, len(bits), bits)
        if xi.XISelectEvents(d, x.XDefaultRootWindow(d), c.byref(mask), 1):
            self.close()
            raise OSError("Не удалось включить реакцию на печать")
        x.XFlush(d)

    class Header(c.Structure):
        _fields_ = [("kind", c.c_int), ("serial", c.c_ulong), ("sent", c.c_int),
                    ("display", c.c_void_p), ("extension", c.c_int), ("event", c.c_int)]

    def poll(self):
        buffer = (c.c_long * 24)()
        header = self.Header.from_buffer(buffer)
        n = 0
        for _ in range(min(512, self.x.XPending(self.display))):
            self.x.XNextEvent(self.display, buffer)
            if header.kind == 35 and header.extension == self.opcode.value and header.event == 13:
                n += 1
        return n

    def close(self):
        if self.display:
            self.x.XCloseDisplay(self.display)
            self.display = None


BUILD = re.compile(r"(?:^|[\s;/&])(?:swiftc|make|build\.sh|swift build|cargo build|go build|npm run build|cmake --build)(?:\s|$)")


def signal(line):
    if b'"event_msg"' not in line[:180] or len(line) > 2_000_000:
        return None
    try:
        msg = json.loads(line)["payload"]
        kind = msg["type"]
        if kind == "item_completed":
            item = msg["item"]
            if item["type"] == "CommandExecution" and item.get("exit_code"):
                cmd = item.get("command", "")
                if BUILD.search(" ".join(cmd) if isinstance(cmd, list) else cmd):
                    return "failed"
        return {"task_started": "start", "task_complete": "done",
                "turn_aborted": "stop", "task_aborted": "stop"}.get(kind)
    except (ValueError, KeyError, TypeError, RecursionError):
        return None


class Codex:
    def __init__(self, base=None):
        self.base = base or Path(os.environ.get("CODEX_HOME", Path.home()/".codex"))/"sessions"
        self.positions = {}
        self.active = {}
        self.poll(initial=True)

    def poll(self, initial=False):
        now = datetime.now()
        changes = []
        for delta in (-1, 0, 1):
            folder = self.base/(now + timedelta(days=delta)).strftime("%Y/%m/%d")
            for path in folder.glob("*.jsonl"):
                try:
                    meta = path.lstat()
                    if not stat.S_ISREG(meta.st_mode):
                        continue
                    size = meta.st_size
                    offset = self.positions.get(path, 0)
                    if initial or offset >= size or time.time()-meta.st_mtime > 120:
                        self.positions[path] = size
                        continue
                    with path.open("rb") as f:
                        f.seek(max(offset, size-4_000_000))
                        for line in f:
                            if not line.endswith(b"\n"):
                                break
                            self.positions[path] = f.tell()
                            event = signal(line)
                            if event == "start":
                                self.active[path] = time.monotonic()
                            elif event in ("stop", "done"):
                                self.active.pop(path, None)
                            if event:
                                changes.append(event)
                except OSError:
                    continue
        self.active = {p: t for p, t in self.active.items() if time.monotonic()-t < 3600}
        return changes


class Sensors:
    def __init__(self):
        self.cpu = None
        self.previous = {}

    def poll(self):
        states = {}
        try:
            values = list(map(int, Path("/proc/stat").read_text().splitlines()[0].split()[1:9]))
            total, idle = sum(values), sum(values[3:5])
            if self.cpu:
                states["heat"] = (idle-self.cpu[1])*5 < total-self.cpu[0]
            self.cpu = total, idle
        except (OSError, ValueError):
            pass
        try:
            states["cable"] = not any(p.name != "lo" and (p/"operstate").read_text().strip() == "up"
                                      for p in Path("/sys/class/net").iterdir())
        except OSError:
            pass
        try:
            for bat in Path("/sys/class/power_supply").glob("*"):
                if (bat/"type").read_text().strip() == "Battery" and (bat/"capacity").exists():
                    status = (bat/"status").read_text().strip()
                    states["plug"] = status in ("Full", "Charging", "Not charging")
                    states["low"] = status == "Discharging" and int((bat/"capacity").read_text()) <= 20
                    break
        except (OSError, ValueError):
            pass
        try:
            states["dance"] = any("RUNNING" in p.read_text() for p in Path("/proc/asound").glob("card*/pcm*p/sub*/status"))
        except OSError:
            pass
        result = next((name for name, value in states.items()
                       if value and not self.previous.get(name, name in ("plug", "cable"))), None)
        self.previous.update(states)
        return result


def active_window():
    """Only X11 geometry. Do not query titles or take screenshots."""
    def run(*cmd):
        return subprocess.check_output(cmd, timeout=0.4, stderr=subprocess.DEVNULL,
                                       env={**os.environ, "LC_ALL": "C"}).decode("utf-8", "replace")
    try:
        wid = re.search(r"0x[0-9a-fA-F]+", run("xprop", "-root", "_NET_ACTIVE_WINDOW"))
        if not wid or wid[0] == "0x0":
            return None
        info = run("xwininfo", "-id", wid[0], "-stats")
        geometry = [int(re.search(key+r":\s*(-?\d+)", info)[1])
                    for key in ("Absolute upper-left X", "Absolute upper-left Y", "Width")]
        return wid[0], *geometry
    except (OSError, subprocess.SubprocessError, TypeError, ValueError):
        return None
