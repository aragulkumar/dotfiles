#!/usr/bin/env python3
"""Shared rendering + telemetry helpers for the HyprDash startup dashboard."""

from __future__ import annotations

import glob
import os
import re
import subprocess
import sys
import time
import collections

# ---------------------------------------------------------------------------
# ANSI / palette
# ---------------------------------------------------------------------------

ESC = "\x1b["
RESET = ESC + "0m"
BOLD = ESC + "1m"
DIM = ESC + "2m"

FG = lambda rgb: f"{ESC}38;2;{rgb[0]};{rgb[1]};{rgb[2]}m"

# Core palette: dark JARVIS / cyberpunk.
WHITE      = (215, 255, 242)
TEXT       = (150, 235, 210)
MUTED      = (76, 128, 116)
FAINT      = (34, 60, 56)
GREEN      = (57, 255, 136)
GREEN_DIM  = (22, 118, 70)
CYAN       = (48, 226, 255)
CYAN_DIM   = (22, 98, 118)
BLUE       = (82, 170, 255)
BLUE_DIM   = (32, 74, 122)
AMBER      = (255, 196, 86)
RED        = (255, 92, 92)
PINK       = (255, 110, 180)

SPARK = "▁▂▃▄▅▆▇█"

# 3x5 block glyphs for the large readouts.
DIGITS = {
    "0": ["███", "█ █", "█ █", "█ █", "███"],
    "1": [" █ ", "██ ", " █ ", " █ ", "███"],
    "2": ["███", "  █", "███", "█  ", "███"],
    "3": ["███", "  █", "███", "  █", "███"],
    "4": ["█ █", "█ █", "███", "  █", "  █"],
    "5": ["███", "█  ", "███", "  █", "███"],
    "6": ["███", "█  ", "███", "█ █", "███"],
    "7": ["███", "  █", "  █", "  █", "  █"],
    "8": ["███", "█ █", "███", "█ █", "███"],
    "9": ["███", "█ █", "███", "  █", "███"],
    "%": ["█ █", "  █", " █ ", "█  ", "█ █"],
    ".": ["   ", "   ", "   ", "   ", " █ "],
    " ": ["   ", "   ", "   ", "   ", "   "],
}


def term_size() -> tuple[int, int]:
    try:
        s = os.get_terminal_size(sys.stdout.fileno())
        return max(1, s.columns), max(1, s.lines)
    except OSError:
        return 100, 40


def blend(a, b, t: float):
    t = max(0.0, min(1.0, t))
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def load_color(pct: float):
    if pct >= 85:
        return RED
    if pct >= 65:
        return AMBER
    if pct >= 40:
        return CYAN
    return GREEN


def temp_color(t: float, warn: float = 65.0, crit: float = 82.0):
    if t >= crit:
        return RED
    if t >= warn:
        return AMBER
    return GREEN


def mem_color(pct: float):
    if pct >= 90:
        return RED
    if pct >= 70:
        return AMBER
    return CYAN


def util_color(pct: float):
    # Cyan -> blue for normal loads, amber/red only near saturation.
    if pct >= 95:
        return RED
    if pct >= 85:
        return AMBER
    return blend(BLUE, CYAN, min(1.0, pct / 85.0))


def pulse(period: float = 1.2):
    return 0.5 + 0.5 * (1.0 + __import__("math").sin(time.monotonic() * 2 * 3.14159 / period)) / 2.0


# ---------------------------------------------------------------------------
# Canvas
# ---------------------------------------------------------------------------

class Canvas:
    def __init__(self):
        self.cols = 0
        self.rows = 0
        self.grid = []
        self.resize()

    def resize(self):
        cols, rows = term_size()
        self.cols, self.rows = cols, rows
        self.grid = [[(" ", None, False, False) for _ in range(cols)] for _ in range(rows)]

    def clear(self):
        for row in self.grid:
            for i in range(len(row)):
                row[i] = (" ", None, False, False)

    def enter(self):
        if os.environ.get("HYPRDASH_PLAIN"):
            return
        sys.stdout.write(ESC + "?1049h" + ESC + "?25l" + ESC + "2J" + ESC + "H")
        sys.stdout.flush()

    def leave(self):
        if os.environ.get("HYPRDASH_PLAIN"):
            return
        sys.stdout.write(RESET + ESC + "?25h" + ESC + "?1049l")
        sys.stdout.flush()

    def put(self, x: int, y: int, ch: str, color=None, bold: bool = False, dim: bool = False):
        if 0 <= x < self.cols and 0 <= y < self.rows:
            self.grid[y][x] = (ch, color, bold, dim)

    def text(self, x: int, y: int, s: str, color=None, bold: bool = False, dim: bool = False):
        for i, ch in enumerate(s):
            self.put(x + i, y, ch, color, bold, dim)

    def rtext(self, x_right: int, y: int, s: str, color=None, bold: bool = False, dim: bool = False):
        self.text(x_right - len(s) + 1, y, s, color, bold, dim)

    def hline(self, x: int, y: int, w: int, ch: str, color=None, dim: bool = False):
        for i in range(max(0, w)):
            self.put(x + i, y, ch, color, dim=dim)

    def vline(self, x: int, y: int, h: int, ch: str, color=None, dim: bool = False):
        for i in range(max(0, h)):
            self.put(x, y + i, ch, color, dim=dim)

    def bar(self, x: int, y: int, w: int, frac: float, color, empty_color=MUTED,
            fill: str = "█", empty: str = "░"):
        if w <= 0:
            return
        frac = max(0.0, min(1.0, frac))
        filled = int(round(frac * w))
        for i in range(w):
            if i < filled:
                self.put(x + i, y, fill, color)
            else:
                self.put(x + i, y, empty, empty_color, dim=True)

    def sparkline(self, x: int, y: int, w: int, values, color_fn=None, minv: float = 0.0,
                  maxv: float = 100.0):
        if w <= 0:
            return
        vals = list(values)[-w:]
        start = x + (w - len(vals))
        for i, v in enumerate(vals):
            if maxv <= minv:
                idx = 0
            else:
                idx = int(max(0.0, min(1.0, (v - minv) / (maxv - minv))) * (len(SPARK) - 1))
            col = color_fn(v) if color_fn else CYAN
            self.put(start + i, y, SPARK[idx], col)

    def vchart(self, x: int, y: int, w: int, h: int, values, color_fn=None,
               minv: float = 0.0, maxv: float = 100.0):
        """Vertical bar chart using full + partial block glyphs."""
        if w <= 0 or h <= 0:
            return
        vals = list(values)[-w:]
        start = x + (w - len(vals))
        span = maxv - minv
        for i, v in enumerate(vals):
            frac = 0.0 if span <= 0 else (v - minv) / span
            frac = max(0.0, min(1.0, frac))
            cells = frac * h
            full = int(cells)
            part = cells - full
            col = color_fn(v) if color_fn else CYAN
            colx = start + i
            for rb in range(h):
                row = y + h - 1 - rb
                if rb < full:
                    self.put(colx, row, "█", col)
                elif rb == full and part > 0.01:
                    idx = max(0, min(len(SPARK) - 1, int(part * len(SPARK)) - 1))
                    self.put(colx, row, SPARK[idx], col)

    def big_text(self, x: int, y: int, s: str, color, bold: bool = True) -> int:
        for i, ch in enumerate(s):
            glyph = DIGITS.get(ch)
            if not glyph:
                continue
            gx = x + i * 4
            for ry, row in enumerate(glyph):
                for rx, val in enumerate(row):
                    if val != " ":
                        self.put(gx + rx, y + ry, "█", color, bold=bold)
        return big_text_width(s)

    def render(self):
        if os.environ.get("HYPRDASH_PLAIN"):
            sys.stdout.write("\n".join("".join(cell[0] for cell in row) for row in self.grid) + "\n")
            sys.stdout.flush()
            return
        out = [ESC + "?25l"]
        for y, row in enumerate(self.grid):
            out.append(f"{ESC}{y + 1};1H")
            last_color = object()
            last_style = object()
            for ch, color, bold, dim in row:
                style = (1 if bold else 0) | (2 if dim else 0)
                if color != last_color or style != last_style:
                    out.append(RESET)
                    if color is not None:
                        out.append(FG(color))
                    if bold:
                        out.append(BOLD)
                    if dim:
                        out.append(DIM)
                    last_color = color
                    last_style = style
                out.append(ch)
            out.append(ESC + "K")
        out.append(RESET)
        sys.stdout.write("".join(out))
        sys.stdout.flush()


def big_text_width(s: str) -> int:
    return max(0, len(s) * 4 - 1)


def section(c: Canvas, y: int, label: str = "", color=CYAN_DIM):
    if y >= c.rows:
        return
    c.hline(0, y, c.cols, "─", color, dim=True)
    if label:
        c.text(2, y, f" {label} ", color=color, bold=True)


# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------

def read_file(path: str, default=None):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            return fh.read().strip()
    except OSError:
        return default


def read_int(path: str, default: int = 0) -> int:
    val = read_file(path)
    try:
        return int(str(val).strip())
    except (TypeError, ValueError):
        return default


def num(value, default: float = 0.0) -> float:
    if value is None:
        return default
    s = str(value).replace("[N/A]", "").replace("N/A", "").strip()
    try:
        return float(s)
    except ValueError:
        return default


def fmt_bytes(b: float) -> str:
    if b >= 1024 ** 3:
        return f"{b / 1024 ** 3:.2f} GiB"
    if b >= 1024 ** 2:
        return f"{b / 1024 ** 2:.0f} MiB"
    return f"{b / 1024:.0f} KiB"


def fmt_uptime(seconds: float) -> str:
    s = int(seconds)
    d, s = divmod(s, 86400)
    h, s = divmod(s, 3600)
    m, s = divmod(s, 60)
    if d:
        return f"{d}d {h:02d}h {m:02d}m"
    if h:
        return f"{h}h {m:02d}m"
    return f"{m}m {s:02d}s"


# ---------------------------------------------------------------------------
# CPU telemetry
# ---------------------------------------------------------------------------

def cpu_times() -> dict[int, tuple[int, ...]]:
    out: dict[int, tuple[int, ...]] = {}
    try:
        with open("/proc/stat", "r", encoding="ascii", errors="replace") as fh:
            for line in fh:
                if not line.startswith("cpu"):
                    continue
                parts = line.split()
                key = parts[0]
                if key == "cpu":
                    idx = 0
                else:
                    try:
                        # +1 keeps the aggregate "cpu" line at key 0 and maps
                        # cpu0..cpuN to keys 1..N+1.
                        idx = int(key[3:]) + 1
                    except ValueError:
                        continue
                vals = []
                for x in parts[1:9]:
                    try:
                        vals.append(int(x))
                    except ValueError:
                        vals.append(0)
                while len(vals) < 8:
                    vals.append(0)
                out[idx] = tuple(vals)
    except OSError:
        pass
    return out


def cpu_percent(prev: dict[int, tuple[int, ...]], cur: dict[int, tuple[int, ...]]) -> dict[int, float]:
    result: dict[int, float] = {}
    for key, vals in cur.items():
        old = prev.get(key)
        if old is None:
            continue
        deltas = [max(0, a - b) for a, b in zip(vals, old)]
        total = sum(deltas)
        idle = deltas[3] + deltas[4]
        result[key] = 0.0 if total <= 0 else max(0.0, min(100.0, 100.0 * (total - idle) / total))
    return result


def cpu_model() -> str:
    try:
        with open("/proc/cpuinfo", "r", encoding="utf-8", errors="replace") as fh:
            for line in fh:
                if line.startswith("model name"):
                    return line.split(":", 1)[1].strip()
    except OSError:
        pass
    return "Unknown CPU"


def cpu_badge(model: str) -> str:
    match = re.search(r"\b(i[3579]-\d{3,5}[A-Z]*)\b", model)
    if match:
        return "INTEL " + match.group(1).upper()
    clean = model.replace("(R)", "").replace("(TM)", "")
    clean = re.sub(r"\bCPU\b|@.*|\bw/.*|\bwith Radeon.*|^\d+th Gen ", "", clean)
    return re.sub(r"\s+", " ", clean).strip()


def cpu_topology() -> tuple[int, int]:
    cores = set()
    threads = 0
    for d in glob.glob("/sys/devices/system/cpu/cpu[0-9]*/topology"):
        pkg = read_int(d + "/physical_package_id", 0)
        cid = read_int(d + "/core_id", 0)
        cores.add((pkg, cid))
        threads += 1
    fallback = os.cpu_count() or 1
    return (len(cores) or fallback, threads or fallback)


def _cpu_temp_dir():
    # coretemp = Intel, k10temp / zenpower = AMD.
    for h in glob.glob("/sys/class/hwmon/hwmon*"):
        if read_file(h + "/name") in ("coretemp", "k10temp", "zenpower"):
            return h
    return None


def cpu_temps() -> dict:
    result = {"package": None, "max": 0.0, "cores": {}}
    base = _cpu_temp_dir()
    if not base:
        return result
    for path in glob.glob(base + "/temp*_input"):
        label = read_file(path.replace("_input", "_label"), "") or ""
        try:
            with open(path, "r", encoding="ascii") as fh:
                value = int(fh.read().strip()) / 1000.0
        except (OSError, ValueError):
            continue
        if label.startswith(("Package", "Tctl", "Tdie")):
            result["package"] = value
        elif label.startswith(("Core", "Tccd")):
            result["cores"][label] = value
    if result["cores"]:
        result["max"] = max(result["cores"].values())
    elif result["package"] is not None:
        result["max"] = result["package"]
    return result


def cpu_freqs() -> dict:
    freqs = []
    for path in glob.glob("/sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq"):
        val = read_int(path, 0)
        if val > 0:
            freqs.append(val / 1000.0)
    cap = read_int("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq", 0) / 1000.0
    return {
        "list": freqs,
        "avg": (sum(freqs) / len(freqs)) if freqs else 0.0,
        "max": max(freqs) if freqs else 0.0,
        "cap": cap,
    }


def cpu_governor() -> str:
    return read_file("/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor", "—")


def mem_info() -> dict:
    raw = {}
    try:
        with open("/proc/meminfo", "r", encoding="ascii") as fh:
            for line in fh:
                parts = line.split()
                if len(parts) >= 2:
                    raw[parts[0].rstrip(":")] = int(parts[1])
    except OSError:
        pass
    total = raw.get("MemTotal", 0) * 1024
    avail = raw.get("MemAvailable", raw.get("MemFree", 0)) * 1024
    swap_total = raw.get("SwapTotal", 0) * 1024
    swap_free = raw.get("SwapFree", 0) * 1024
    return {
        "total": total,
        "used": max(0, total - avail),
        "avail": avail,
        "swap_total": swap_total,
        "swap_used": max(0, swap_total - swap_free),
    }


def battery_info():
    for base in sorted(glob.glob("/sys/class/power_supply/BAT*")):
        cap = read_int(base + "/capacity", -1)
        if cap < 0:
            continue
        power = read_int(base + "/power_now", 0)
        if power == 0:
            current = read_int(base + "/current_now", 0)
            voltage = read_int(base + "/voltage_now", 0)
            power = abs(current * voltage) // 1_000_000 if current and voltage else 0
        return {
            "capacity": cap,
            "status": read_file(base + "/status", "Unknown") or "Unknown",
            "power_w": power / 1e6,
        }
    return None


def fan_info() -> dict:
    for h in glob.glob("/sys/class/hwmon/hwmon*"):
        if read_file(h + "/name") not in ("asus", "asus_custom_fan_curve"):
            continue
        fans = {}
        for path in glob.glob(h + "/fan*_input"):
            label = read_file(path.replace("_input", "_label"), "") or os.path.basename(path)
            val = read_int(path, 0)
            if val > 0:
                fans[label] = val
        if fans:
            return fans
    return {}


def uptime_seconds() -> float:
    raw = read_file("/proc/uptime", "0")
    try:
        return float(str(raw).split()[0])
    except (ValueError, IndexError):
        return 0.0


def kernel_release() -> str:
    return read_file("/proc/sys/kernel/osrelease", "—") or "—"


# ---------------------------------------------------------------------------
# Power meter
# ---------------------------------------------------------------------------

class RateMeter:
    """Converts a monotonic energy counter into watts."""

    def __init__(self, wrap: int = 0):
        self.wrap = wrap
        self.prev = None
        self.last_t = None
        self.value = None

    def update(self, value: int):
        now = time.monotonic()
        if self.prev is None:
            self.prev = value
            self.last_t = now
            return None
        dt = now - self.last_t
        if dt <= 0:
            return self.value
        delta = value - self.prev
        if delta < 0 and self.wrap:
            delta += self.wrap
        self.prev = value
        self.last_t = now
        self.value = max(0.0, delta / dt / 1e6)
        return self.value


def cpu_power_state() -> dict:
    base = "/sys/class/powercap/intel-rapl:0"
    if not os.path.exists(base + "/energy_uj"):
        return {"path": None, "wrap": 0}
    return {"path": base + "/energy_uj", "wrap": read_int(base + "/max_energy_range_uj", 0)}


# ---------------------------------------------------------------------------
# NVIDIA telemetry
# ---------------------------------------------------------------------------

NVIDIA_FIELDS = [
    "name",
    "driver_version",
    "temperature.gpu",
    "utilization.gpu",
    "utilization.memory",
    "memory.used",
    "memory.total",
    "power.draw",
    "enforced.power.limit",
    "power.max_limit",
    "clocks.sm",
    "clocks.mem",
    "pstate",
    "pcie.link.gen.current",
    "pcie.link.width.current",
    "fan.speed",
]


def nvidia_info():
    query = ",".join(NVIDIA_FIELDS)
    try:
        proc = subprocess.run(
            ["nvidia-smi", f"--query-gpu={query}", "--format=csv,noheader,nounits"],
            capture_output=True, text=True, timeout=2,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    if proc.returncode != 0:
        return None
    line = proc.stdout.strip().splitlines()
    if not line:
        return None
    values = [v.strip() for v in line[0].split(",")]
    if len(values) < len(NVIDIA_FIELDS):
        return None
    raw = dict(zip(NVIDIA_FIELDS, values))
    limit = num(raw.get("enforced.power.limit"), 0.0)
    if limit <= 0:
        limit = num(raw.get("power.max_limit"), 0.0)
    return {
        "name": raw.get("name", "NVIDIA GPU"),
        "driver": raw.get("driver_version", "—"),
        "temp": num(raw.get("temperature.gpu"), 0.0),
        "util": num(raw.get("utilization.gpu"), 0.0),
        "mem_util": num(raw.get("utilization.memory"), 0.0),
        "vram_used": num(raw.get("memory.used"), 0.0),
        "vram_total": num(raw.get("memory.total"), 0.0),
        "power": num(raw.get("power.draw"), 0.0),
        "power_limit": limit,
        "sm_clock": num(raw.get("clocks.sm"), 0.0),
        "mem_clock": num(raw.get("clocks.mem"), 0.0),
        "pstate": raw.get("pstate", "—"),
        "pcie_gen": raw.get("pcie.link.gen.current", "—"),
        "pcie_width": raw.get("pcie.link.width.current", "—"),
        "fan": raw.get("fan.speed", "[N/A]"),
    }


# ---------------------------------------------------------------------------
# Intel iGPU telemetry
# ---------------------------------------------------------------------------

_INTEL_NAME = None


def _intel_card():
    for card in glob.glob("/sys/class/drm/card[0-9]*"):
        if not re.fullmatch(r"card\d+", os.path.basename(card)):
            continue
        vendor = read_file(card + "/device/vendor", "")
        if str(vendor).lower() == "0x8086":
            return card
    return None


def _pci_name(card: str) -> str:
    bdf = ""
    uevent = read_file(card + "/device/uevent", "") or ""
    for line in uevent.splitlines():
        if line.startswith("PCI_SLOT_NAME="):
            bdf = line.split("=", 1)[1]
            break
    if bdf.startswith("0000:"):
        bdf = bdf[5:]
    if bdf:
        try:
            out = subprocess.check_output(["lspci", "-mm", "-s", bdf], text=True, timeout=1)
            quoted = re.findall(r'"([^"]*)"', out)
            if len(quoted) >= 3:
                return quoted[2]
        except (OSError, subprocess.SubprocessError):
            pass
    return "Intel Integrated Graphics"


def intel_igpu_info():
    global _INTEL_NAME
    card = _intel_card()
    if not card:
        return None
    base = os.path.join(card, "device", "drm", os.path.basename(card), "gt", "gt0")
    if not os.path.isdir(base):
        return None
    if _INTEL_NAME is None:
        _INTEL_NAME = _pci_name(card)
    driver = ""
    try:
        driver = os.path.basename(os.readlink(card + "/device/driver"))
    except OSError:
        pass
    return {
        "name": _INTEL_NAME,
        "driver": driver or "i915",
        "cur": read_int(base + "/rps_cur_freq_mhz", 0),
        "act": read_int(base + "/rps_act_freq_mhz", 0),
        "max": read_int(base + "/rps_max_freq_mhz", 0),
        "rp0": read_int(base + "/rps_RP0_freq_mhz", 0),
        "min": read_int(base + "/rps_min_freq_mhz", 0),
    }
