#!/usr/bin/env python3
"""PROCESSOR panel - live CPU telemetry for the HyprDash dashboard."""

from __future__ import annotations

import collections
import os
import signal
import sys
import time
import traceback

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from hyprdash_common import *  # noqa: F401,F403


class CpuState:
    def __init__(self):
        self.prev = cpu_times()
        self.per_core: dict[int, float] = {}
        self.load = 0.0
        self.history = collections.deque(maxlen=260)

        self.temps = cpu_temps()
        self.freq = cpu_freqs()
        self.mem = mem_info()
        self.battery = battery_info()
        self.fans = fan_info()

        self.model = cpu_model()
        self.badge = cpu_badge(self.model)
        self.cores, self.threads = cpu_topology()
        self.governor = cpu_governor()
        self.kernel = kernel_release()
        self.uptime = uptime_seconds()

    def update(self):
        cur = cpu_times()
        pct = cpu_percent(self.prev, cur)
        self.prev = cur
        if 0 in pct:
            self.load = pct[0]
            self.history.append(self.load)
        self.per_core = {k: v for k, v in pct.items() if k > 0}

        self.temps = cpu_temps()
        self.freq = cpu_freqs()
        self.mem = mem_info()
        self.battery = battery_info()
        self.fans = fan_info()
        self.uptime = uptime_seconds()


def _fan_pair(fans: dict) -> str:
    vals = [v for v in fans.values() if v > 0]
    if len(vals) >= 2:
        return f"{vals[0]} / {vals[1]}"
    if vals:
        return str(vals[0])
    return "—"


def _battery_text(b) -> str:
    if not b:
        return "—"
    status = b["status"].upper()
    short = {"DISCHARGING": "DIS", "CHARGING": "CHG", "FULL": "FULL", "NOT CHARGING": "IDLE"}.get(status, status[:4])
    extra = f" · {b['power_w']:.1f}W" if b["power_w"] > 0 else ""
    return f"{b['capacity']}% {short}{extra}"


def draw(c: Canvas, st: CpuState):
    c.clear()
    W, H = c.cols, c.rows
    if W < 24 or H < 6:
        return

    # ---- header ---------------------------------------------------------
    live = GREEN if pulse() > 0.5 else GREEN_DIM
    c.text(0, 0, "▌", GREEN, bold=True)
    c.text(2, 0, "PROCESSOR", WHITE, bold=True)
    c.text(12, 0, f"· {st.badge}", CYAN)
    right = f"{st.cores}C / {st.threads}T"
    c.rtext(W - 1, 0, right, MUTED)
    dot_x = W - 3 - len(right)
    if dot_x > 26:
        c.text(dot_x, 0, "●", live)
    c.hline(0, 1, W, "━", CYAN_DIM, dim=True)

    # ---- big load + telemetry ------------------------------------------
    temp_pkg = st.temps.get("package") or 0.0
    temp_max = st.temps.get("max") or 0.0
    big = f"{int(round(st.load))}%"
    color = load_color(st.load)
    bigw = c.big_text(0, 3, big, color)

    rx = bigw + 4
    if rx < W - 16:
        col2 = rx + max(26, (W - rx) // 2)
        # Column 1
        c.text(rx, 3, "TEMP", MUTED)
        c.text(rx + 5, 3, f"{temp_pkg:.0f}°C", temp_color(temp_pkg), bold=True)
        c.text(rx + 11, 3, "PKG", MUTED, dim=True)
        c.text(rx, 4, "CORE", MUTED)
        c.text(rx + 5, 4, f"{temp_max:.0f}°C", temp_color(temp_max), bold=True)
        c.text(rx + 11, 4, "MAX", MUTED, dim=True)
        c.text(rx, 5, "CLOCK", MUTED)
        c.text(rx + 6, 5, f"{st.freq['avg'] / 1000:.2f} GHz", CYAN)
        c.text(rx, 6, "BOOST", MUTED)
        c.text(rx + 6, 6, f"{st.freq['cap'] / 1000:.2f} GHz", CYAN_DIM)
        c.text(rx, 7, "MAXCLK", MUTED)
        c.text(rx + 7, 7, f"{st.freq['max'] / 1000:.2f} GHz", CYAN)

        if col2 < W - 10:
            c.text(col2, 3, "GOV", MUTED)
            c.text(col2 + 4, 3, st.governor, CYAN_DIM)
            c.text(col2, 4, "FAN", MUTED)
            c.text(col2 + 4, 4, _fan_pair(st.fans), CYAN_DIM)
            c.text(col2, 5, "BAT", MUTED)
            c.text(col2 + 4, 5, _battery_text(st.battery), GREEN_DIM)
            c.text(col2, 6, "UP", MUTED)
            c.text(col2 + 3, 6, fmt_uptime(st.uptime), CYAN_DIM)
            c.text(col2, 7, "KERNEL", MUTED)
            c.text(col2 + 7, 7, st.kernel, TEXT, dim=True)

    # ---- load gauge -----------------------------------------------------
    if H > 9:
        c.text(0, 8, "LOAD", MUTED)
        c.text(5, 8, f"{st.load:5.1f}%", load_color(st.load), bold=True)
        c.text(13, 8, "· instantaneous", MUTED, dim=True)
        c.bar(0, 9, W, st.load / 100.0, load_color(st.load))

    # ---- load trend -----------------------------------------------------
    if H > 11:
        c.text(0, 10, "TREND", MUTED)
        c.sparkline(7, 10, max(0, W - 8), st.history, color_fn=load_color)

    # ---- per-thread matrix ---------------------------------------------
    y = 12
    if H > y + 2 and st.per_core:
        section(c, y - 1, f"CORE MATRIX · {st.threads} THREADS")
        cores = sorted(st.per_core.items())
        per_row = max(1, min(10, W // 8))
        cellw = max(7, W // per_row)
        for idx, (key, val) in enumerate(cores):
            row = y + idx // per_row
            if row >= H - 3:
                break
            x = (idx % per_row) * cellw
            c.text(x, row, f"{key - 1:02d}", MUTED, dim=True)
            c.bar(x + 3, row, max(2, cellw - 4), val / 100.0, load_color(val))
        y = min(H - 3, y + 2) + 1

    # ---- memory / swap --------------------------------------------------
    if H >= 4 and y < H - 1:
        mem = st.mem
        total = mem["total"] or 1
        mp = 100.0 * mem["used"] / total
        barw = max(10, W - 38)
        c.text(0, y, "MEM", MUTED)
        c.bar(4, y, barw, mp / 100.0, mem_color(mp))
        c.rtext(W - 1, y, f"{fmt_bytes(mem['used'])} / {fmt_bytes(mem['total'])}  {mp:.0f}%",
                mem_color(mp), dim=False)
        y += 1

    if H >= 4 and y < H - 1:
        swap_total = st.mem["swap_total"]
        sp = 0.0 if swap_total <= 0 else 100.0 * st.mem["swap_used"] / swap_total
        barw = max(10, W - 38)
        c.text(0, y, "SWAP", MUTED)
        c.bar(5, y, barw, sp / 100.0, mem_color(sp))
        if swap_total > 0:
            c.rtext(W - 1, y, f"{fmt_bytes(st.mem['swap_used'])} / {fmt_bytes(swap_total)}  {sp:.0f}%",
                    mem_color(sp), dim=True)
        else:
            c.rtext(W - 1, y, "not configured", MUTED, dim=True)
        y += 1

    # ---- footer ---------------------------------------------------------
    if H >= 2:
        footer = f"UP {fmt_uptime(st.uptime)}   ·   KERNEL {st.kernel}   ·   GOV {st.governor}"
        c.text(0, H - 1, footer, MUTED, dim=True)


def main():
    canvas = Canvas()
    state = CpuState()
    running = True
    resized = False

    def stop(_sig, _frame):
        nonlocal running
        running = False

    def winch(_sig, _frame):
        nonlocal resized
        resized = True

    signal.signal(signal.SIGINT, stop)
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGHUP, stop)
    signal.signal(signal.SIGWINCH, winch)

    canvas.enter()
    try:
        while running:
            if resized:
                resized = False
                time.sleep(0.05)
                canvas.resize()
            state.update()
            draw(canvas, state)
            canvas.render()
            deadline = time.monotonic() + 0.5
            while running and time.monotonic() < deadline:
                time.sleep(0.05)
    except Exception:
        canvas.leave()
        traceback.print_exc()
        sys.exit(1)
    finally:
        canvas.leave()


if __name__ == "__main__":
    main()
