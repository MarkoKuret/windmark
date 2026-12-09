"""Boat-class file loading (`windmark.boatclass/1`, docs/specs/data_format.md section 3).

The class file is in SI units with angles in radians and positions in the boat body frame (x forward, y port,
z up, origin on the centreline at the DWL and mid LWL). Generator-only settings live in the `visual` block
(documented in tools/boatgen/README.md); every one of them has a default scaled from the base fields.

`resolve()` turns the file into the flat internal configuration the generator modules use. Internally x runs
forward from the transom (x = 0) to the stem head (x = LOA); body x = internal x + transom_x.
"""
import copy
import json
import math

RHO_SEA = 1025.0     # kg/m^3, sea water
RHO_LEAD = 11340.0   # kg/m^3

SCHEMA = "windmark.boatclass/1"

# ratio of transverse to vertical superellipse exponent of the bottom sections (see hull.py)
SECTION_RATIO = {"v": 0.62, "round": 1.0, "u": 1.45, "flat": 2.0, "chined": 1.3}

SAIL_TYPES = ("main", "jib", "genoa", "code_zero", "spinnaker_sym", "spinnaker_asym")

# per-sail look parameters of docs/specs/sail_visuals.md section 4 (visual.sails.<id>.look); `depth` is the old
# name of the flying-sail depth, still read (a number >= 0) but not written to the sidecar: `camber` replaced it
LOOK_KEYS = ("fill_gain", "fill_curve", "flutter_amp", "flutter_rate", "flutter_rate_max", "twist_top", "camber",
             "depth", "tack_line_max", "furl_radius")


# a kite's set parameters, visual.sails.<id>.set (docs/specs/sail_visuals.md 4.1; spinnakers only): key -> range
_DEG = math.pi / 180.0
SET_KEYS = {"depth_peak_h": (0.1, 0.9), "depth_foot": (0.0, 1.5), "depth_head": (0.0, 1.5),
            "draft_low": (0.25, 0.75), "draft_head": (0.25, 0.75), "draft_from_h": (0.0, 0.95),
            "belly_aft": (0.0, 2.0), "belly_up": (0.0, 2.0), "twist_exp": (0.5, 5.0),
            "twist_awa_lo": (20 * _DEG, 150 * _DEG), "twist_awa_hi": (40 * _DEG, 180 * _DEG),
            "twist_run": (3 * _DEG, 60 * _DEG), "foot_sag": (0.0, 1.0), "foot_sag_h": (0.05, 0.9),
            "girth_foot": (0.6, 1.4), "girth_mid": (0.6, 1.4), "girth_head": (0.6, 1.4),
            "luff_curl": (-1.0, 1.0), "leech_curl": (-1.0, 1.0), "head_drop": (0.0, 0.15),
            "clew_lift": (-0.3, 0.3), "clew_out": (-0.3, 0.3), "clew_h": (0.05, 0.8), "forward": (-0.1, 0.3),
            "tack_rise": (0.0, 0.15), "stay_clear": (0.0, 1.0), "stay_width": (0.1, 1.5), "stay_head": (0.05, 0.9),
            "stay_luff": (0.05, 0.95), "stay_leech": (0.0, 1.0), "loft_depth": (0.3, 1.5),
            "loft_trim": (-20 * _DEG, 20 * _DEG)}
# the set block's string keys (sail_visuals.md 6.5): the shape model, and the kite shape file a loft is built from
SET_MODELS = ("hinge", "loft")


def _set_block(given, st, where):
    """visual.sails.<id>.set validated: an object of SET_KEYS within their ranges, on a spinnaker only."""
    if given is None:
        return {}
    if not isinstance(given, dict):
        raise ClassFileError(f"{where} must be an object")
    if given and st not in ("spinnaker_asym", "spinnaker_sym"):
        raise ClassFileError(f"{where}: set parameters are for spinnakers only (this sail is a {st})")
    for k, x in given.items():
        if k == "model":
            if x not in SET_MODELS:
                raise ClassFileError(f"{where}.model must be one of {SET_MODELS} (got {x!r})")
            continue
        if k == "shape":
            if not isinstance(x, str) or not x.strip():
                raise ClassFileError(f"{where}.shape must name a kite shape file (data/sails/<name>.kite_shape.json)")
            from .kite_loft import load, KiteShapeError
            try:
                sh = load(x)
            except KiteShapeError as e:
                raise ClassFileError(f"{where}.shape: {e}")
            if st != "spinnaker_asym" and sh.get("kind") != "surface":
                raise ClassFileError(f"{where}.shape: a symmetric spinnaker takes a surface shape file (sections are "
                                     "for asymmetric spinnakers)")
            continue
        if k not in SET_KEYS:
            raise ClassFileError(f"{where}.{k} is not a set parameter (model, shape, {', '.join(SET_KEYS)})")
        lo, hi = SET_KEYS[k]
        if isinstance(x, bool) or not isinstance(x, (int, float)) or not math.isfinite(x) or not lo <= x <= hi:
            raise ClassFileError(f"{where}.{k} must be a number from {lo:g} to {hi:g} (got {x})")
    lo, hi = given.get("twist_awa_lo", 60 * _DEG), given.get("twist_awa_hi", 130 * _DEG)
    if hi <= lo:
        raise ClassFileError(f"{where}: twist_awa_hi must be above twist_awa_lo")
    if given.get("model") == "loft" and not given.get("shape"):
        raise ClassFileError(f"{where}: model loft needs a shape (the kite shape file it is lofted from)")
    return dict(given)


# flying-sail shaping keys on sails[] (docs/specs/data_format.md 3.5): key -> allowed range (None: > 0 m)
FLYING_TYPES = ("code_zero", "spinnaker_sym", "spinnaker_asym")
ROUND_RANGE = (-0.1, 0.3)       # edge round depth, fraction of the straight edge
ROUND_POS_RANGE = (0.1, 0.9)    # where the round is deepest, fraction along the edge
SHAPE_KEYS = {"mid_girth": None, "mid_girth_frac": (0.3, 1.2)}
for _e in ("luff", "leech", "foot"):
    SHAPE_KEYS[_e + "_round"] = ROUND_RANGE
    SHAPE_KEYS[_e + "_round_pos"] = ROUND_POS_RANGE


class ClassFileError(ValueError):
    pass


# the coachroof keys of visual.deck.cabin (docs/specs/data_format.md 3.7.2): key -> allowed range
CABIN_KEYS = {"height": (0.05, 0.6), "meet_aft_of_mast": (0.0, 1.5), "length": (0.5, 1e9), "slope_from": (0.0, 0.8),
              "width": (0.2, 0.85), "side_rake": (0.0, 0.8), "edge_radius": (0.01, 0.15), "windows": None,
              # class character (tools/boatgen/README.md): the plan's rounding and a trunk cabin's upright front
              "plan_round": (0.02, 0.95), "front": ("faired", "upright"), "front_length": (0.02, 1.5),
              "front_height": (0.2, 1.0)}


def _cabin(cab, given, L):
    """The coachroof block with its defaults, validated; `meet_aft_of_mast` (default 0.05 s) unless `length` is
    given (one of the two)."""
    where = "$.visual.deck.cabin"
    if not isinstance(given, dict):
        raise ClassFileError(f"{where} must be an object or null")
    for k, x in given.items():
        if k not in CABIN_KEYS:
            raise ClassFileError(f"{where}.{k} is not a coachroof key ({', '.join(CABIN_KEYS)})")
        rng = CABIN_KEYS[k]
        if rng is None:
            if not isinstance(x, bool):
                raise ClassFileError(f"{where}.{k} must be true or false")
            continue
        if isinstance(rng[0], str):
            if x not in rng:
                raise ClassFileError(f"{where}.{k} must be one of {', '.join(rng)}")
            continue
        if isinstance(x, bool) or not isinstance(x, (int, float)) or not math.isfinite(x):
            raise ClassFileError(f"{where}.{k} must be a number")
        if not rng[0] <= x <= rng[1]:
            raise ClassFileError(f"{where}.{k} must be between {rng[0]} and {rng[1]:g} (got {x})")
    if "length" in given and "meet_aft_of_mast" in given:
        raise ClassFileError(f"{where}: give either length or meet_aft_of_mast, not both")
    out = dict(cab)
    if "length" not in given:
        out.pop("length", None)
        out.setdefault("meet_aft_of_mast", 0.05 * (L / 12) ** 0.5)
    return out


# the shorthanded-offshore deck keys (data_format.md 3.7.4): block -> {key: (default, low, high)}; None default =
# required number, a bool default = a switch
OFFSHORE_KEYS = {
    "coaming": {"height": (0.15, 0.03, 0.4), "width": (0.26, 0.05, 0.6), "ramp": (0.08, 0.02, 0.4),
                "fade_aft": (0.5, 0.05, 2.0), "fade_fwd": (0.4, 0.05, 2.0)},
    "dodger": {"length": (1.1, 0.4, 3.0), "height": (0.42, 0.15, 1.0), "overhang": (0.1, 0.0, 0.6),
               "width": (0.95, 0.4, 1.0), "lip": (0.05, 0.02, 0.15), "thickness": (0.018, 0.005, 0.05),
               "solar_panel": (False, None, None)},
    "offshore": {"foot_braces": ([], None, None), "liferaft": (False, None, None), "autopilot": (False, None, None)},
}


def _character(deck):
    """Check the class-character deck keys (tools/boatgen/README.md "Class character")."""
    where = "$.visual.deck"
    if deck["toe_rail_material"] not in ("gelcoat", "alloy", "wood"):
        raise ClassFileError(f"{where}.toe_rail_material must be \"gelcoat\", \"alloy\" or \"wood\"")
    if deck["hardware_finish"] not in ("stainless", "bronze", "black"):
        raise ClassFileError(f"{where}.hardware_finish must be \"stainless\", \"bronze\" or \"black\"")
    ws = deck["winch_scale"]
    if isinstance(ws, bool) or not isinstance(ws, (int, float)) or not 0.5 <= ws <= 2.0:
        raise ClassFileError(f"{where}.winch_scale must be a number from 0.5 to 2")
    if deck["pedestal_finish"] not in ("carbon", "alloy"):
        raise ClassFileError(f"{where}.pedestal_finish must be \"carbon\" or \"alloy\"")
    if deck["hatch_style"] not in ("flush", "classic"):
        raise ClassFileError(f"{where}.hatch_style must be \"flush\" or \"classic\"")
    tr = deck["toe_rail"]
    if isinstance(tr, bool) or not isinstance(tr, (int, float)) or not 0.0 <= tr <= 0.3:
        raise ClassFileError(f"{where}.toe_rail must be a number from 0 (none) to 0.3 m")
    cb = deck.get("coaming_board")
    if cb is not None:
        if not isinstance(cb, dict):
            raise ClassFileError(f"{where}.coaming_board must be an object or null")
        out = {"height": 0.12, "thickness": 0.03, "material": "wood"}
        for k, x in cb.items():
            if k not in out:
                raise ClassFileError(f"{where}.coaming_board.{k} is not a coaming board key ({', '.join(out)})")
            out[k] = x
        for k, lo, hi in (("height", 0.03, 0.5), ("thickness", 0.01, 0.1)):
            x = out[k]
            if isinstance(x, bool) or not isinstance(x, (int, float)) or not lo <= x <= hi:
                raise ClassFileError(f"{where}.coaming_board.{k} must be a number from {lo} to {hi} m")
        if out["material"] not in ("wood", "gelcoat", "carbon"):
            raise ClassFileError(f"{where}.coaming_board.material must be \"wood\", \"gelcoat\" or \"carbon\"")
        deck["coaming_board"] = out
    for b in deck["cockpit"].get("bridges") or []:
        ok = (isinstance(b, list) and len(b) == 2
              and all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in b)
              and b[0] > 0 and b[1] > 0 and b[0] + b[1] < float(deck["cockpit"]["length"]))
        if not ok:
            raise ClassFileError(f"{where}.cockpit.bridges must be a list of [from the cockpit's aft end, length] in "
                                 "metres, each inside the cockpit")
    wa = deck["cockpit"].get("width_aft")
    if wa is not None and (isinstance(wa, bool) or not isinstance(wa, (int, float)) or not 0.2 <= wa <= 1.0):
        raise ClassFileError(f"{where}.cockpit.width_aft must be a number from 0.2 to 1 (of the half-beam)")


def _offshore(deck, L):
    """Fill and check the coaming, dodger and offshore blocks of visual.deck (each null when absent)."""
    for blk, keys in OFFSHORE_KEYS.items():
        given = deck.get(blk)
        if given is None:
            continue
        where = f"$.visual.deck.{blk}"
        if not isinstance(given, dict):
            raise ClassFileError(f"{where} must be an object or null")
        out = {}
        for k, x in given.items():
            if k not in keys:
                raise ClassFileError(f"{where}.{k} is not a {blk} key ({', '.join(keys)})")
        for k, (dflt, lo, hi) in keys.items():
            x = given.get(k, dflt)
            if isinstance(dflt, bool):
                if not isinstance(x, bool):
                    raise ClassFileError(f"{where}.{k} must be true or false")
            elif isinstance(dflt, list):
                if not isinstance(x, list) or not all(isinstance(v, (int, float)) and not isinstance(v, bool)
                                                      and 0 < v for v in x):
                    raise ClassFileError(f"{where}.{k} must be a list of distances > 0 m")
            elif isinstance(x, bool) or not isinstance(x, (int, float)) or not lo <= x <= hi:
                raise ClassFileError(f"{where}.{k} must be a number from {lo:g} to {hi:g} (got {x})")
            out[k] = x
        deck[blk] = out


def _shape(s, st, where):
    """The flying-sail shaping keys of one sails[] entry, validated; {key: float} of the keys given."""
    out = {}
    for k, rng in SHAPE_KEYS.items():
        if s.get(k) is None:
            continue
        if st not in FLYING_TYPES:
            raise ClassFileError(f"{where}.{k}: shaping keys are for code zeros and spinnakers only, not {st}")
        x = s[k]
        if isinstance(x, bool) or not isinstance(x, (int, float)) or not math.isfinite(x):
            raise ClassFileError(f"{where}.{k} must be a number")
        if rng is None and x <= 0:
            raise ClassFileError(f"{where}.{k} must be > 0 m (got {x})")
        if rng is not None and not rng[0] <= x <= rng[1]:
            raise ClassFileError(f"{where}.{k} must be between {rng[0]} and {rng[1]} (got {x})")
        out[k] = float(x)
    if "mid_girth" in out and "mid_girth_frac" in out:
        raise ClassFileError(f"{where}: give mid_girth (m) or mid_girth_frac (of the foot), not both")
    if "luff_round" in out and "leech_round" in out and ("mid_girth" in out or "mid_girth_frac" in out):
        raise ClassFileError(f"{where}: with both luff_round and leech_round fixed the mid girth is an outcome; "
                             "drop mid_girth / mid_girth_frac or one of the two rounds")
    return out


# winglets on the keel fin's tip (visual.keel.wings, class character): key -> (default, low, high)
WING_KEYS = {"span": (None, 0.2, 3.0), "chord_root": (None, 0.2, 6.0), "chord_tip": (None, 0.1, 6.0),
             "anhedral": (0.35, 0.0, 0.8), "sweep": (0.5, 0.0, 1.2), "thickness": (0.11, 0.04, 0.25),
             "x": (0.4, 0.0, 0.9)}


def _wings(given, chord_tip):
    """visual.keel.wings validated: {span (each, along the wing), chord_root, chord_tip, anhedral (rad, down),
    sweep (rad, leading edge), thickness (of the chord), x (root's leading edge aft of the fin tip's, of the tip
    chord)}; None when absent."""
    if given is None:
        return None
    where = "$.visual.keel.wings"
    if not isinstance(given, dict):
        raise ClassFileError(f"{where} must be an object or null")
    out = {}
    for k in given:
        if k not in WING_KEYS:
            raise ClassFileError(f"{where}.{k} is not a wing key ({', '.join(WING_KEYS)})")
    for k, (dflt, lo, hi) in WING_KEYS.items():
        x = given.get(k, dflt)
        if x is None:
            raise ClassFileError(f"{where}.{k} is required")
        if isinstance(x, bool) or not isinstance(x, (int, float)) or not lo <= x <= hi:
            raise ClassFileError(f"{where}.{k} must be a number from {lo:g} to {hi:g} (got {x})")
        out[k] = float(x)
    if out["x"] * chord_tip + out["chord_root"] > 1.05 * chord_tip:
        raise ClassFileError(f"{where}: the wing's root ({out['chord_root']:g} m from {out['x']:g} of the tip chord) "
                             "runs past the fin tip's trailing edge")
    return out


def _deep_merge(base, over):
    out = copy.deepcopy(base)
    for k, v in (over or {}).items():
        if isinstance(v, dict) and isinstance(out.get(k), dict):
            out[k] = _deep_merge(out[k], v)
        else:
            out[k] = copy.deepcopy(v)
    return out


def _req(block, name, path):
    if name not in block:
        raise ClassFileError(f"{path}.{name} is required")
    return block[name]


def load(path):
    with open(path) as f:
        raw = json.load(f)
    return resolve(raw, path)


def resolve(raw, path="<class>"):
    if raw.get("schema", "").split("/")[0] != SCHEMA.split("/")[0] or not raw.get("schema", "").endswith("/1"):
        raise ClassFileError(f"{path}: schema must be {SCHEMA}")
    vis = raw.get("visual", {}) or {}
    c = {"id": _req(raw, "id", "$"), "name": raw.get("name", raw["id"]), "version": raw.get("version", 1),
         "raw": raw}

    # ---------------------------------------------------------------- hull
    H = _req(raw, "hull", "$")
    for k in ("loa", "lwl", "beam_max", "bwl", "draft_canoe", "displacement", "prismatic", "section_shape",
              "rocker", "freeboard", "transom_width", "stem_x", "transom_x"):
        _req(H, k, "$.hull")
    htype = H.get("type", "monohull")
    if htype not in ("monohull", "catamaran"):
        raise ClassFileError(f"$.hull.type {htype!r}: the generator builds monohulls and catamarans")
    stem_x, transom_x = float(H["stem_x"]), float(H["transom_x"])
    L = stem_x - transom_x
    if abs(L - float(H["loa"])) > 0.01:
        raise ClassFileError(f"$.hull: stem_x - transom_x = {L:.3f} m but loa = {H['loa']} m")
    lwl = float(H["lwl"])
    if stem_x < lwl / 2 - 1e-6 or transom_x > -lwl / 2 + 1e-6:
        raise ClassFileError("$.hull: the waterline (+-lwl/2) must lie between transom_x and stem_x")
    sec = H["section_shape"]
    stype = sec.get("type", "round")
    if stype not in SECTION_RATIO:
        raise ClassFileError(f"$.hull.section_shape.type must be one of {list(SECTION_RATIO)}")
    ratio = SECTION_RATIO[stype]
    deadrise = float(sec.get("deadrise", 0.2))
    if stype in ("v", "chined"):
        # more deadrise -> more V-shaped bottom (lower transverse exponent)
        ratio = max(0.5, min(2.0, ratio * (0.2 / max(deadrise, 0.05)) ** 0.5))
    fb = H["freeboard"]
    crew = _req(raw, "crew", "$")
    crew_w = float(_req(crew, "weight", "$.crew"))
    tc = float(H["draft_canoe"])
    vh = vis.get("hull", {}) or {}
    multi = None
    if htype == "catamaran":
        # data_format.md 3.9: the hull fields describe one of the two hulls; beam_max is the overall beam
        spacing = float(_req(H, "hull_spacing", "$.hull"))
        hb = float(H.get("hull_beam", 1.15 * float(H["bwl"])))
        if not 0 < hb < spacing:
            raise ClassFileError("$.hull.hull_beam must be > 0 and less than hull_spacing")
        multi = {"type": "catamaran", "spacing": spacing, "hull_beam": hb,
                 "beam_overall": max(float(H["beam_max"]), spacing + hb)}
    hull = {
        "loa": L, "lwl": lwl, "beam_max": multi["hull_beam"] if multi else float(H["beam_max"]),
        "bwl": float(H["bwl"]), "canoe_draft": tc,
        "displacement": float(H["displacement"]),
        # the DWL is the flotation plane in sailing trim with the crew aboard
        "dwl_mass": float(H["displacement"]) + crew_w,
        "prismatic": float(H["prismatic"]), "section_type": stype, "section_ratio": ratio,
        "midship_target": sec.get("midship_coefficient"),
        "rocker_fwd": float(H["rocker"]["fwd"]), "rocker_aft": float(H["rocker"]["aft"]),
        "freeboard_bow": float(fb["bow"]), "freeboard": float(fb["mid"]), "freeboard_stern": float(fb["stern"]),
        "transom_width": float(H["transom_width"]), "stem_x": stem_x, "transom_x": transom_x,
        "max_beam_station": float(H.get("max_beam_station", 0.45)),
        "bow_fineness": float(H.get("bow_fineness", 1.8)),
        "bow_overhang": stem_x - lwl / 2, "stern_overhang": -lwl / 2 - transom_x,
        # LCB target as a fraction of LWL aft of the forward waterline end
        "lcb": (lwl / 2 - float(H["lcb_x"])) / lwl if "lcb_x" in H else float(vh.get("lcb_fraction", 0.535)),
        "chine": ({"start": float(vh.get("chine_start", 0.42)), "sharpness": 1.0} if stype == "chined" else None),
    }
    for r in ("rocker_fwd", "rocker_aft"):
        if not 0.0 <= hull[r] <= tc + 1e-9:
            raise ClassFileError(f"$.hull.rocker: {r[7:]} must be between 0 and draft_canoe")
    if hull["rocker_aft"] < tc - 1e-3 and hull["stern_overhang"] > 0.01:
        raise ClassFileError("$.hull.rocker.aft < draft_canoe means an immersed transom: transom_x must then be "
                             "-lwl/2")
    hull_vis_defaults = {
        "max_bwl_pos": 0.55,           # fraction of LWL aft of the forward end: widest waterline
        "max_draft_pos": 0.55,         # fraction of LWL aft of the forward end: deepest canoe body
        "keel_line_exponent": 2.6,     # keel-line fullness: 2 = parabolic, larger = flatter bottom
        "transom_bottom_width": 0.90 * hull["transom_width"],
        "bilge_height": float(sec["chine_height"]) if stype == "chined" and "chine_height" in sec
        else 0.18 * hull["freeboard"],  # height of the bilge turn (widest point of the bottom) above DWL
        "topside_flare": 1.7,          # topside curve exponent: 1 = straight flare, 2 = strong
        "deck_camber": 0.022,          # deck crown as a fraction of the local beam
        "sheer_spring": 0.0,           # extra sag of the sheer at mid length
        "boot_top": [0.04, 0.10],      # antifouling up to [0], boot-top stripe up to [1] above the DWL
        "stem_radius": 0.10 * (L / 12) ** 0.5,  # forefoot rounding (m, blend height of keel line and stem)
        "bilge_fillet": 0.12,          # bilge-turn fairing radius, fraction of the station depth (hull.py)
        "counter_height": None,        # counter stern: profile height at the transom above the DWL (hull.zk)
        "stem_curve": 0.0,             # spoon bow: the stem's forward bow above the DWL (m, class character)
        "transom_rake": 0.0,           # a reverse transom: its plane's forward lean from the bottom edge (rad)
        "keel_line_exponent_fwd": None,  # the forebody's own keel-line fullness (default keel_line_exponent)
        "stem_vee": 0.0,               # a fair stem: the hull runs into the stem line at one angle at every height, 0 to 1
        "stem_knuckle": None,          # a rounded stemhead: {angle, rake, radius} (class character)
    }
    hull.update(_deep_merge(hull_vis_defaults, {k: v for k, v in vh.items() if k in hull_vis_defaults}))
    sv = hull["stem_vee"]
    if isinstance(sv, bool) or not isinstance(sv, (int, float)) or not 0.0 <= sv <= 1.0:
        raise ClassFileError("$.visual.hull.stem_vee must be a number from 0 to 1")
    if hull["stem_knuckle"] is not None:
        # {angle: the shallow stem's rise above the horizontal (rad), rake: the stemhead's forward lean from the
        # upright (rad), radius: the knuckle's blend (m)}
        kn = hull["stem_knuckle"]
        dflt = {"angle": (None, 0.05, 0.9), "rake": (0.17, 0.02, 0.8), "radius": (0.15, 0.01, 0.4)}
        if not isinstance(kn, dict) or any(k not in dflt for k in kn):
            raise ClassFileError("$.visual.hull.stem_knuckle must be an object of angle, rake, radius")
        out = {}
        for k, (d0, lo, hi) in dflt.items():
            x = kn.get(k, d0)
            if x is None or isinstance(x, bool) or not isinstance(x, (int, float)) or not lo <= x <= hi:
                raise ClassFileError(f"$.visual.hull.stem_knuckle.{k} must be a number from {lo:g} to {hi:g}")
            out[k] = float(x)
        if math.tan(out["angle"]) * hull["bow_overhang"] > 0.9 * hull["freeboard_bow"]:
            raise ClassFileError("$.visual.hull.stem_knuckle.angle: the shallow stem reaches the sheer before the "
                                 "stem head (lower the angle or shorten the overhang)")
        hull["stem_knuckle"] = out
    c["hull"] = hull
    c["multihull"] = multi
    to_int = lambda xb: float(xb) - transom_x

    # ---------------------------------------------------------------- deck (visual only)
    deck_defaults = {
        "cockpit": {"length": 0.30 * L, "width": 0.62, "depth": 0.42 * (L / 12) ** 0.5, "open_transom": True,
                    "aft_deck": 0.0},
        "cabin": {"height": 0.26 * (L / 12) ** 0.6, "width": 0.58, "slope_from": 0.3, "side_rake": 0.35,
                  "edge_radius": 0.05 * (L / 12) ** 0.5, "windows": True},
        "nonslip_margin": 0.05,
        "toe_rail": 0.035 * (L / 12) ** 0.4,
        "lifelines": L >= 9.0,
        "steering": None,
        "wheel": {"diameter": None, "well": False, "hub_height": None, "twin": False, "spacing": None},   # data_format.md 3.7.3
        "hatches": 1 if L < 9.0 else 2,
        "grinders": 0,                  # coffee-grinder pedestals on the cockpit's centreline
        "halyard_leads": "painted",     # the halyards on deck: painted into the deck maps, or "modelled"
        "coaming": None,          # data_format.md 3.7.4: raised cockpit coamings
        "dodger": None,           # hard dodger over the companionway
        "offshore": None,         # foot braces, liferaft, autopilot ram
        # class character (tools/boatgen/README.md "Class character")
        "toe_rail_material": "gelcoat",     # gelcoat (moulded), alloy or wood
        "coaming_board": None,              # {height, thickness, material}: low boards round the cockpit
        "hardware_finish": "stainless",     # stainless, bronze or black: winches, cleats, blocks, tracks
        "hatch_style": "flush",             # flush (alloy frame, painted) or classic (a raised wooden hatch)
        "winch_scale": 1.0,                 # the primary and secondary winches' size over the rule's (0.5 to 2)
        "pedestal_finish": "carbon",        # carbon, or alloy: grinder and wheel pedestals in alloy, a bare metal wheel
    }
    if multi:
        # a multihull's hull tops: no cockpit well, no coachroof, no lifelines (cat.py builds its own deck)
        deck_defaults["cockpit"].update({"length": 0.0, "open_transom": False})
        deck_defaults["lifelines"] = False
    vcab = (vis.get("deck", {}) or {}).get("cabin", {} if not multi else None)
    deck = _deep_merge(deck_defaults, vis.get("deck", {}))
    if vcab is None:
        deck["cabin"] = None
    else:
        deck["cabin"] = _cabin(deck["cabin"], vcab, L)
    c["deck"] = deck
    _offshore(deck, L)
    _character(deck)

    # ---------------------------------------------------------------- keel
    if multi:
        # a multihull's daggerboards (data_format.md 3.9) are built as a plain fin on each hull
        Bd = raw.get("boards") or raw.get("keel")
        if not isinstance(Bd, dict):
            raise ClassFileError("$.boards is required for a multihull")
        K = {"type": "fin", "depth": _req(Bd, "depth", "$.boards"), "chord_root": _req(Bd, "chord_root", "$.boards"),
             "chord_tip": Bd.get("chord_tip", Bd["chord_root"]), "thickness": Bd.get("thickness", 0.12),
             "sweep": Bd.get("sweep", 0.0), "x": Bd.get("x", 0.0), "fin_mass": 0.0, "bulb_mass": 0.0}
    else:
        K = _req(raw, "keel", "$")
    for k in ("depth", "chord_root", "chord_tip", "x", "fin_mass", "bulb_mass"):
        _req(K, k, "$.keel")
    vk = vis.get("keel", {}) or {}
    ktype = K.get("type", "fin_bulb")
    bulb = None
    if ktype == "fin_bulb" and float(K["bulb_mass"]) > 0:
        bulb = {"mass": float(K["bulb_mass"]), "length": float(K.get("bulb_length", 0.24 * lwl)),
                "diameter": K.get("bulb_diameter"), "flat": float(vk.get("bulb_flat", 1.25))}
    c["keel"] = {"type": ktype, "depth": float(K["depth"]), "chord_root": float(K["chord_root"]),
                 "chord_tip": float(K["chord_tip"]), "thickness": float(K.get("thickness", 0.10)),
                 "sweep": float(K.get("sweep", 0.1)), "x_qc": to_int(K["x"]), "fin_mass": float(K["fin_mass"]),
                 "bulb": bulb, "wings": _wings(vk.get("wings"), float(K["chord_tip"]))}

    # ---------------------------------------------------------------- rudder
    R = _req(raw, "rudder", "$")
    for k in ("depth", "chord_root", "chord_tip", "x"):
        _req(R, k, "$.rudder")
    vr = vis.get("rudder", {}) or {}
    c["rudder"] = {"type": R.get("type", "spade"), "depth": float(R["depth"]), "chord_root": float(R["chord_root"]),
                   "chord_tip": float(R["chord_tip"]), "thickness": float(R.get("thickness", 0.11)),
                   "x_stock": to_int(R["x"]), "max_angle": float(R.get("max_angle", 0.61)),
                   "sweep": float(vr.get("sweep", 0.10))}
    # twin rudders (data_format.md 3.3): `count` 2 hangs a spade either side at `y`, canted outward by `cant`
    count = R.get("count", 1)
    if isinstance(count, bool) or count not in (1, 2):
        raise ClassFileError(f"$.rudder.count must be 1 or 2 (got {count})")
    if count == 2 and c["rudder"]["type"] != "spade" and not multi:
        raise ClassFileError("$.rudder.count 2 (twin rudders) needs type spade")
    for k in ("y", "cant"):
        if k in R and count == 1:
            raise ClassFileError(f"$.rudder.{k} is for twin rudders (count 2) only")
    y = R.get("y", 0.22 * float(H["beam_max"]))
    cant = R.get("cant", 0.0)
    for k, v, lo, hi in (("y", y, 0.05, 0.5 * float(H["beam_max"])), ("cant", cant, 0.0, 0.5)):
        if isinstance(v, bool) or not isinstance(v, (int, float)) or not lo <= v <= hi:
            raise ClassFileError(f"$.rudder.{k} must be a number from {lo:g} to {hi:g} (got {v})")
    c["rudder"].update({"count": count, "y": float(y) if count == 2 else 0.0,
                        "cant": float(cant) if count == 2 else 0.0})

    # ---------------------------------------------------------------- rig
    G = _req(raw, "rig", "$")
    for k in ("I", "J", "P", "E", "mast_height", "mast_x"):
        _req(G, k, "$.rig")
    vg = vis.get("rig", {}) or {}
    mh = float(G["mast_height"])
    rig = {"I": float(G["I"]), "J": float(G["J"]), "P": float(G["P"]), "E": float(G["E"]), "mast_height": mh,
           "mast_x": to_int(G["mast_x"]), "boom_height": G.get("boom_height"),
           "fractional": float(G.get("fractional", 0.8)), "bowsprit": float(G.get("bowsprit", 0.0)),
           "pole": float(G.get("pole", 0.0)),
           # the spinnaker halyard's height above the forestay's hounds (m); absent: at the masthead
           "spinnaker_hoist": None if G.get("spinnaker_hoist") is None else float(G["spinnaker_hoist"])}
    sh_ = rig["spinnaker_hoist"]
    if sh_ is not None and not 0.0 <= sh_ <= mh:
        raise ClassFileError("$.rig.spinnaker_hoist must be a height above the hounds in metres (>= 0)")
    rig_vis_defaults = {
        "mast_chord": 0.0105 * mh + 0.02,   # fore-aft size of the mast section
        "mast_width": 0.62,                 # section width / chord
        "spreaders": 2 if mh > 13 else 1,
        "spreader_sweep": 0.35,             # rad
        "backstay": rig["fractional"] > 0.93 and not multi,
        # class character (tools/boatgen/README.md "Class character")
        "spars": "carbon",                  # the spars' finish: carbon, alloy (anodised) or white (painted)
        "boom_section": "rect",             # rect (a deep rounded rectangle) or round (a classic boom)
        "runners": False,                   # running backstays to the quarters
        "jumpers": False,                   # jumper struts and stays on the topmast (a classic masthead rig)
        "boom_droop": 0.0,                  # the boom's fall aft from the gooseneck (rad): a deck-sweeping boom
    }
    rig.update(_deep_merge(rig_vis_defaults, {k: v for k, v in vg.items() if k in rig_vis_defaults}))
    if rig["spars"] not in ("carbon", "alloy", "white"):
        raise ClassFileError("$.visual.rig.spars must be \"carbon\", \"alloy\" or \"white\"")
    if rig["boom_section"] not in ("rect", "round"):
        raise ClassFileError("$.visual.rig.boom_section must be \"rect\" or \"round\"")
    bd = rig["boom_droop"]
    if isinstance(bd, bool) or not isinstance(bd, (int, float)) or not 0.0 <= bd <= 0.3:
        raise ClassFileError("$.visual.rig.boom_droop must be an angle from 0 to 0.3 rad")
    for k in ("runners", "jumpers"):
        if not isinstance(rig[k], bool):
            raise ClassFileError(f"$.visual.rig.{k} must be true or false")
    c["rig"] = rig

    # ---------------------------------------------------------------- sails
    S = _req(raw, "sails", "$")
    vs = vis.get("sails", {}) or {}
    sails, ids = [], set()
    for i, s in enumerate(S):
        sid, st = _req(s, "id", f"$.sails[{i}]"), _req(s, "type", f"$.sails[{i}]")
        if st not in SAIL_TYPES:
            raise ClassFileError(f"$.sails[{i}].type must be one of {SAIL_TYPES}")
        if sid in ids:
            raise ClassFileError(f"$.sails[{i}].id {sid!r} is not unique")
        ids.add(sid)
        v = vs.get(sid, {}) or {}
        look = v.get("look", {}) or {}
        if not isinstance(look, dict):
            raise ClassFileError(f"$.visual.sails.{sid}.look must be an object")
        for k, x in look.items():
            if k not in LOOK_KEYS:
                raise ClassFileError(f"$.visual.sails.{sid}.look.{k} is not a look parameter ({', '.join(LOOK_KEYS)})")
            if isinstance(x, bool) or not isinstance(x, (int, float)) or not math.isfinite(x) or x < 0:
                raise ClassFileError(f"$.visual.sails.{sid}.look.{k} must be a finite number >= 0")
        _set_block(v.get("set"), st, f"$.visual.sails.{sid}.set")
        sails.append({"id": sid, "type": st, "area": float(_req(s, "area", f"$.sails[{i}]")),
                      "luff": s.get("luff"), "leech": s.get("leech"), "foot": s.get("foot"),
                      "tack_x": None if s.get("tack_x") is None else to_int(s["tack_x"]),
                      "furling": bool(s.get("furling", False)), "shape": _shape(s, st, f"$.sails[{i}] ({sid})"),
                      "visual": v})
    if sum(1 for s in sails if s["type"] == "main") != 1:
        raise ClassFileError("$.sails needs exactly one sail of type main")
    c["sails"] = sails
    c["crew"] = {"count": int(_req(crew, "count", "$.crew")), "weight": crew_w}
    if c["deck"]["steering"] is None:
        c["deck"]["steering"] = "wheel" if L >= 11.0 else "tiller"
    wh = c["deck"]["wheel"]
    for k in ("diameter", "hub_height", "spacing"):
        v = wh.get(k)
        if v is not None and (isinstance(v, bool) or not isinstance(v, (int, float)) or not v > 0):
            raise ClassFileError(f"$.visual.deck.wheel.{k} must be a number > 0 m (got {v})")
    if not isinstance(wh.get("well", False), bool):
        raise ClassFileError("$.visual.deck.wheel.well must be true or false")
    g = c["deck"]["grinders"]
    if isinstance(g, bool) or not isinstance(g, int) or not 0 <= g <= 4:
        raise ClassFileError(f"$.visual.deck.grinders must be an integer 0 to 4 (got {g})")
    if c["deck"]["halyard_leads"] not in ("painted", "modelled"):
        raise ClassFileError("$.visual.deck.halyard_leads must be \"painted\" or \"modelled\"")
    if not isinstance(wh.get("twin", False), bool):
        raise ClassFileError("$.visual.deck.wheel.twin must be true or false")
    return c
