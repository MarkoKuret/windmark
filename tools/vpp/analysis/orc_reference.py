"""Model against ORC certificates: the VPP run on class files of real boats, compared with their ORC velocity
predictions.

Usage (from tools/vpp): .venv/bin/python analysis/orc_reference.py [variant ...] [--boats j70,melges24,...]
Variants are named patches of model constants (VARIANTS); 'base' is the shipped model. Each boat is solved with
every config, flat and reef at the ORC rows (beat VMG, 52 to 150 deg, run VMG) and TWS 6 to 20 kn; the best valid
cell is compared with the ORC speed (kn) of its certificate. The reference class files (analysis/reference) model
the boats from their published dimensions and ORC certificate data (sail areas, displacement, crew, beam, draft,
sailing length LSM0); wm7 and wm12 are the game classes against their nearest ORC boats (lightair_2026-11.md).
"""
import math
import os
import sys
from contextlib import contextmanager

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

from windmark_vpp import boatclass, geometry, hydro, solver  # noqa: E402
from windmark_vpp.perf import Generator, NF, NR  # noqa: E402
from windmark_vpp.solver import REEFS  # noqa: E402

KN = 0.514444
TWS_ORC = [6, 8, 10, 12, 14, 16, 20]
TWS_KN = np.array(TWS_ORC, float)
ROWS = ["beat", 52, 60, 75, 90, 110, 120, 135, 150, "run"]

# ORC one-design certificates 2019 (data.orc.org/public/od/2019/<class>.od.pdf), velocity prediction in knots,
# TWS 6 8 10 12 14 16 20 kn.
ORC = {
    "j70": {"beat": [3.03, 3.70, 4.20, 4.53, 4.64, 4.66, 4.63],
            52: [4.61, 5.54, 6.00, 6.31, 6.51, 6.59, 6.64], 60: [4.88, 5.74, 6.17, 6.53, 6.85, 6.98, 7.03],
            75: [5.15, 5.95, 6.34, 6.78, 7.28, 7.67, 7.92], 90: [5.46, 6.22, 6.76, 7.06, 7.43, 8.01, 9.01],
            110: [5.53, 6.32, 7.04, 7.82, 8.36, 8.76, 9.89], 120: [5.36, 6.21, 6.89, 7.77, 8.77, 9.46, 10.82],
            135: [4.81, 5.85, 6.46, 7.14, 8.01, 9.03, 12.62], 150: [4.09, 5.15, 5.90, 6.37, 6.93, 7.70, 10.55],
            "run": [3.54, 4.46, 5.11, 5.52, 6.00, 6.67, 9.13]},
    "melges24": {"beat": [3.36, 4.10, 4.59, 4.77, 4.82, 4.83, 4.87],
                 52: [5.15, 6.05, 6.48, 6.72, 6.84, 6.90, 7.10], 60: [5.46, 6.25, 6.70, 7.09, 7.26, 7.35, 7.62],
                 75: [5.74, 6.40, 6.94, 7.61, 7.99, 8.19, 8.50], 90: [5.79, 6.59, 7.05, 7.68, 8.56, 9.11, 9.60],
                 110: [5.88, 6.73, 7.66, 8.29, 8.88, 9.45, 11.14], 120: [5.74, 6.62, 7.52, 8.64, 9.41, 10.02, 11.66],
                 135: [5.12, 6.21, 6.95, 7.89, 9.08, 10.46, 13.33], 150: [4.32, 5.46, 6.26, 6.90, 7.73, 8.74, 12.29],
                 "run": [3.74, 4.73, 5.42, 5.97, 6.69, 7.57, 10.64]},
    "farr40": {"beat": [4.27, 5.16, 5.55, 5.72, 5.85, 5.98, 5.99],
               52: [6.51, 7.54, 7.85, 7.99, 8.08, 8.21, 8.33], 60: [6.90, 7.77, 8.09, 8.26, 8.37, 8.49, 8.72],
               75: [7.19, 7.94, 8.39, 8.72, 8.92, 9.06, 9.39], 90: [7.16, 7.95, 8.46, 9.00, 9.43, 9.71, 10.03],
               110: [6.88, 7.97, 8.50, 8.93, 9.35, 9.84, 11.11], 120: [6.70, 7.91, 8.61, 9.22, 9.66, 10.17, 11.34],
               135: [6.08, 7.50, 8.24, 9.00, 9.87, 10.88, 12.42], 150: [5.13, 6.45, 7.48, 8.19, 8.87, 9.64, 11.79],
               "run": [4.44, 5.59, 6.48, 7.20, 7.78, 8.38, 10.21]},
}
CLASSES = os.path.join(HERE, "..", "..", "..", "data", "classes")
BOATS = {   # name: (class file, ORC certificate)
    "j70": (os.path.join(HERE, "reference", "j70.boat.json"), "j70"),
    "melges24": (os.path.join(HERE, "reference", "melges24.boat.json"), "melges24"),
    "farr40": (os.path.join(HERE, "reference", "farr40.boat.json"), "farr40"),
    "wm7": (os.path.join(CLASSES, "wm7.boat.json"), "melges24"),
    "wm12": (os.path.join(CLASSES, "wm12.boat.json"), "farr40"),
}
BEAT = np.arange(30.0, 60.1, 1.0)
RUN = np.arange(120.0, 180.1, 1.0)
FIXED = np.array([52, 60, 75, 90, 110, 120, 135, 150.0])


@contextmanager
def patched(pairs):
    old = []
    for obj, name, val in pairs:
        old.append((obj, name, getattr(obj, name)))
        setattr(obj, name, val)
    try:
        yield
    finally:
        for obj, name, val in reversed(old):
            setattr(obj, name, val)


# --- the model before WM-139 (2026-11), for the before/after tables ----------------------------------------------
def dsyhs_a0_in(p):
    """The Delft residuary as coded before 2026-11: a0 inside the V^(1/3)/LWL factor (a transcription error)."""
    x = np.array([1.0, p["LCBfpp/LWL"], p["Cp"], p["V^(2/3)/Aw"], p["BWL/LWL"], p["LCBfpp/LCFfpp"], p["BWL/Tc"],
                  p["Cm"]])
    return (x @ hydro.DSYHS_A) * p["V^(1/3)/LWL"]


def resolve_hazen(self, cl, cd, aref, reef, beta_e, aws_e):
    """Rig._resolve before 2026-11: Hazen's effective heights (deck mirror close-hauled) and a fixed 0.005."""
    b = self.boat
    h_close = 1.1 * b.mast_height * reef
    h_free = 1.1 * (b.mast_height - b.freeboard) * reef
    u = np.clip((beta_e - np.radians(40)) / np.radians(30), 0, 1)
    h = h_close + (h_free - h_close) * u * u * (3 - 2 * u)
    cdi = cl * cl * (1.0 / (math.pi * h * h / aref) + 0.005)
    cd0 = solver.WINDAGE_CD * (b.beam_max * b.freeboard + (b.mast_height - b.freeboard) * b.mast_chord) / aref
    cdt = cd + cdi + cd0
    q = 0.5 * solver.RHO_AIR * aws_e * aws_e * aref
    sb, cb = np.sin(beta_e), np.cos(beta_e)
    return q * (cl * sb - cdt * cb), q * (cl * cb + cdt * sb)


def cf_hughes_orc(re):
    """ORC canoe-body friction (eq. 6.2): Hughes line with form factor 1.05, Re on 0.85 L (scaled from 0.7 L)."""
    re = np.maximum(re * 0.85 / 0.7, 1e4)
    return 1.05 * 0.066 / (np.log10(re) - 2.03) ** 2


VARIANTS = {
    "base": [],
    # the shipped model before WM-139
    "before": [(hydro, "dsyhs_coefficient", dsyhs_a0_in), (solver.Rig, "_resolve", resolve_hazen),
               (hydro, "HUMP_STRETCH", 0.4)],
    # one piece of the old model at a time
    "a0_in": [(hydro, "dsyhs_coefficient", dsyhs_a0_in)],
    "hazen": [(solver.Rig, "_resolve", resolve_hazen)],
    # sensitivities tried in the search (lightair_2026-11.md): ORC's friction line, the crew on the rail from
    # upright, no wind gradient
    "fric_orc": [(hydro, "cf_ittc", cf_hughes_orc)],
    "crew_full": [(geometry, "CREW_FULL_HIKE", 1e-3)],
    "no_gradient": [(solver, "wind_at", lambda tws, z: tws * (np.asarray(z) * 0 + 1))],
}


def variant_patches(variant):
    """A named variant, or '+'-joined names with 's<stretch>', 'f<fn0>', 'g<dlr_none>' parameter tokens."""
    if variant in VARIANTS:
        return VARIANTS[variant]
    out = []
    for tok in variant.split("+"):
        if tok in VARIANTS:
            out += VARIANTS[tok]
        elif tok[0] == "s":
            out.append((hydro, "HUMP_STRETCH", float(tok[1:])))
        elif tok[0] == "f":
            out.append((hydro, "HUMP_FN0", float(tok[1:])))
        elif tok[0] == "g":
            out.append((hydro, "PLANING_DLR_NONE", float(tok[1:])))
        else:
            raise KeyError(tok)
    return out


def solve(path, variant, tws_kn=None):
    """Best speed (kn) per ORC row and TWS over every config, flat and reef: {row: array over tws_kn}."""
    tws_kn = TWS_KN if tws_kn is None else tws_kn
    with patched(variant_patches(variant)):
        boat = boatclass.load(path)
        g = Generator(boat)
        twa = np.concatenate([BEAT, FIXED, RUN])
        best = np.zeros((len(tws_kn), len(twa)))
        for front, rig in g.rigs:
            fi = np.repeat(np.arange(NF), NR)[None, None, :]
            rf = np.tile(REEFS, NF)[None, None, :]
            st = g.solver.solve(rig, fi, rf, (tws_kn * KN)[:, None, None], np.radians(twa)[None, :, None])
            V = np.where(st.valid & (st.V > 0.02), st.V, 0.0).reshape(len(tws_kn), len(twa), -1).max(axis=-1) / KN
            best = np.maximum(best, V)
    out = {}
    nb = len(BEAT)
    out["beat"] = (best[:, :nb] * np.cos(np.radians(BEAT))).max(axis=1)
    for k, a in enumerate(FIXED):
        out[int(a)] = best[:, nb + k]
    out["run"] = (best[:, nb + len(FIXED):] * -np.cos(np.radians(RUN))).max(axis=1)
    return out


def report(name, variant, res, base=None):
    ref = ORC[BOATS[name][1]]
    print(f"\n## {name} / {variant} against ORC {BOATS[name][1]}  (kn: model / ORC / %; TWS "
          + " ".join(f"{t:g}" for t in TWS_KN) + ")")
    err = []
    for r in ROWS:
        cells = []
        for i, t in enumerate(TWS_KN):
            m, o = res[r][i], ref[r][TWS_ORC.index(int(t))]
            d = 100 * (m / o - 1)
            err.append((t, d))
            cells.append(f"{m:5.2f}/{o:5.2f} {d:+4.0f}%")
        print(f"{str(r):>5} " + " | ".join(cells))
    e = np.array(err)
    for lo, hi, lab in ((6, 8, "6-8 kn"), (10, 12, "10-12 kn"), (14, 20, "14-20 kn")):
        sel = e[(e[:, 0] >= lo) & (e[:, 0] <= hi), 1]
        if not len(sel):
            continue
        print(f"  {lab}: mean {sel.mean():+.1f} %, mean |err| {np.abs(sel).mean():.1f} %, worst {sel.min():+.0f}/{sel.max():+.0f} %")


if __name__ == "__main__":
    args = sys.argv[1:]
    boats = list(BOATS)
    if "--tws" in args:
        i = args.index("--tws")
        TWS_KN = np.array([float(x) for x in args[i + 1].split(",")])
        del args[i:i + 2]
    if "--boats" in args:
        i = args.index("--boats")
        boats = args[i + 1].split(",")
        del args[i:i + 2]
    for v in args or ["base"]:
        for b in boats:
            report(b, v, solve(BOATS[b][0], v))
