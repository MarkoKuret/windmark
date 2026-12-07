"""Tiling cloth detail of the baked sails (sail_visuals.md §11.2 "Fine structure"): the millimetre structure no sail
image can hold, one seamless tile per cloth, 0.125 m across, made from photo-scanned cloth (ambientCG, CC0,
docs/THIRD_PARTY.md) kept resampled in data/liveries/_cloth/, with the ripstop grid and the laminate's scrim drawn
on top at sailmaker sizes.

RGBA = relief (red, green: the normal's x and y, 0.5 = flat), brightness (blue: albedo factor / 2, so 0.5 = x1) and
roughness offset + 0.5 (alpha). Written by the staging step into game/generated/liveries/_cloth/ (not hand-owned).

`import_scan` resamples an ambientCG download (its *_NormalGL, *_Color and *_Roughness PNGs) into the source folder.
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

from .common import DATA, F32

SOURCES = DATA / "_cloth"
TILE_M = 0.125

# per cloth: the scan, the tile size, the rms strengths of relief slope, brightness and roughness (sail_visuals.md
# §11.2), and the extras drawn on top
CLOTH = {
    "dacron": {"scan": "fabric038", "size": 1024, "slope": 0.10, "bright": 0.03, "cloud": 0.035, "rough": 0.05},
    "laminate": {"scan": "plastic013a", "size": 512, "slope": 0.05, "bright": 0.0, "cloud": 0.0, "rough": 0.0,
                 "crinkle": ("foil001", 0.25), "scrim": True},
    "nylon": {"scan": "fabric081a", "size": 512, "slope": 0.06, "bright": 0.02, "cloud": 0.025, "rough": 0.05,
              "ripstop": 0.006},
}


def _resize_wrap(img, size):
    """Resamples a seamless image to size x size and keeps it seamless (filtered over its wrapped neighbours)."""
    w, h = img.size
    pad = w // 8
    big = Image.new(img.mode, (w + 2 * pad, h + 2 * pad))
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            big.paste(img, (pad + dx * w, pad + dy * h))
    s = size / w
    p = round(pad * s)
    out = big.resize((size + 2 * p, size + 2 * p), Image.LANCZOS, reducing_gap=3.0)
    return out.crop((p, p, p + size, p + size))


def import_scan(folder, asset, size, dest=SOURCES):
    """Resamples an ambientCG material folder (`<id>_..._NormalGL.png`, `_Color.png`, `_Roughness.png`) into
    `dest/<asset>_normal.png` (RGB, OpenGL), `_albedo.png` (grey: the colour's brightness) and `_roughness.png`
    (grey). Missing maps are skipped."""
    folder, dest = Path(folder), Path(dest)
    dest.mkdir(parents=True, exist_ok=True)
    out = []
    for key, name, mode in (("NormalGL", "normal", "RGB"), ("Color", "albedo", "L"), ("Roughness", "roughness", "L")):
        found = sorted(folder.glob(f"*_{key}.png"))
        if not found:
            continue
        im = _resize_wrap(Image.open(found[0]).convert("RGB" if mode == "RGB" else "L"), size)
        p = dest / f"{asset}_{name}.png"
        im.save(p, optimize=True, compress_level=9)
        out.append(p)
    return out


def _load(asset, name, size):
    p = SOURCES / f"{asset}_{name}.png"
    if not p.exists():
        return None
    im = Image.open(p)
    if im.size != (size, size):
        im = _resize_wrap(im, size)
    return np.asarray(im).astype(F32) / 255.0


def _norm(a):
    """Zero mean, unit rms."""
    a = a - a.mean()
    return a / max(float(np.sqrt((a * a).mean())), 1e-6)


def _lines(f, width):
    """Soft lines at the integers of f (texel units of the line spacing: width in the same units)."""
    d = np.abs(f - np.round(f))
    return np.exp(-(d / width) ** 2)


def _grad(h, px):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * px)
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * px)
    return np.stack([-gx, gy], -1)


def detail(cloth):
    """(size, size, 4) float in [0, 1] of the cloth's detail tile."""
    c = CLOTH[cloth]
    n = c["size"]
    px = TILE_M / n
    v, u = np.mgrid[0:n, 0:n].astype(F32)
    nm = _load(c["scan"], "normal", n)
    xy = (nm[..., :2] * 2.0 - 1.0) if nm is not None else np.zeros((n, n, 2), F32)
    xy = xy - xy.mean(axis=(0, 1))
    if "crinkle" in c:
        cn = _load(c["crinkle"][0], "normal", n)
        if cn is not None:
            cxy = cn[..., :2] * 2.0 - 1.0
            xy = xy + (cxy - cxy.mean(axis=(0, 1))) * c["crinkle"][1]
    rms = float(np.sqrt((xy ** 2).sum(-1).mean()))
    xy = xy * (c["slope"] / max(rms, 1e-6))
    al = _load(c["scan"], "albedo", n)
    bright = np.ones((n, n), F32)
    if al is not None:
        # the yarns (finer than 1.5 mm) and the cloth's cloudy density (coarser), each at its own strength
        lo = gaussian_filter(al, 1.5e-3 / px, mode="wrap")
        bright = bright + c["bright"] * _norm(al - lo) + c["cloud"] * _norm(lo)
    ro = _load(c["scan"], "roughness", n)
    rough = c["rough"] * (_norm(ro) if ro is not None else np.zeros((n, n), F32))
    if c.get("ripstop"):
        # a doubled thread every 6 mm both ways (about 0.5 mm wide, 0.05 mm proud), darker and rougher
        k = round(TILE_M / c["ripstop"])
        w = 0.25e-3 / (TILE_M / k)
        rip = np.maximum(_lines(u * k / n, w), _lines(v * k / n, w))
        xy = xy + _grad(0.00005 * rip, px)
        bright = bright - 0.07 * rip
        rough = rough + 0.05 * rip
    if c.get("scrim"):
        # the X-ply scrim seen through the film: threads every 8 mm square to the tile, diagonal pairs every 16 mm
        k = round(TILE_M / 0.008)
        kd = round(TILE_M / 0.016)
        w = 0.2e-3 / (TILE_M / k)
        sq = np.maximum(_lines(u * k / n, w), _lines(v * k / n, w))
        wd = 0.2e-3 / (TILE_M / kd) * 1.41
        dg = np.maximum(_lines((u + v) * kd / n, wd), _lines((u - v) * kd / n, wd))
        s = np.maximum(sq, 0.8 * dg)
        xy = xy + _grad(0.00002 * s, px)
        bright = bright + 0.04 * s
        rough = rough - 0.03 * s
    out = np.concatenate([xy * 0.5 + 0.5, (np.clip(bright, 0, 2) * 0.5)[..., None], (rough + 0.5)[..., None]], -1)
    return np.clip(out, 0, 1).astype(F32)
