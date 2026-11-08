"""Catamaran: two hulls joined by a front and a rear beam, a trampoline between them, a rotating wing mast stepped
on the front beam, daggerboards and transom-hung rudders on both hulls (docs/specs/data_format.md 3.9).

Each hull is the monohull generator's canoe body (hull.py) lofted from the class's hull fields, which describe one
hull, displacing half the sailing mass less its board and rudder; the two are placed `hull_spacing` apart. The
model, the physics sidecar and the previews keep the monohull's frames and file layout (tools/boatgen/README.md),
so the engine, the VPP and the livery tools read a catamaran as they read a monohull:

- the class's `hull` (HullShape) is one hull in its own frame (y from its centreline); the boat frame has the
  starboard hull at y = -c and the port hull at y = +c, c = hull_spacing / 2;
- each hull's skin keeps its uv1 hull atlas: the outer and the inner side of a hull use the band of the side they
  face, so the starboard band is on both starboard-facing sides and text reads bow-first everywhere;
- the deck node holds both hull tops (plan-view uv1 over the whole boat) and the transoms (each its own copy of the
  transom frame, so both carry the transom name panel);
- each rudder is its own node (`rudder_port`, `rudder_starboard`) turning about its stock, as a monohull's twin
  rudders (sidecar `rig.rudders`); the tiller bar and its extension are the node `rudder`, which the two tiller arms
  carry sideways without turning it (sidecar `rig.tiller_bar`).
"""
import copy

import numpy as np

from . import classfile, hardware
from .appendages import Appendages
from .build import Boat, paint_zones
from .hull import HullShape
from .mesh import (Geom, Part, grid, merge, normalize, planar_polygon, rounded_rect, superellipsoid_box, sweep,
                   translate, rot_axis, frame_z, tube, revolve, ellipse, seg, mesh_volume, mesh_area, split_by_plane_z)
from .rig import Rig, _circle

# deck crown of a hull top, fraction of the local half-beam (sport catamaran hulls are domed)
CROWN = 0.5
CROWN_EXP = 2.4


def _orient(g, want):
    if np.mean(g.N @ np.asarray(want, dtype=np.float64)) < 0:
        return g.flipped()
    return g


def _shift(part, dy):
    """A copy of a part moved sideways by dy (links kept)."""
    out = Part()
    out.extend(part, translate([0.0, dy, 0.0]))
    return out


def _filter(part, drop):
    """The part without the pieces whose tag starts with one of `drop` (their attachment links go too)."""
    out = Part()
    for mat, gs in part.slots.items():
        for g in gs:
            if g.tag and g.tag.startswith(drop):
                continue
            out.slots.setdefault(mat, []).append(g)
    out.links = [(a, h) for a, h in part.links if not a.startswith(drop)]
    return out


# --------------------------------------------------------------------------------------------------------------
class CatDeck:
    """The walking surfaces of a catamaran in the boat frame (x from the transom, y to port): the two domed hull
    tops, the beams and the trampoline. Provides the Deck interface the rig, the sails and the previews use."""

    def __init__(self, cls, hull, c):
        self.cls, self.hull, self.c = cls, hull, c
        L = hull.L
        self.L = L
        r = cls["rig"]
        self.chord = float(r["mast_chord"])
        self.x_fb = float(r["mast_x"]) - 0.5 * self.chord          # the front beam under the mast axis
        vb = (cls.get("raw", {}).get("visual", {}) or {}).get("beams", {}) or {}
        # rear beam (visual.beams.rear_x, body x; default 7 % of the length forward of the transom)
        tx = float(cls["hull"]["transom_x"])
        self.x_rb = float(vb["rear_x"]) - tx if "rear_x" in vb else 0.07 * L
        s = (L / 6.0) ** 0.5
        self.fb_h, self.fb_w = 0.095 * s, 0.13 * s                  # beam sections: height, fore-and-aft width
        self.rb_h, self.rb_w = 0.085 * s, 0.11 * s
        # beam centres sit on the crown of the hull tops
        self.z_fb = float(self.hull_top(self.x_fb, 0.0)) + 0.5 * self.fb_h - 0.012
        self.z_rb = float(self.hull_top(self.x_rb, 0.0)) + 0.5 * self.rb_h - 0.012
        # trampoline: laced to the beams' inner faces and to a bolt-rope track on each hull top's inboard edge
        self.tx0 = self.x_rb + 0.5 * self.rb_w + 0.01
        self.tx1 = self.x_fb - 0.5 * self.fb_w - 0.01
        self.sag = 0.025 * s
        # compatibility with the monohull Deck (no cockpit, no coachroof)
        self.xc0 = self.xc1 = self.xk0 = self.xk1 = 0.0
        self.has_cabin = False
        self.open_transom = False
        self.margin = 0.05
        self.helm = None
        self.companion = None

    # ------------------------------------------------------------------ analytic surfaces
    def crown(self, x):
        return CROWN * self.hull.bs(x)

    def hull_top(self, x, yl):
        """Height of a hull's domed top at hull-local y (|yl| <= its half-beam)."""
        bs = np.maximum(self.hull.bs(x), 1e-6)
        t = np.clip(np.abs(yl) / bs, 0, 1)
        return self.hull.zs(x) + self.crown(x) * (1 - t ** CROWN_EXP) ** (1 / CROWN_EXP)

    def track_y(self, x):
        """Hull-local |y| of the trampoline's bolt-rope track on the hull top's inboard side."""
        return 0.62 * np.maximum(self.hull.bs(x), 0.05)

    def tramp_z(self, x, y):
        x, y = np.broadcast_arrays(np.asarray(x, dtype=np.float64), np.asarray(y, dtype=np.float64))
        u = np.clip((x - self.tx0) / max(self.tx1 - self.tx0, 1e-6), 0, 1)
        z_beams = self.z_rb + (self.z_fb - self.z_rb) * u
        ye = self.c - self.track_y(x)
        z_edge = self.hull_top(x, self.track_y(x)) + 0.01
        v = np.clip(np.abs(y) / np.maximum(ye, 1e-6), 0, 1)
        # flat along the beams, the edges at the track; a little sag in the middle
        w = 1 - (2 * u - 1) ** 4
        z0 = z_beams + (z_edge - z_beams) * w * 0.0
        z = z0 + (z_edge - z0) * v ** 6
        return z - self.sag * w * (1 - v ** 2)

    def on_hull(self, x, y):
        yl = np.abs(np.asarray(y, dtype=np.float64)) - self.c
        return np.abs(yl) <= self.hull.bs(x)

    def deck_z(self, x, y):
        """The surface at (x, y): a hull top, the trampoline between the beams, else the sheer height (the open
        water between the hulls forward of the front beam reads as the hulls' sheer)."""
        x, y = np.broadcast_arrays(np.asarray(x, dtype=np.float64), np.asarray(y, dtype=np.float64))
        yl = np.abs(y) - self.c
        on = np.abs(yl) <= self.hull.bs(x)
        z = np.where(on, self.hull_top(x, yl), self.hull.zs(x))
        tr = (~on) & (x >= self.tx0) & (x <= self.tx1) & (np.abs(y) < self.c)
        z = np.where(tr, self.tramp_z(x, y), z)
        fb = (np.abs(x - self.x_fb) <= 0.5 * self.fb_w) & (np.abs(y) <= self.c)
        rb = (np.abs(x - self.x_rb) <= 0.5 * self.rb_w) & (np.abs(y) <= self.c)
        z = np.where(fb, np.maximum(z, self.z_fb + 0.5 * self.fb_h), z)
        z = np.where(rb, np.maximum(z, self.z_rb + 0.5 * self.rb_h), z)
        return z if z.ndim else float(z)

    def surface_z(self, x, y):
        return np.asarray(self.deck_z(x, y), dtype=np.float64)

    def surface(self, x, y, h=2e-3):
        f = lambda a, b: float(self.deck_z(a, b))
        z = f(x, y)
        n = normalize(np.array([-(f(x + h, y) - f(x - h, y)) / (2 * h), -(f(x, y + h) - f(x, y - h)) / (2 * h), 1.0]))
        kind = "deck" if bool(self.on_hull(x, y)) else ("tramp" if self.tx0 <= x <= self.tx1 else "beam")
        return z, n, kind

    def deck_normal(self, x, y, h=1e-3):
        return self.surface(x, y, h)[1]

    def yc(self, x):
        return np.zeros_like(np.asarray(x, dtype=np.float64))

    def floor_z(self, x):
        return np.asarray(self.deck_z(x, 0.0))

    def yk(self, x):
        return np.zeros_like(np.asarray(x, dtype=np.float64))

    yk_roof = yk

    def cab_height(self, x):
        return np.zeros_like(np.asarray(x, dtype=np.float64))

    def in_cockpit(self, x, y):
        return False

    def in_cabin(self, x, y):
        return False

    def in_slot(self, x, y):
        return np.zeros(np.broadcast(np.asarray(x), np.asarray(y)).shape, dtype=bool)

    def face_frame(self):
        return None

    # ------------------------------------------------------------------ uv1 frames
    def plan_rect(self):
        L = self.L
        m = 0.01 * L
        hb = self.c + float(np.max(self.hull.bs(np.linspace(0, L, 200)))) + m
        return (-m, hb, L + 2 * m, 2 * hb)

    def plan_uv1(self, P):
        x0, yt, w, h = self.plan_rect()
        P = np.asarray(P, dtype=np.float64)
        return np.stack([(P[:, 0] - x0) / w, (yt - P[:, 1]) / h], -1)

    def transom_outline(self, skin=None):
        """One hull's transom face in hull-local y (x = 0): the skin's station from the starboard sheer down to the
        keel and up to the port sheer, closed along the domed top."""
        hull = self.hull
        y, z, _ = hull.station(0.0, *(skin or (18, 13)))
        stbd = np.stack([np.zeros_like(y), -y, z], -1)[::-1]
        port = np.stack([np.zeros_like(y), y, z], -1)[1:]
        bs0 = float(hull.bs(np.array([0.0]))[0])
        ys = np.linspace(bs0, -bs0, 15)
        top = [[0, yy, float(self.hull_top(0.0, yy))] for yy in ys[1:-1]]
        return np.vstack([stbd, port, np.array(top)])

    def transom_rect(self):
        if not hasattr(self, "_transom_rect"):
            P = self.transom_outline()
            self._transom_rect = (float(np.abs(P[:, 1]).max()), float(P[:, 2].max()), float(P[:, 2].min()))
        return self._transom_rect

    def transom_uv1(self, P):
        """uv1 of a transom point given in hull-local y (each hull's transom carries the whole frame)."""
        h, top, bot = self.transom_rect()
        P = np.asarray(P, dtype=np.float64)
        return np.stack([(h - P[:, 1]) / (2 * h), (top - P[:, 2]) / (top - bot)], -1)

    def transom_name_panel(self, rudder_half=0.0):
        """(y_port, y_stbd, z_top, z_bottom) in hull-local y: the band of the transom above the waterline, to
        starboard of the rudder fittings."""
        hull = self.hull
        bs0 = float(hull.bs(np.array([0.0]))[0])
        z_top = float(hull.zs(np.array([0.0]))[0]) - 0.03
        z_bt = float(self.cls["hull"]["boot_top"][1])
        ya = -(rudder_half + 0.02)
        yb = -0.85 * bs0
        return (ya, yb, z_top, max(z_bt + 0.02, z_top - 0.12))

    # ------------------------------------------------------------------ mesh
    def build(self, n_st=90, n_y=13):
        """Both hull tops (gelcoat, a non-slip band where the crew stand) and transoms."""
        part = Part()
        hull = self.hull
        L = self.L
        xs = np.unique(np.concatenate([hull.stations_x(n_st), [self.x_rb - 0.25, self.x_fb + 0.45]]))
        xs = xs[(xs >= 0) & (xs <= L)]
        bs = np.maximum(hull.bs(xs), 1e-5)
        # across: denser towards the edges (the dome turns down there)
        t = np.sin(np.linspace(-np.pi / 2, np.pi / 2, n_y))
        Yl = bs[:, None] * t[None, :]
        X = np.broadcast_to(xs[:, None], Yl.shape)
        Z = self.hull_top(X, Yl)
        ns = (xs >= self.x_rb - 0.25) & (xs <= self.x_fb + 0.45)
        i0, i1 = int(np.argmax(ns)), len(ns) - int(np.argmax(ns[::-1]))
        for c in (self.c, -self.c):
            P = np.stack([X, Yl + c, Z], -1)
            uv0 = np.stack([X, Yl + c], -1)
            for a, b, mat in ((0, i0 + 1, "gelcoat"), (i0, i1, None), (i1 - 1, len(xs), "gelcoat")):
                if b - a < 2:
                    continue
                if mat:
                    part.add(mat, _orient(grid(P[a:b], uv0[a:b]), [0, 0, 1]))
                    continue
                # the crew's band: non-slip inside a gelcoat margin each side
                j0, j1 = 2, n_y - 2
                part.add("gelcoat", _orient(grid(P[a:b, :j0 + 1], uv0[a:b, :j0 + 1]), [0, 0, 1]))
                part.add("nonslip", _orient(grid(P[a:b, j0:j1], uv0[a:b, j0:j1]), [0, 0, 1]))
                part.add("gelcoat", _orient(grid(P[a:b, j1 - 1:], uv0[a:b, j1 - 1:]), [0, 0, 1]))
        for gs in part.slots.values():
            for g in gs:
                g.uv1 = self.plan_uv1(g.P)
        out = self.outline = self.transom_outline()
        for c in (self.c, -self.c):
            g = planar_polygon(out, [-1, 0, 0])
            g.uv1 = self.transom_uv1(g.P)
            g = g.transformed(translate([0.0, c, 0.0]))
            part.add("transom", g)
        return part


# --------------------------------------------------------------------------------------------------------------
class CatRig(Rig):
    """The rig of a catamaran: a rotating wing mast stepped on a ball on the front beam, shrouds to the hulls,
    forestay on a bridle to both bows, diamond wires over one pair of swept spreaders, trapeze wires, a short boom
    without a vang, and a bowsprit (the gennaker pole) from the front beam with bobstays to the bows."""

    def __init__(self, cls, hull, deck):
        super().__init__(cls, hull, deck)
        self.c = deck.c
        L = hull.L
        s = self.scale
        self.z_step = deck.z_fb + 0.5 * deck.fb_h + 0.035          # on the mast ball
        # diamond spreaders half way up to the hounds, swept well aft
        zsp = self.z_step + 0.47 * (self.z_hounds - self.z_step)
        reach = 0.42 * (L / 6.0) ** 0.5
        self.sweep = 0.55
        self.spreaders = [(zsp, np.array([self.x_mast - reach * np.tan(self.sweep), reach, zsp]))]
        self.cap_top = np.array([self.x_mast, 0.0, self.z_hounds])
        # shroud chainplates on the hulls' outboard side, a little aft of the front beam
        self.chainplate_x = deck.x_fb - 0.12
        self.chainplate_yl = 0.55 * float(hull.bs(np.array([self.chainplate_x]))[0])
        # bows: the bridle and bobstay fittings on each hull's top
        self.x_bow = L - 0.10
        # the gennaker pole runs from the front beam to its end ahead of the bows
        self.sprit_end = np.array([L + self.sprit, 0.0, float(deck.hull_top(L - 0.05, 0.0)) + 0.02])
        self.pole_root = np.array([deck.x_fb + 0.5 * deck.fb_w + 0.02, 0.0, deck.z_fb])
        self.boom_depth = 0.17 * s

    def bow_point(self, side):
        return np.array([self.x_bow, side * self.c, float(self.deck.hull_top(self.x_bow, 0.0)) + 0.02])

    def shroud_foot(self, side):
        x = self.chainplate_x
        yl = self.chainplate_yl
        return np.array([x, side * (self.c + yl), float(self.deck.hull_top(x, yl)) + 0.05])

    def lower_top(self, side):
        return np.array([self.x_mast, side * self.width * 0.4, self.z_step + 0.75])

    def trapeze_points(self, side):
        """(top on the mast, ring) of the two trapeze wires a side."""
        out = []
        top = np.array([self.x_mast, side * self.width * 0.45, self.z_hounds - 0.12])
        for k in range(2):
            x = self.deck.x_fb - 0.30 - 0.22 * k
            ring = np.array([x, side * (self.c - 0.05), float(self.deck.hull_top(x, 0.0)) + 1.05])
            out.append((top + [0, 0, -0.04 * k], ring))
        return out

    def wires(self):
        s = self.scale
        r = self.wire_radius()
        segs = []
        hounds = np.array([self.x_mast + self.chord * 0.5, 0, self.z_hounds])
        for side in (1.0, -1.0):
            sd = "port" if side > 0 else "stbd"
            # shrouds: from the hounds' side straight to the hull (the beam wide enough for no spreaders)
            top = np.array([self.x_mast, side * 0.45 * self.width, self.z_hounds])
            segs.append((top, self.shroud_foot(side) + [0, 0, self.turnbuckle_len()], r, f"shroud_{sd}", "hounds",
                         f"screw_shroud_{sd}"))
            # diamonds: over the spreader tip from the hounds down to the mast above the step
            tip = self.spreaders[0][1] * [1, side, 1]
            segs.append((top - [0, 0, 0.1], tip, r * 0.8, f"diamond_{sd}_0", "hounds", f"spreader_0_{sd}_tip"))
            segs.append((tip, self.lower_top(side), r * 0.8, f"diamond_{sd}_1", f"spreader_0_{sd}_tip", "mast"))
            # bridle: the forestay's tack to the bow
            segs.append((np.array([self.x_tack, 0.0, self.z_tack]), self.bow_point(side), r * 1.1, f"bridle_{sd}",
                         "bridle_plate", f"bow_fitting_{sd}"))
            # bobstay: the pole end to the bow
            if self.sprit > 0:
                segs.append((self.sprit_end, self.bow_point(side) + [0.04, 0, -0.01], r * 0.8, f"bobstay_{sd}",
                             "sprit_end", f"bow_fitting_{sd}"))
            # trapeze wires
            for k, (a, b) in enumerate(self.trapeze_points(side)):
                segs.append((a, b, r * 0.75, f"trapeze_{sd}_{k}", "mast", f"trapeze_ring_{sd}_{k}"))
        segs.append((np.array([self.x_tack, 0.0, self.z_tack]), hounds, r * 1.1, "forestay", "bridle_plate", "hounds"))
        return segs

    def rigging_part(self):
        p = Part()
        s = self.scale
        for a, b, r, name, ha, hb in self.wires():
            p.add("metal", tube(np.array([a, b]), r, 6, caps=False), tag=name)
            d = normalize(b - a)
            for e, sgn, h, end in ((a, 1.0, ha, "a"), (b, -1.0, hb, "b")):
                p.add("metal", tube(np.array([e, e + sgn * d * 0.07]), r * 2.0, 8), tag=f"{name}_{end}")
                p.attach(f"{name}_{end}", h)
                p.attach(name, f"{name}_{end}")
        from .hardware import turnbuckle
        tb = self.turnbuckle_len()
        for side in (1.0, -1.0):
            sd = "port" if side > 0 else "stbd"
            F = self.shroud_foot(side)
            top = np.array([self.x_mast, side * 0.45 * self.width, self.z_hounds])
            d = normalize(top - F)
            # shroud adjuster on a chainplate through the hull top
            z, n, _ = self.deck.surface(F[0], F[1])
            strap = Part().add("metal", superellipsoid_box((0.06, 0.012, 0.09), 0.3, 8, 5, center=(0, 0, 0.03)))
            p.extend(strap, frame_z(np.array([F[0], F[1], z]), n, np.array([1.0, 0, 0])), tag=f"chainplate_{sd}")
            p.attach(f"chainplate_{sd}", "deck")
            M = frame_z(F, d, np.array([1.0, 0, 0]))
            p.extend(turnbuckle(tb, self.wire_radius() * 1.4), M, tag=f"screw_shroud_{sd}")
            p.attach(f"screw_shroud_{sd}", f"chainplate_{sd}")
            # bow fitting: a plate with an eye for the bridle and the bobstay
            B = self.bow_point(side)
            p.add("metal", superellipsoid_box((0.16, 0.05, 0.03), 0.3, 8, 4, center=B - [0.02, 0, 0.01]),
                  tag=f"bow_fitting_{sd}")
            p.attach(f"bow_fitting_{sd}", "deck")
            # trapeze rings and handles, shock cord down to the hull
            for k, (a, b) in enumerate(self.trapeze_points(side)):
                ring = revolve([(0.028, -0.005), (0.036, -0.005), (0.036, 0.005), (0.028, 0.005)], 12, sharp=(1, 2))
                p.add("metal", ring.transformed(translate(b - [0, 0, 0.04]) @ rot_axis([1, 0, 0], np.pi / 2)),
                      tag=f"trapeze_ring_{sd}_{k}")
                p.add("rubber", tube(np.array([b - [0, 0, 0.02], b + [0, 0, -0.2]]), 0.012, 6), tag=f"trapeze_handle_{sd}_{k}")
                foot = np.array([b[0], b[1] + side * 0.04, float(self.deck.hull_top(b[0], 0.04)) + 0.01])
                p.add("rope_control", tube(np.array([b - [0, 0, 0.2], foot]), 0.003, 5), tag=f"trapeze_cord_{sd}_{k}")
        # bridle plate: the forestay's tack with the two bridle wires
        T = np.array([self.x_tack, 0.0, self.z_tack])
        p.add("metal", superellipsoid_box((0.07, 0.05, 0.04), 0.3, 8, 4, center=T), tag="bridle_plate")
        return p

    def mast_part(self):
        p = super().mast_part()
        p = _filter(p, ("mast_instrument", "antenna", "anemometer", "vang_tang", "sprit", "mast_step", "mast_collar",
                        "crane"))
        s = self.scale
        # the mast ball on the front beam and the mast's foot casting over it
        ball = superellipsoid_box((0.07, 0.07, 0.07), 1.0, 12, 8,
                                  center=[self.x_mast, 0.0, self.deck.z_fb + 0.5 * self.deck.fb_h + 0.012])
        p.add("metal", ball, tag="mast_ball")
        p.attach("mast_ball", "front_beam")
        p.add("carbon", superellipsoid_box((self.chord * 0.9, self.width * 1.1, 0.06), 0.4, 10, 5,
                                           center=[self.x_mast, 0.0, self.z_step + 0.0]), tag="mast_foot")
        p.attach("mast_foot", "mast_ball")
        # rotation arm at the mast foot (the spanner)
        p.add("metal", superellipsoid_box((0.3, 0.025, 0.02), 0.3, 8, 4,
                                          center=[self.x_mast - 0.15, 0.0, self.z_step + 0.12]), tag="mast_spanner")
        p.attach("mast_spanner", "mast")
        if self.sprit > 0:
            n = seg(10, 2)
            path = np.linspace(self.pole_root, self.sprit_end, n)
            p.add("carbon", sweep(path, _circle(0.03 * s ** 0.5, seg(16, 4)), scale_along=np.linspace(1, 0.8, n)),
                  tag="sprit")
            p.attach("sprit", "front_beam")
            p.add("metal", superellipsoid_box((0.05, 0.045, 0.045), 0.5, 8, 5, center=self.sprit_end), tag="sprit_end")
            p.attach("sprit_end", "sprit")
            # the pole's root fitting on the front beam
            p.add("metal", superellipsoid_box((0.12, 0.08, 0.06), 0.3, 8, 5, center=self.pole_root - [0.04, 0, 0]),
                  tag="sprit_root")
            p.attach("sprit_root", "front_beam")
        return p

    def boom_part(self):
        p = super().boom_part()
        p = _filter(p, ("vang", "boom_bail"))
        # the mainsheet's upper block under the boom end
        s = self.scale
        end = self.boom_end
        ub = hardware.block(0.08)
        z = self.boom_bottom(end[0] + 0.12)
        p.extend(ub, translate([end[0] + 0.12, 0.0, z]) @ rot_axis([1, 0, 0], np.pi), tag="mainsheet_upper")
        p.attach("mainsheet_upper", "boom")
        self.ms_upper = np.array([end[0] + 0.12, 0.0, z - 0.08 * 0.62])
        return p


# --------------------------------------------------------------------------------------------------------------
class CatBoat(Boat):
    """A catamaran built and written like a monohull Boat (build.py), with its own deck, rig and hardware."""

    is_cat = True

    def __init__(self, cls, log=print):
        import time
        self.cls = cls
        self.log = log
        t0 = time.time()
        mh = cls["multihull"]
        self.c = 0.5 * mh["spacing"]
        self.hull = HullShape(cls)
        # each hull carries one board and one rudder: the appendages of one hull (the class's rudder.count 2 is
        # the pair, one a hull, not a monohull's twin rudders)
        self.hull_cls = copy.deepcopy(cls)
        self.hull_cls["rudder"].update({"count": 1, "y": 0.0, "cant": 0.0})
        self.app = Appendages(self.hull_cls, self.hull)
        rho = classfile.RHO_SEA
        # each hull floats half the sailing mass, less its own board and rudder
        V_hull = 0.5 * cls["hull"]["dwl_mass"] / rho
        self.V_app_est = self.app.estimate_volume()
        self.V_canoe_target = V_hull - self.V_app_est
        log(f"{cls['id']}: catamaran, hulls {mh['spacing']:.2f} m apart; {cls['hull']['displacement']:.0f} kg + crew "
            f"{cls['crew']['weight']:.0f} kg -> {V_hull:.4f} m3 a hull at the DWL, canoe body {self.V_canoe_target:.4f} m3")
        self.hydro = self.hull.solve(self.V_canoe_target, log=log)
        self.app = Appendages(self.hull_cls, self.hull)
        self.app.keel_part()
        self.app.rudder_part()
        V_app = sum(v for v, _ in self.app.volumes().values())
        if abs(V_app - self.V_app_est) > 1e-4 * V_hull:
            self.V_canoe_target = V_hull - V_app
            self.hull._fit_volume(self.V_canoe_target, 121)
            self.hydro = self.hull.hydro(241)
            self.app = Appendages(self.hull_cls, self.hull)
        self.deck = CatDeck(cls, self.hull, self.c)
        self.parts = {}
        self._build()
        log(f"  built in {time.time() - t0:.1f} s")

    # ------------------------------------------------------------------ build
    def _both(self, part):
        """A hull-local part on both hulls."""
        out = Part()
        out.extend(part, translate([0.0, self.c, 0.0]))
        out.extend(part, translate([0.0, -self.c, 0.0]))
        return out

    def _build(self):
        cls = self.cls
        port, stbd = self.hull.skin()
        self.skin_local = (port, stbd)
        self.skin = tuple(g.transformed(translate([0, dy, 0])) for dy in (self.c, -self.c) for g in (port, stbd))
        self.parts["hull"] = paint_zones(list(self.skin), cls["hull"]["boot_top"]).tag_all("hull")
        self.parts["deck"] = self.deck.build().tag_all("deck")
        keel = self.app.keel_part()
        self.parts["keel"] = self._both(keel)
        self.rig = CatRig(cls, self.hull, self.deck)
        from .sails import build_sails
        self.sails = build_sails(cls, self.rig, self.deck)
        for spec in cls["sails"]:
            m = self.sails[spec["id"]].measure
            if m:
                self.log(f"  sail {spec['id']}: luff {m['luff']:.2f}, leech {m['leech']:.2f}, foot {m['foot']:.2f}, "
                         f"mid girth {m['mid_girth']:.2f} m, rule area {m['rule_area']:.1f} m2 (class {spec['area']:.1f})")
                if abs(spec["area"] - m["rule_area"]) > 0.03 * m["rule_area"]:
                    print(f"warning: {cls['id']} sail {spec['id']}: class area {spec['area']:.1f} m2 is not the "
                          f"planform's rule area {m['rule_area']:.1f} m2 (data_format.md 3.5)")
        heads = [sl for sl in self.sails.values() if sl.type in ("jib", "genoa")]
        if heads:
            self.rig.jib_clew = heads[0].P[0, -1]
        self.parts["mast"] = self.rig.mast_part()
        self.parts["rigging"] = self.rig.rigging_part()
        self.parts["boom"] = self.rig.boom_part()
        hw = self._hardware()
        self.parts["hardware"] = hw
        self.parts["mainsheet"] = hardware.mainsheet_tackle(self.ms_lower, self.rig.ms_upper, 0.9)
        self.mainsheet_ends = (self.ms_lower, self.rig.ms_upper, 0.0, 0.9)
        self.lifelines = []
        self.rope_paths = []
        self.parts.update(self.rudder_nodes)
        self.parts["rudder"] = self.bar_part
        self.pivots = {**self.rudder_stocks, "rudder": self.bar_pivot, "boom": self.rig.gooseneck}
        for name, sail in self.sails.items():
            self.parts["sail_" + name] = sail.part()

    def _hardware(self):
        """Beams, dolphin striker, trampoline, traveller, sheet blocks, the gudgeons and the daggerboard tops (static:
        the body node); the rudders and the tiller bar on their own (rudder_nodes, bar_part)."""
        d, h, app = self.deck, self.hull, self.app
        c = self.c
        p = Part()
        # ---- beams: a front beam under the mast and a rear beam, ends resting on the hull tops
        for name, x, z, bh, bw in (("front_beam", d.x_fb, d.z_fb, d.fb_h, d.fb_w),
                                   ("rear_beam", d.x_rb, d.z_rb, d.rb_h, d.rb_w)):
            path = np.array([[x, -c, z], [x, c, z]])
            prof = rounded_rect(bh, bw, 0.45 * min(bh, bw), 4)
            p.add("carbon", sweep(path, prof, up=np.array([0, 0, 1.0])), tag=name)
            p.attach(name, "deck")
            # beam housing: a moulded fairing on each hull top round the beam's end
            for sy in (1, -1):
                zt = float(d.hull_top(x, 0.0))
                p.add("gelcoat", superellipsoid_box((bw + 0.10, 0.75 * 2 * float(h.bs(np.array([x]))[0]), 0.5 * bh + 0.03),
                                                    0.45, 12, 6, center=[x, sy * c, zt + 0.25 * bh - 0.005]),
                      tag=f"{name}_housing")
                p.attach(f"{name}_housing", "deck")
        # ---- dolphin striker under the front beam's middle, wires to the beam ends
        zb = d.z_fb - 0.5 * d.fb_h
        foot = np.array([d.x_fb, 0.0, zb - 0.32])
        p.add("carbon", sweep(np.array([[d.x_fb, 0, zb + 0.01], foot]), ellipse(0.035, 0.012, 10),
                              up=np.array([1.0, 0, 0])), tag="dolphin_striker")
        p.attach("dolphin_striker", "front_beam")
        for sy in (1, -1):
            end = np.array([d.x_fb, sy * (c - 0.12), zb + 0.01])
            p.add("metal", tube(np.array([foot, end]), 0.003, 6), tag="striker_wire")
        # ---- trampoline
        nx, ny = 24, 21
        xs = np.linspace(d.tx0, d.tx1, nx)
        t = np.linspace(-1, 1, ny)
        ye = c - d.track_y(xs)
        Y = ye[:, None] * t[None, :]
        X = np.broadcast_to(xs[:, None], Y.shape)
        Z = d.tramp_z(X, Y)
        P = np.stack([X, Y, Z], -1)
        g = _orient(grid(P, np.stack([X, Y], -1)), [0, 0, 1])
        p.add("rubber", g, tag="tramp")
        p.attach("tramp", "front_beam", "rear_beam", "deck")
        # bolt-rope tracks along the hulls and the lacing along the beams
        for sy in (1, -1):
            edge = np.stack([xs, sy * ye, d.tramp_z(xs, sy * ye)], -1)
            p.add("metal", tube(edge + [0, 0, 0.004], 0.009, 6), tag="tramp_track")
        for x0 in (d.tx0, d.tx1):
            yy = np.linspace(-c + 0.2, c - 0.2, 40)
            zz = d.tramp_z(np.full_like(yy, x0), yy)
            p.add("rope", tube(np.stack([np.full_like(yy, x0), yy, zz + 0.006], -1), 0.005, 5), tag="tramp_lacing")
        # ---- traveller on the rear beam: track, car, the mainsheet's lower block with its cam cleat
        zt = d.z_rb + 0.5 * d.rb_h
        tr = hardware.track(1.7 * c, 0.03, stops=True)
        p.extend(tr, translate([d.x_rb, 0.0, zt]) @ rot_axis([0, 0, 1], np.pi / 2), tag="traveller")
        p.attach("traveller", "rear_beam")
        p.add("metal", superellipsoid_box((0.07, 0.09, 0.03), 0.3, 8, 4, center=[d.x_rb, 0.0, zt + 0.03]),
              tag="traveller_car")
        p.attach("traveller_car", "traveller")
        lb = hardware.block(0.09)
        p.extend(lb, translate([d.x_rb, 0.0, zt + 0.045]), tag="mainsheet_lower")
        p.attach("mainsheet_lower", "traveller_car")
        self.ms_lower = np.array([d.x_rb, 0.0, zt + 0.045 + 0.09 * 0.62])
        # ---- sheet leads: jib blocks on the trampoline aft of the front beam, gennaker blocks on the rear beam's ends
        jc = getattr(self.rig, "jib_clew", np.array([d.x_fb, 0, 0]))
        xj = min(float(jc[0]) - 0.35, d.tx1 - 0.15)
        yj = 0.42 * c
        self.jib_lead = np.array([xj, yj, float(d.tramp_z(xj, yj)) + 0.06])
        xk = d.x_rb + 0.02
        yk = c - 0.02
        self.kite_lead = np.array([xk, yk, float(d.hull_top(xk, -0.02)) + 0.09])
        for sy in (1, -1):
            for name, q in (("jib_block", self.jib_lead), ("kite_block", self.kite_lead)):
                qq = q * [1, sy, 1]
                zs = float(d.deck_z(qq[0], qq[1]))
                p.extend(hardware.block(0.06), translate([qq[0], qq[1], zs]), tag=f"{name}_{'p' if sy > 0 else 's'}")
                p.add("metal", superellipsoid_box((0.08, 0.05, 0.012), 0.3, 8, 4, center=[qq[0], qq[1], zs + 0.004]),
                      tag=f"{name}_base")
        # cleats the sheets end at (the engine draws the sheet clew -> lead -> cleat)
        self.jib_cleat = np.array([xj - 0.35, 0.18 * c, float(d.tramp_z(xj - 0.35, 0.18 * c)) + 0.05])
        self.kite_cleat = np.array([d.x_rb + 0.6, 0.55 * c, float(d.tramp_z(d.x_rb + 0.6, 0.55 * c)) + 0.05])
        # ---- rudders and the tiller bar: the gudgeons on the transoms are the body's; each rudder (blade, head,
        # pintle straps, tiller arm) is its own node turning about its stock, and the tiller bar with the extension is
        # the node `rudder`, carried sideways by the two arms (a parallelogram: the bar moves, it does not turn)
        s = (h.L / 12) ** 0.7
        p.extend(self._both(hardware.rudder_fittings(app, None, h, s)))
        rud = app.rudder_part()
        arms = Part()
        pv = np.asarray(app.tiller_pivot, dtype=np.float64)
        arm_end = pv + np.array([0.42, 0.0, 0.10])
        path = np.linspace(pv + [0.02, 0, 0], arm_end, 8)
        arms.add("carbon", sweep(path, rounded_rect(0.035, 0.03, 0.01, 2), up=np.array([0, 0, 1.0])), tag="tiller_arm")
        arms.attach("tiller_arm", "rudder_head")
        rud.extend(arms)
        stock = np.asarray(app.rud_stock, dtype=np.float64)
        self.rudder_nodes = {"rudder_port": _shift(rud, c), "rudder_starboard": _shift(rud, -c)}
        self.rudder_stocks = {"rudder_port": stock + [0.0, c, 0.0], "rudder_starboard": stock + [0.0, -c, 0.0]}
        self.tiller_arm = arm_end - stock          # each arm's end from its stock (the bar's joint)
        self.bar_pivot = np.array([arm_end[0], 0.0, arm_end[2]])
        bar = Part()
        cb = np.array([[arm_end[0], -c, arm_end[2]], [arm_end[0], c, arm_end[2]]])
        bar.add("carbon", tube(cb, 0.016, 10), tag="tiller_bar")
        # tiller extension from the bar, lying forward over the trampoline
        a = np.array([arm_end[0], -0.25 * c, arm_end[2] + 0.01])
        b = np.array([arm_end[0] + 1.05, -0.38 * c, float(d.tramp_z(arm_end[0] + 1.05, -0.38 * c)) + 0.05])
        bar.add("rubber", superellipsoid_box((0.04, 0.035, 0.035), 0.6, 8, 5, center=a), tag="tiller_joint")
        bar.add("carbon", tube(np.array([a, b]), 0.012, 8), tag="tiller_extension")
        bar.add("rubber", tube(np.array([b - 0.12 * normalize(b - a), b]), 0.016, 8), tag="tiller_grip")
        self.bar_part = bar
        # ---- daggerboard tops: the case's lip on the hull top and the board's head standing proud of it
        le, cr = app.fin_le_root, app.fin_cr
        xm = le[0] - 0.5 * cr
        th = app.fin_tc * cr
        for sy in (1, -1):
            zt = float(d.hull_top(xm, 0.0))
            p.add("rubber", superellipsoid_box((cr + 0.06, th + 0.03, 0.012), 0.25, 10, 4,
                                               center=[xm, sy * c, zt + 0.003]), tag="board_case")
            p.attach("board_case", "deck")
            p.add("carbon", superellipsoid_box((cr * 0.95, th * 0.9, 0.14), 0.25, 10, 5,
                                               center=[xm, sy * c, zt + 0.06]), tag="board_head")
            p.add("rubber", tube(np.array([[xm - 0.3 * cr, sy * c, zt + 0.13], [xm + 0.3 * cr, sy * c, zt + 0.13]]),
                                 0.012, 8), tag="board_handle")
            # inspection port aft
            xp = 0.55
            p.add("rubber", superellipsoid_box((0.14, 0.14, 0.012), 1.0, 14, 4,
                                               center=[xp, sy * c, float(d.hull_top(xp, 0.0)) + 0.002]),
                  tag="inspection_port")
        return p

    # ------------------------------------------------------------------ sheets and the engine's leads
    def sheet_leads(self):
        """running.sheet_leads for a catamaran: starboard (y < 0) lead blocks and the cleat each sheet ends at."""
        return {"headsail": {"lead": self.jib_lead * [1, -1, 1], "winch": self.jib_cleat * [1, -1, 1], "drum": 0.03},
                "flying": {"lead": self.kite_lead * [1, -1, 1], "winch": self.kite_cleat * [1, -1, 1], "drum": 0.03}}

    def posed_sheets(self, corners, types):
        from .hardware import rope
        part = Part()
        r = 0.004
        ld = self.sheet_leads()
        for sid, cn in corners.items():
            t = types[sid]
            if t == "main":
                continue
            fly = t in ("code_zero", "spinnaker_asym", "spinnaker_sym")
            slot = "rope_kite_sheet" if fly else "rope_sheet"
            k = ld["flying" if fly else "headsail"]
            clew = cn["clew"]
            part.add(slot, rope([clew, k["lead"], k["winch"]], r, sag=0.004))
            lazy = k["lead"] * [1, -1, 1]
            if fly:
                fwd = np.array([self.rig.x_tack + 0.3, 0.0, self.rig.z_tack + 1.0])
                part.add(slot, rope([clew, fwd, lazy], r * 0.9, sag=0.05))
                tack = cn["tack"]
                if np.linalg.norm(tack - self.rig.sprit_end) > 0.02:
                    part.add(slot, rope([tack, self.rig.sprit_end], r))
                head = cn["head"]
                mast = np.array([self.rig.x_mast + 0.5 * self.rig.chord, 0.0, min(head[2] + 0.05, self.rig.z_top - 0.1)])
                part.add("rope_halyard_kite", rope([head, mast], r))
            else:
                mid = 0.5 * (clew + lazy)
                mid[2] = float(self.deck.deck_z(mid[0], mid[1])) + 0.03
                part.add(slot, rope([clew, mid, lazy], r * 0.9, sag=0.01))
        return part

    def posed_parts(self, pose):
        from . import running
        orig = running.sheets
        running.sheets = lambda boat, corners, types: boat.posed_sheets(corners, types)
        try:
            return super().posed_parts(pose)
        finally:
            running.sheets = orig

    # ------------------------------------------------------------------ the game model
    def game_parts(self):
        cls = self.cls
        parts = {"hull": self.parts["hull"], "deck": self.parts["deck"], "keel": self.parts["keel"]}
        with hardware.lowpoly():
            rig = self.rig
            parts["mast"] = rig.mast_part()
            parts["rigging"] = rig.rigging_part()
            parts["boom"] = rig.boom_part()
            parts["hardware"] = self._hardware()
            parts.update(self.rudder_nodes)
            parts["rudder"] = self.bar_part
            parts["mainsheet"] = hardware.mainsheet_tackle(self.ms_lower, rig.ms_upper, 0.9)
        body = Part()
        for name in self.BODY:
            for mat, gs in parts.pop(name).slots.items():
                for g in gs:
                    body.add(f"{name}:{mat}", g)
        out = {"body": body, **parts}
        for name in self.sails:
            out["sail_" + name] = self.parts["sail_" + name]
        return out

    def painted_part(self):
        return Part()

    def line_on_face(self, P):
        return np.zeros(len(np.asarray(P)), bool)

    def shadow_proxy(self):
        """Shadow casters inside the drawn surfaces: each hull's skin and top shrunk inward, the trampoline just
        under the drawn one, the mast; the boom under the boom node."""
        from .shadow import mast as mast_proxy, boom_geom, INSET
        h, d = self.hull, self.deck
        static = Part()
        xs = np.linspace(0.08, h.L - 0.12, 13)
        rings = []
        for x in xs:
            y, z, _ = h.station(float(x), 4, 3)
            bs = float(h.bs(np.array([x]))[0])
            # the half section from the keel to the sheer, pulled in by the inset, then across the top under the dome
            yy = np.maximum(y - INSET, 0.0)
            zz = np.maximum(z, float(z.min()) + INSET)
            zz[-1] = min(zz[-1], float(d.hull_top(x, max(bs - INSET, 0.0))) - INSET)
            loop = np.vstack([np.stack([-yy[::-1], zz[::-1]], -1), np.stack([yy[1:], zz[1:]], -1)])
            rings.append(np.c_[np.full(len(loop), x), loop])
        R = np.array(rings)
        g = grid(R, close_v=True)
        if mesh_volume(g)[0] < 0:
            g = g.flipped()
        for sy in (1, -1):
            static.add("shadow", g.transformed(translate([0, sy * self.c, 0])))
        # trampoline 2 cm under the drawn one
        nx, ny = 6, 5
        xs = np.linspace(d.tx0 + 0.02, d.tx1 - 0.02, nx)
        t = np.linspace(-1, 1, ny)
        ye = self.c - d.track_y(xs) - 0.02
        Y = ye[:, None] * t[None, :]
        X = np.broadcast_to(xs[:, None], Y.shape)
        P = np.stack([X, Y, d.tramp_z(X, Y) - 0.02], -1)
        static.add("shadow", _orient(grid(P), [0, 0, 1]))
        static.add("shadow", mast_proxy(self.rig))
        boom = Part().add("shadow", boom_geom(self.rig))
        return static, boom, Part()

    # ------------------------------------------------------------------ liveries
    def livery_panels(self):
        """Name and number panels on the hull atlas (both hulls carry the same atlas, see the module notes)."""
        return super().livery_panels()

    def livery_transom(self):
        d = self.deck
        h, top, bot = d.transom_rect()
        r_half = 0.5 * self.app.head_gap + 0.03
        yp, ys, zt, zb = d.transom_name_panel(r_half)
        uv = d.transom_uv1(np.array([[0.0, yp, zt], [0.0, ys, zb]]))
        return {"rect": [round(h, 4), round(top, 4), round(bot, 4)],
                "panel": {"uv1": [round(float(v), 4) for v in (uv[0, 0], uv[0, 1], uv[1, 0], uv[1, 1])],
                          "size": [round(yp - ys, 3), round(zt - zb, 3)]}}

    def attachment_gaps(self):
        return []


# --------------------------------------------------------------------------------------------------------------
# physics sidecar of a catamaran (the keys of physics.py, tools/boatgen/README.md "Physics sidecar")

def _r(v, n=4):
    from .physics import _r as r_
    return r_(v, n)


def hydrostatics(boat):
    """Both hulls: displaced volume and its error, LCB, form coefficients of one hull, wetted surface."""
    from .classfile import RHO_SEA
    h, hull, app, cls = boat.hydro, boat.hull, boat.app, boat.cls
    ox = boat.origin_x()
    vols = app.volumes()
    V_c = h["V"]
    V_app = sum(v for v, _ in vols.values())
    V = 2 * (V_c + V_app)
    lcb_x = (V_c * h["lcb_x"] + sum(v * c[0] for v, c in vols.values())) / (V_c + V_app)
    disp_target = cls["hull"]["dwl_mass"]
    disp = V * RHO_SEA
    lwl, bwl, Tc = h["lwl"], h["bwl"], h["Tc"]
    wet = 0.0
    for g in boat.skin:
        below, _ = split_by_plane_z(g, 0.0)
        wet += mesh_area(below) if below is not None else 0.0
    A_fin, A_rud = app.lateral_areas()
    return {
        "rho_water": RHO_SEA, "hulls": 2, "hull_spacing_m": _r(2 * boat.c, 3),
        "dwl_mass_kg": disp_target,
        "dwl_mass_note": "class displacement (no crew) plus crew weight, shared by the two hulls",
        "displaced_mass_generated_kg": _r(disp, 1),
        "displacement_error_pct": _r(100 * (disp - disp_target) / disp_target, 3),
        "volume_m3": {"total": _r(V), "canoe_body_each": _r(V_c), "board_each": _r(vols["fin"][0]),
                      "rudder_immersed_each": _r(vols["rudder"][0])},
        "lcb_x": _r(lcb_x - ox), "lcb_pct_lwl_aft_of_fwd_end": _r(100 * (hull.x_fwl - lcb_x) / hull.Lwl, 2),
        "lwl_m": _r(lwl, 3), "bwl_m": _r(bwl, 3), "canoe_draft_m": _r(Tc, 3), "draft_total_m": _r(app.draft, 3),
        "waterplane_area_m2": _r(2 * h["Aw"], 3),
        "prismatic": _r(V_c / (h["Amax"] * hull.Lwl)), "midship": _r(h["Amax"] / (bwl * Tc)),
        "midship_requested": cls["hull"]["midship_target"],
        "wetted_surface_m2": {"canoe_bodies": _r(wet, 3)},
        "kg_per_cm_immersion": _r(RHO_SEA * 2 * h["Aw"] * 0.01, 1),
        "lateral_area_m2": {"board_each": _r(A_fin, 3), "rudder_each": _r(A_rud, 3)},
        "fit": {"section_exponent": _r(hull.n, 3), "entrance_fullness": _r(hull.phi_f, 3),
                "run_fullness": _r(hull.phi_a, 3), "bilge_half_breadth": _r(hull.W, 3),
                "at_limit": bool(getattr(hull, "n_clamped", False))},
    }


def waterline(boat, n=64):
    """The DWL contour of each hull, as a closed loop (outer side forward, inner side aft): "port" the port hull,
    "starboard" the starboard hull."""
    from .physics import to_body
    hull, ox = boat.hull, boat.origin_x()
    xs = np.linspace(hull.x_awl, hull.x_fwl, n)
    ys = np.array([hull.half_breadth_at(x, 0.0) for x in xs])
    out = {}
    for name, c in (("port", boat.c), ("starboard", -boat.c)):
        loop = np.vstack([np.stack([xs, c + np.sign(c) * ys, 0 * xs], -1),
                          np.stack([xs[::-1], c - np.sign(c) * ys[::-1], 0 * xs], -1)])
        out[name] = _r(to_body(loop, ox), 4)
    return out


def buoyancy_samples(boat):
    """physics.buoyancy_samples of one hull, placed on both."""
    from .physics import buoyancy_samples as one
    b = one(boat)
    P = np.asarray(b["position"], dtype=np.float64)
    N = np.asarray(b["normal"], dtype=np.float64)
    A = np.asarray(b["area_m2"], dtype=np.float64)
    P2 = np.vstack([P + [0, boat.c, 0], P - [0, boat.c, 0]])
    V_check = 2 * float(b["canoe_volume_check_m3"])
    return {"count": int(len(P2)), "position": _r(P2, 4), "normal": _r(np.vstack([N, N]), 4),
            "area_m2": _r(np.concatenate([A, A]), 5), "canoe_volume_check_m3": _r(V_check, 3)}


def collision(boat, n_st=14, n_g=4):
    """Low-poly closed hulls (canoe body to the domed top), boards and rudders as slabs, on both sides."""
    from .physics import _slab
    hull, deck, app = boat.hull, boat.deck, boat.app
    xs = np.linspace(0.0, hull.L, n_st)
    rings = []
    for x in xs:
        y, z, _ = hull.station(x, n_g + 1, n_g)
        half = np.stack([y, z], -1)
        crown = [0.0, float(deck.hull_top(x, 0.0))]
        loop = np.vstack([half[:0:-1] * [-1, 1], half, [crown]])
        rings.append(np.c_[np.full(len(loop), x), loop])
    R = np.array(rings)
    m = R.shape[1]
    g = grid(R, close_v=True)
    caps = []
    for ring, sgn in ((R[0], 1), (R[-1], -1)):
        Pc = np.vstack([ring.mean(0), ring])
        I = np.array([[0, 1 + (i + 1) % m, 1 + i] if sgn > 0 else [0, 1 + i, 1 + (i + 1) % m] for i in range(m)])
        caps.append(Geom(Pc, I))
    col = merge([g] + caps)
    if mesh_volume(col)[0] < 0:
        col = col.flipped()
    le_r, le_t = app.fin_le_root, app.fin_le_tip
    fin = _slab(np.array([le_r, le_t, le_t - [app.fin_ct, 0, 0], le_r - [app.fin_cr, 0, 0]]), app.fin_tc * app.fin_cr)
    rp = np.array([app.rud_le_root, app.rud_le_tip, app.rud_le_tip - [app.rud_ct, 0, 0],
                   app.rud_le_root - [app.rud_cr, 0, 0]])
    rud = _slab(rp, app.rud_tc * app.rud_cr)
    out = {}
    for side, c in (("port", boat.c), ("stbd", -boat.c)):
        M = translate([0.0, c, 0.0])
        out[f"hull_{side}"] = col.transformed(M)
        out[f"board_{side}"] = fin.transformed(M)
        out[f"rudder_{side}"] = rud.transformed(M)
    return out


def _convex_ccw(P):
    """Strictly convex hull of 2-D points, counter-clockwise (Andrew's monotone chain, collinear points dropped)."""
    P = sorted(set((round(float(x), 5), round(float(y), 5)) for x, y in P))

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lo, hi = [], []
    for p in P:
        while len(lo) >= 2 and cross(lo[-2], lo[-1], p) <= 1e-9:
            lo.pop()
        lo.append(p)
    for p in reversed(P):
        while len(hi) >= 2 and cross(hi[-2], hi[-1], p) <= 1e-9:
            hi.pop()
        hi.append(p)
    return np.array(lo[:-1] + hi[:-1])


def collision_outline(boat):
    """The core's 2-D collision outline (collisions.md 2.1): the convex hull of both hulls' sheer plan, body frame,
    counter-clockwise."""
    h, ox = boat.hull, boat.origin_x()
    ss = [0.0, 0.15, 0.3, h.s_m, 0.6, 0.75, 0.87, 0.95]
    pts = []
    for s in ss:
        x = s * h.L
        b = float(h.bs(np.array([x]))[0])
        pts += [(x, boat.c + b), (x, -boat.c - b)]
    pts += [(h.L, boat.c), (h.L, -boat.c)]
    P = _convex_ccw(pts) - [ox, 0.0]
    # start at the stern on starboard, as the monohull's outline does
    k = int(np.argmin(P[:, 0] * 1e3 + P[:, 1]))
    P = np.roll(P, -k, 0)
    e = np.roll(P, -1, 0) - P
    cr = e[:, 0] * np.roll(e, -1, 0)[:, 1] - e[:, 1] * np.roll(e, -1, 0)[:, 0]
    return {"outline": _r(P, 4), "vertices": len(P), "convex_ccw": bool((cr > 0).all())}


def perf_inputs(boat):
    """physics.perf_inputs for a catamaran: hull points on both hulls (sea.md 5.1 allows any 1 to 64), the outline
    round both hulls, the wind-shadow width over the whole beam and the heel attitude of the two hulls together."""
    from .physics import heel_attitude, to_body
    h = boat.hydro
    cls, rig, hull = boat.cls, boat.rig, boat.hull
    ox = boat.origin_x()
    lwl, bwl = float(h["lwl"]), float(h["bwl"])
    pts = []
    for xb in (0.45 * lwl, -0.45 * lwl, 0.2 * lwl, 0.0, -0.2 * lwl):
        pts += [(xb, boat.c), (xb, -boat.c)]
    main = next(s for s in boat.sails.values() if s.type == "main")
    heads = [s for s in boat.sails.values() if s.type in ("jib", "genoa")]
    plan = [main] + heads[:1]
    A = sum(s.area for s in plan)
    ce = sum(s.centroid() * s.area for s in plan) / A
    spin = [s for s in boat.sails.values() if s.type.startswith("spinnaker")]
    spin_foot = float(np.linalg.norm(spin[0].P[0, -1] - spin[0].P[0, 0])) if spin else 0.0
    beam = cls["multihull"]["beam_overall"]
    return {
        "loa": _r(hull.L, 4), "lwl": _r(lwl, 4), "bwl": _r(bwl, 4),
        "hull_points": _r(pts, 4),
        "collision": collision_outline(boat),
        "wind_shadow": {"height": _r(rig.z_top, 3), "ce_x": _r(ce[0] - ox, 3), "stern_x": _r(-ox, 3),
                        "chord": _r(cls["rig"]["J"] + cls["rig"]["E"], 3), "width_min": _r(1.5 * cls["rig"]["E"], 3),
                        "width_spinnaker": _r(spin_foot + cls["rig"]["E"], 3) if spin else None,
                        "turb_width": _r(beam, 3)},
        "sail_plan_ce": _r(to_body(ce[None], ox)[0], 3),
        "heel_attitude": heel_attitude(boat, samples=buoyancy_samples(boat)),
    }


def rig_data(boat):
    """physics.rig_data, with both rudders under `rudders` (each blade's node, stock and axis, as a monohull's twin
    rudders), `rudder_stock` the tiller bar's middle (the node `rudder`) and `tiller_bar` how the bar moves."""
    from .physics import rig_data as mono, to_body
    d = mono(boat)
    ox = boat.origin_x()
    g = lambda p: _r(to_body(np.asarray(p, dtype=np.float64)[None], ox)[0], 4)
    d["rudders"] = [{"node": n, "stock": g(boat.rudder_stocks[n]), "axis": [0.0, 0.0, 1.0]}
                    for n in ("rudder_port", "rudder_starboard")]
    d["rudder_stock"] = g(boat.bar_pivot)
    # the bar rides on the two tiller arms: helm h turns the arms by h * rudder_max about the stock axis and moves
    # the bar (node `rudder`) by the turned arm less the arm at rest, without turning it
    arm = np.asarray(boat.tiller_arm, dtype=np.float64)
    d["tiller_bar"] = {"node": "rudder", "arm": [_r(float(arm[0]), 4), _r(float(arm[1]), 4), _r(float(arm[2]), 4)]}
    d["trapeze"] = [_r(to_body(b[None], ox)[0], 4) for side in (1.0, -1.0) for _, b in boat.rig.trapeze_points(side)]
    return d
