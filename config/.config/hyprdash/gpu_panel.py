#!/usr/bin/env python3
"""GPU panel - live NVIDIA + Intel iGPU telemetry."""

from __future__ import annotations

import collections
import os
import signal
import sys
import time
import traceback

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from hyprdash_common import *  # noqa: F401,F403


class GpuState:
    def __init__(self):
        self.info = None
        self.online = False
        self.last_poll = 0.0

        self.model = "No NVIDIA GPU detected"
        self.driver = "—"
        self.util = 0.0
        self.disp_util = 0.0
        self.temp = 0.0
        self.mem_util = 0.0
        self.vram_used = 0.0
        self.vram_total = 0.0
        self.power = 0.0
        self.power_limit = 0.0
        self.sm_clock = 0.0
        self.mem_clock = 0.0
        self.pstate = "—"
        self.pcie_gen = "—"
        self.pcie_width = "—"
        self.fan = "[N/A]"

        self.util_history = collections.deque(maxlen=300)
        self.temp_history = collections.deque(maxlen=300)
        self.igpu = intel_igpu_info()

    def update(self):
        now = time.monotonic()
        if now - self.last_poll >= 0.6:
            self.last_poll = now
            info = nvidia_info()
            if info:
                self.info = info
                self.online = True
                self.model = info["name"]
                self.driver = info["driver"]
                self.util = info["util"]
                self.temp = info["temp"]
                self.mem_util = info["mem_util"]
                self.vram_used = info["vram_used"]
                self.vram_total = info["vram_total"]
                self.power = info["power"]
                self.power_limit = info["power_limit"]
                self.sm_clock = info["sm_clock"]
                self.mem_clock = info["mem_clock"]
                self.pstate = info["pstate"]
                self.pcie_gen = info["pcie_gen"]
                self.pcie_width = info["pcie_width"]
                self.fan = info["fan"]
                self.util_history.append(self.util)
                self.temp_history.append(self.temp)
            else:
                self.online = False

        self.disp_util += (self.util - self.disp_util) * 0.4
        self.igpu = intel_igpu_info()

    @property
    def vram_pct(self) -> float:
        return 0.0 if self.vram_total <= 0 else 100.0 * self.vram_used / self.vram_total

    @property
    def power_pct(self) -> float:
        return 0.0 if self.power_limit <= 0 else 100.0 * self.power / self.power_limit


def metric_card(c: Canvas, x: int, y: int, w: int, h: int, label: str, big: str, unit: str,
                color, frac: float, detail: str, side_label: str, side_value: str,
                accent):
    if w < 12 or y + h > c.rows:
        return
    c.text(x, y, label, MUTED, bold=True)
    rule_w = max(0, w - len(label) - 2)
    if rule_w:
        c.text(x + len(label) + 2, y, "─" * rule_w, accent, dim=True)

    bigw = c.big_text(x, y + 1, big, color)
    unit_w = 0
    if unit:
        c.text(x + bigw + 1, y + 4, unit, color, bold=True)
        unit_w = len(unit) + 2

    sx = x + bigw + unit_w + 3
    if sx < x + w - 5:
        c.text(sx, y + 2, side_label, MUTED, dim=True)
        c.text(sx, y + 4, side_value, TEXT, dim=True)

    if h > 7:
        detail_w = max(0, w - 2)
        c.text(x, y + 6, detail[:detail_w], MUTED, dim=True)
        c.bar(x, y + 7, w, frac, color)


def chart(c: Canvas, x: int, y: int, w: int, h: int, title: str, values,
          color_fn, minv: float, maxv: float, right_text: str):
    if w < 8 or h < 3 or y + h > c.rows:
        return
    c.text(x, y, title, MUTED, bold=True)
    rule_w = max(0, w - len(title) - len(right_text) - 4)
    if rule_w:
        c.text(x + len(title) + 2, y, "─" * rule_w, CYAN_DIM, dim=True)
    c.rtext(x + w - 1, y, right_text, MUTED, dim=True)
    c.vchart(x, y + 1, w, h - 1, values, color_fn=color_fn, minv=minv, maxv=maxv)


def draw(c: Canvas, st: GpuState):
    c.clear()
    W, H = c.cols, c.rows
    if W < 30 or H < 8:
        return

    # ---- header ---------------------------------------------------------
    live = GREEN if pulse() > 0.5 else GREEN_DIM
    if not st.online:
        live = AMBER
    c.text(0, 0, "▌", GREEN, bold=True)
    c.text(2, 0, "GPU", WHITE, bold=True)
    c.text(6, 0, f"· {st.model}", CYAN)
    status = "● LIVE" if st.online else "○ OFFLINE"
    c.rtext(W - 1, 0, status, live, bold=st.online)
    c.hline(0, 1, W, "━", CYAN_DIM, dim=True)

    # ---- status strip ---------------------------------------------------
    strip = (
        f"PSTATE {st.pstate}   ·   PCIe Gen{st.pcie_gen} x{st.pcie_width}   ·   "
        f"DRIVER {st.driver}   ·   FAN {st.fan}"
    )
    c.text(0, 2, strip, MUTED, dim=True)

    # ---- metric cards ---------------------------------------------------
    gap = 3
    cardw = max(20, (W - gap) // 2)
    card_h = 9
    cards_y = 4

    temp_color_v = temp_color(st.temp)
    vram_color = mem_color(st.vram_pct)
    power_color = AMBER if st.power_pct > 80 else GREEN
    uc = util_color(st.disp_util)

    metric_card(
        c, 0, cards_y, cardw, card_h,
        "UTILIZATION", f"{int(round(st.disp_util))}%", "", uc,
        st.disp_util / 100.0,
        f"SM CLOCK {st.sm_clock:.0f} MHz",
        "MEM BUS", f"{st.mem_util:.0f}% utilized",
        CYAN_DIM,
    )
    metric_card(
        c, cardw + gap, cards_y, cardw, card_h,
        "TEMPERATURE", f"{int(round(st.temp))}", "°C", temp_color_v,
        max(0.0, min(1.0, (st.temp - 30.0) / 70.0)),
        f"SENSOR {st.temp:.1f}°C",
        "JUNCTION", f"{st.temp:.1f}°C",
        GREEN_DIM,
    )

    y = cards_y + card_h
    if H >= y + card_h + 2:
        metric_card(
            c, 0, y, cardw, card_h,
            "VRAM", f"{int(round(st.vram_pct))}%", "", vram_color,
            st.vram_pct / 100.0,
            f"{st.vram_used:.0f} MiB / {st.vram_total:.0f} MiB",
            "FRAMEBUFFER", f"{st.vram_used / 1024:.1f} / {st.vram_total / 1024:.1f} GiB",
            BLUE_DIM,
        )
        metric_card(
            c, cardw + gap, y, cardw, card_h,
            "POWER", f"{st.power:.1f}", "W", power_color,
            max(0.0, min(1.0, st.power_pct / 100.0)),
            f"{st.power:.2f} / {st.power_limit:.0f} W",
            "BOARD LIMIT", f"{st.power_pct:.0f}% of envelope",
            CYAN_DIM,
        )
        y += card_h

    # ---- telemetry charts ----------------------------------------------
    y += 1
    if H - y >= 10:
        section(c, y, "TELEMETRY HISTORY")
        y += 1
        ch = min(8, H - y - 7)
        if ch >= 4:
            cw = max(12, (W - gap) // 2)
            chart(c, 0, y, cw, ch, "UTILIZATION", st.util_history, util_color, 0.0, 100.0, "100%")
            temps = list(st.temp_history)
            if temps:
                lo = max(20.0, min(temps) - 5.0)
                hi = max(lo + 10.0, max(temps) + 5.0)
            else:
                lo, hi = 30.0, 100.0
            chart(c, cw + gap, y, max(12, W - cw - gap), ch, "THERMAL",
                  st.temp_history, lambda v: temp_color(v), lo, hi, f"{lo:.0f}-{hi:.0f}°C")
            y += ch

    # ---- Intel iGPU -----------------------------------------------------
    y += 1
    if H - y >= 6:
        section(c, y, "INTEGRATED GPU")
        y += 1
        ig = st.igpu
        if ig:
            maxf = ig["max"] or ig["rp0"] or 1450
            c.text(0, y, f"{ig['driver']} · {ig['name']}", WHITE, bold=True)
            c.text(0, y + 1,
                   f"CUR {ig['cur']:4d} MHz   ·   ACT {ig['act']:4d} MHz   ·   "
                   f"MAX {maxf:4d} MHz   ·   RP0 {ig['rp0']:4d} MHz",
                   CYAN_DIM)
            c.bar(0, y + 2, W, min(1.0, ig["act"] / max(1, maxf)), CYAN)
            y += 3
        else:
            c.text(0, y, "No Intel integrated GPU detected", MUTED, dim=True)
            y += 1

    # ---- footer ---------------------------------------------------------
    if H >= 2:
        footer = (
            f"NVIDIA-SMI   ·   REFRESH 0.6s   ·   MEM CLOCK {st.mem_clock:.0f} MHz"
            f"   ·   CTRL+Q TO CLOSE"
        )
        c.text(0, H - 1, footer, MUTED, dim=True)


def main():
    canvas = Canvas()
    state = GpuState()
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
