#!/usr/bin/env python3
"""Per-feature frame cost of the race scene (WM-240, docs/PERFORMANCE.md "Graphics cost on the M5").

Runs the sail scene's measured race once per configuration and repetition (a baseline per tier, then the same
with one feature off), each for `--seconds`, drops the first `--drop` seconds, and prints per configuration the
median of the per-second means of the PerfMonitor columns (scripts/perf/perf_monitor.gd) as a Markdown table, with
the delta against its tier's baseline.

Headless (the default) only the main thread is real: the GPU and the render thread read 0, the draw counts too.
`--window` runs the same plan in a window, which is the only way to read the GPU (Godot's viewport render time;
on Metal it reads 0, so the plan runs on Vulkan through MoltenVK with `--driver vulkan`). Never run `--window`
unattended: it opens the game's window.

    python3 game/tests/perf_matrix.py                       # headless, the default plan, tiers L M H
    python3 game/tests/perf_matrix.py --window --driver vulkan --resolution 3024x1964 --reps 3
    python3 game/tests/perf_matrix.py --tiers M --only base,no-wakes --reps 3 --extra=--fps-limit=60  # a later --fps-limit wins

A busy loop on another core keeps the CPU clock up during headless runs (`--no-busy` to skip it): without it the
main thread reads about twice as long and single runs differ by 30 % (PERFORMANCE.md "Low-end pass").
"""
import argparse
import csv
import os
import statistics
import subprocess
import sys
import tempfile
from pathlib import Path

GAME = Path(__file__).resolve().parents[1]

RACE = ["--race", "--fleet=10", "--watch", "--seed=7", "--skip=185", "--no-vsync", "--fps-limit=0"]

# (name, extra flags): one feature off at a time
PLAN = [
    ("base", []),
    ("no-shadows", ["--shadow-splits=0"]),
    ("no-boat-shadows", ["--no-boat-shadows"]),
    ("no-drawn-shadows", ["--no-drawn-shadows"]),
    ("no-wake-buffer", ["--no-wake-buffer"]),
    ("no-wakes", ["--no-wakes"]),
    ("no-sails", ["--no-sails"]),
    ("static-sails", ["--static-sails"]),
    ("no-boats", ["--no-boats"]),
    ("no-water", ["--no-water"]),
    ("water-l", ["--water-shader=l"]),
    ("no-sky", ["--no-sky"]),
    ("no-post", ["--no-post"]),
    ("aa-off", ["--aa=off"]),
    ("fxaa", ["--aa=fxaa"]),
    ("ssao-off", ["--ssao=off"]),
    ("no-venue", ["--no-venue"]),
    ("no-course", ["--no-course"]),
    ("no-hud", ["--no-hud"]),
    ("no-audio", ["--no-audio"]),
    ("no-sim", ["--no-sim"]),
    ("scale-67", ["--render-scale=0.67"]),
    ("scale-50", ["--render-scale=0.5"]),
]

COLS = ["fps", "frame_ms", "main_ms", "process_ms", "render_cpu_ms", "gpu_ms", "gpu_other_ms", "draw_calls",
        "primitives", "sim_ms", "hud_ms", "audio_ms", "sails_ms", "boats_ms", "wakes_ms", "sea_ms", "course_ms",
        "camera_ms"]
SHOW = ["fps", "main_ms", "gpu_ms", "gpu_other_ms", "render_cpu_ms", "draw_calls", "hud_ms", "audio_ms", "sails_ms",
        "wakes_ms", "sea_ms", "course_ms"]


def run_one(godot, tier, flags, a, out):
    cmd = [godot]
    if not a.window:
        cmd.append("--headless")
    else:
        if a.driver:
            cmd += ["--rendering-driver", a.driver]
        if a.resolution:
            cmd += ["--resolution", a.resolution]
    cmd += ["--path", str(GAME), "res://scenes/sail_test.tscn", "--"] + RACE + [
        "--quality=" + tier, "--perf-log=" + str(out), "--perf-seconds=%g" % a.seconds] + flags + a.extra
    subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    rows = []
    if out.exists():
        with open(out) as f:
            for r in csv.DictReader(f):
                if float(r["time_s"]) > a.drop:
                    rows.append(r)
    return rows


def medians(rows):
    m = {}
    for c in COLS:
        v = [float(r[c]) for r in rows if r.get(c) not in (None, "")]
        m[c] = statistics.median(v) if v else 0.0
    return m


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--tiers", default="L,M,H")
    ap.add_argument("--only", default="", help="comma-separated plan names (base is always run)")
    ap.add_argument("--reps", type=int, default=1)
    ap.add_argument("--seconds", type=float, default=16.0)
    ap.add_argument("--drop", type=float, default=5.0)
    ap.add_argument("--window", action="store_true", help="run in a window (reads the GPU; opens the game)")
    ap.add_argument("--driver", default="", help="rendering driver in a window: vulkan (GPU times) or metal")
    ap.add_argument("--resolution", default="", help="window size in a window run, e.g. 3024x1964")
    ap.add_argument("--extra", action="append", default=[], help="a flag added to every run (repeatable)")
    ap.add_argument("--no-busy", action="store_true")
    ap.add_argument("--csv", default="", help="also write every configuration's medians to this CSV")
    a = ap.parse_args()
    godot = os.environ.get("GODOT", "godot")
    only = set(x for x in a.only.split(",") if x)
    plan = [p for p in PLAN if not only or p[0] in only or p[0] == "base"]
    busy = None
    if not a.window and not a.no_busy:
        busy = subprocess.Popen(["sh", "-c", "while :; do :; done"])
    results = {}
    try:
        with tempfile.TemporaryDirectory() as td:
            for tier in a.tiers.split(","):
                for name, flags in plan:
                    rows = []
                    for i in range(a.reps):
                        out = Path(td) / ("%s_%s_%d.csv" % (tier, name, i))
                        rows += run_one(godot, tier, flags, a, out)
                    results[(tier, name)] = medians(rows)
                    m = results[(tier, name)]
                    print("%s %-18s fps %6.1f main %5.2f gpu %5.2f draws %4d" % (tier, name, m["fps"], m["main_ms"],
                          m["gpu_ms"], m["draw_calls"]), file=sys.stderr, flush=True)
    finally:
        if busy:
            busy.kill()
    print("| tier | config | " + " | ".join(SHOW) + " | d main | d gpu |")
    print("| --- | --- | " + " | ".join("---" for _ in SHOW) + " | --- | --- |")
    for (tier, name), m in results.items():
        b = results[(tier, "base")]
        cells = [("%.0f" % m[c]) if c in ("fps", "draw_calls") else "%.3f" % m[c] for c in SHOW]
        print("| %s | %s | %s | %+.3f | %+.3f |" % (tier, name, " | ".join(cells), m["main_ms"] - b["main_ms"],
              m["gpu_ms"] - b["gpu_ms"]))
    if a.csv:
        with open(a.csv, "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(["tier", "config"] + COLS)
            for (tier, name), m in results.items():
                w.writerow([tier, name] + [m[c] for c in COLS])
    return 0


if __name__ == "__main__":
    sys.exit(main())
