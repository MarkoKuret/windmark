"""Preview images of a generated catamaran, rendered headless from the exported GLB files (previews.py for the
monohulls). Heeled views lift the hull as the free-floating boat does: the windward hull flies, the leeward hull
floats at about its waterline."""
import os

import numpy as np

from . import lines
from .previews import heel_matrix
from .render import Renderer, orbit


def _rise(boat, deg):
    """How far the heeled boat rises at its centreline (m): the leeward hull sinks a little deeper than upright,
    carrying the whole weight on its own."""
    a = np.radians(deg)
    return boat.c * np.sin(a) - 0.05 * min(1.0, deg / 6.0)


def render_all(boat, out_dir, preview_dir, size=(1600, 1000), log=print):
    os.makedirs(preview_dir, exist_ok=True)
    cid = boat.cls["id"]
    L = boat.hull.L
    top = boat.rig.z_top
    ox = boat.origin_x()
    c = boat.c
    d = boat.deck
    glb = os.path.join(out_dir, f"{cid}.glb")
    files = []
    r = Renderer(*size)
    r.panels = [pn["uv1"] for pn in boat.livery_panels() if pn["id"] == "number"]
    bat = tuple("sail_" + sid for sid, s in boat.sails.items() if s.type == "main")

    def shot(name, **kw):
        path = os.path.join(preview_dir, f"{cid}_{name}.png")
        r.render(path, **kw)
        files.append(path)

    # 1. hero: upwind on port tack, the windward (port) hull flying, from the windward bow quarter
    heel = 9.0
    posed = os.path.join(out_dir, f"{cid}_upwind.glb")
    boat.write_posed_glb(posed, "upwind")
    r.load(posed, transform=heel_matrix(heel), battened=bat, offset=[0.0, _rise(boat, heel), 0.0])
    t = np.array([-0.04 * top, 0.42 * top, 0.02 * L])
    shot("upwind", eye=orbit(t, 2.05 * top, 40, 8), target=t, fov=36, livery=True)
    # 1b. the chase camera's view: from astern and to windward, a little above
    t = np.array([0.0, 0.30 * top, 0.15 * L])
    shot("chase", eye=orbit(t, 1.7 * top, 160, 11), target=t, fov=44, livery=True)
    # 2. deck: the flat model from the starboard quarter, sails hidden
    r.load(glb, hide=("sail_",))
    t = np.array([0.0, 0.5, -0.05 * L])
    shot("deck", eye=orbit(t, 1.05 * L, -140, 38), target=t, fov=42)
    # 3. the trampoline from aft at a sitting crew's eye (the "cockpit")
    zc = 0.5 * (d.tx0 + d.tx1) - ox
    t = np.array([0.0, float(d.tramp_z(0.5 * (d.tx0 + d.tx1), 0.0)) + 0.1, zc + 0.6])
    shot("cockpit", eye=orbit(t, 0.62 * L, 180 - 18, 24), target=t, fov=50)
    # 4. mast foot on the front beam, dolphin striker
    zm = boat.rig.x_mast - ox
    t = np.array([0.0, boat.rig.z_step + 0.15, zm])
    shot("mastbase", eye=orbit(t, 0.5 * L, -125, 22), target=t - [0, 0.15, 0], fov=46)
    # 5. bows: dry and low
    t = np.array([0.0, 0.25, L - ox - 0.18 * L])
    shot("bow", eye=orbit(t, 0.75 * L, -28, 14), target=t, fov=44, water=False, ground=True)
    # 6. from astern: transoms, rudders, the tiller bar
    t = np.array([0.0, 0.35, -ox + 0.1 * L])
    shot("astern", eye=orbit(t, 0.75 * L, 180 + 20, 16), target=t, fov=44, water=False, ground=True)
    # 7. profile: the model as exported (flat main and jib), dry, from starboard
    r.load(glb, hide=tuple(f"sail_{sid}" for sid, s in boat.sails.items() if s.type not in ("main", "jib", "genoa")),
           battened=bat)
    t = np.array([0.0, 0.42 * top - 0.3 * boat.app.draft, 0.1 * L])
    shot("profile", eye=orbit(t, 2.2 * top, -90, 3), target=t, fov=33, water=False, ground=True)
    # 8. downwind with the gennaker, a little heel, from the leeward quarter
    kinds = {s.type for s in boat.sails.values()}
    pose = "downwind" if kinds & {"spinnaker_asym", "spinnaker_sym"} else ("reaching" if "code_zero" in kinds else None)
    if pose:
        posed = os.path.join(out_dir, f"{cid}_{pose}.glb")
        boat.write_posed_glb(posed, pose)
        hd = 4.0
        r.load(posed, transform=heel_matrix(hd), battened=bat, offset=[0.0, _rise(boat, hd), 0.0])
        t = np.array([-0.1 * top, 0.42 * top, 0.15 * L])
        shot(pose, eye=orbit(t, 2.0 * top, -128, 7), target=t, fov=38, livery=True)
    # 9. uv check on the flat model
    r.load(glb, hide=("sail_",))
    t = np.array([0.0, 0.2, 0.0])
    shot("uv", eye=orbit(t, 1.2 * L, -38, 26), target=t, fov=40, uv_check=True, water=False, ground=True)
    # 10. lines plan of one hull
    path = os.path.join(preview_dir, f"{cid}_lines.png")
    lines.draw(boat.hull, {"draft": boat.app.draft, "profiles": boat.app.profiles()}, path,
               f"{boat.cls['name']}: lines of one hull (profile with buttocks, half-breadths with waterlines, body plan)")
    files.append(path)
    log(f"  previews: {', '.join(os.path.basename(f) for f in files)} ({r.tri_count} triangles in the last view)")
    return files
