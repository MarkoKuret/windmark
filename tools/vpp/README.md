# Windmark VPP

Velocity prediction program: turns a boat-class file (`windmark.boatclass/1`, `docs/specs/data_format.md` §3)
into the performance file the simulation core loads (`windmark.perf/1`, §4): speed, heel, acceleration, trim and
optimal sail angle tables per sail configuration, plus the `dynamics` and per-sail blocks. The core is table
driven (`docs/specs/boat.md`, `sails.md`); this tool is where the physics lives.

It is a classic, simple VPP: sail force coefficients against the apparent wind, a published hull resistance
regression, induced drag from the keel and rudder, heel from the righting moment of the lofted hull, and a
surge/roll force and moment equilibrium solved for speed and heel with the depowering optimised. It runs in
15 to 60 s per class on a laptop, fully vectorised in NumPy.

## Running

```
cd tools/vpp
uv venv .venv && uv pip install --python .venv/bin/python -e ".[test]"     # or: pip install -e ".[test]"
.venv/bin/python -m windmark_vpp ../../data/classes/wm7.boat.json -o wm7.perf.json --plots plots/
.venv/bin/python -m pytest
```

Options: `-o FILE` (one class) or `-o DIR` (several classes, `<id>.perf.json` each); `--plots DIR` writes four
PNGs per class; `--physics FILE_OR_DIR` copies the boat generator's `perf_inputs` (collision outline, hull
points, wind-shadow geometry, heel rise and trim) from `<id>.physics.json`; `--thin-ship` uses the thin-ship wave resistance for a
monohull too (for comparison). Every run validates its output against the table rules of `data_format.md` §5
and prints the assumptions it made.

Dependencies: Python 3.9+, NumPy, SciPy, Matplotlib (plots), pytest (tests).

## Files

| Path | Role |
| --- | --- |
| `windmark_vpp/boatclass.py` | class-file reader: fields, defaults, validation, derived masses and heights |
| `windmark_vpp/geometry.py` | lofted canoe bodies and large-angle hydrostatics (righting moment at any heel) |
| `windmark_vpp/hydro.py` | hull, appendage, heel and induced resistance; thin-ship wave resistance |
| `windmark_vpp/sails.py` | sail coefficients against angle of attack, best-trim envelopes |
| `windmark_vpp/solver.py` | rig forces, apparent wind, the vectorised speed/heel equilibrium |
| `windmark_vpp/perf.py` | performance-file generation, `dynamics` block, validation |
| `windmark_vpp/plots.py` | polar, per-config, sail crossover, heel and trim plots |
| `analysis/` | ORC comparisons: `orc_reference.py` runs the VPP on `reference/*.boat.json` (models of the J/70, Melges 24 and Farr 40) and the game classes against their ORC certificates; `downwind_*.py`, `fit_code0.py`; the reports `downwind_2026-10.md`, `lightair_2026-11.md` |
| `boats/*.boat.json` | example classes (original designs): `dart7` sportsboat, `coastal40` offshore racer, `cup22` grand-prix monohull, `tri18` ocean trimaran |
| `../../data/perf/` | generated performance files and plots of the game classes in `data/classes` (built with the boat generator's physics sidecar) |
| `tests/` | unit and integration tests |

## Input: class file

All fields of `data_format.md` §3 are read as specified there. How the VPP uses some of them:

- `hull.displacement` + `crew.weight` is the sailing mass; the canoe body displaces it less the volume of the
  fin, bulb and rudder. `section_shape.midship_coefficient` is a hint: the canoe body is lofted to hit the
  displaced volume and `prismatic` exactly, and Cm follows (a note is printed when the hint differs).
- `lcb_x` (default 53.5 % of LWL aft of the forward end), `boom_height` (default
  `mast_height − P − 0.25 (loa/12)^0.6`) and the mast section size (`0.0105 mast_height + 0.02`) are the same
  defaults the boat generator uses.
- `hull_mass_z` (VCG) and `rig.rig_mass` are estimated when absent: bulb and fin at their depths, rig at 0.45
  of the mast height, the rest of the boat at a quarter of the freeboard.
- `crew.hiking_arm` [0.45 `beam_max`]: the crew hikes as the heel asks, from a quarter of the arm upright to the
  full arm at 14° heel, so a light-air boat still heels a little.
- `handling` (`data_format.md` §3.7.1): the five feel multipliers (`accel`, `decel`, `turn_rate`, `heel`,
  `tack_time`, default 1.0) are applied to the physical tables as the file is written (`perf.apply_handling`) and
  recorded in the performance file's `handling` block; they never change a speed table. Any other key overrides
  that `dynamics` value as given. `sails[].handling` overrides the sail's handling block.
- The main's sheet angles: its chord at the centre of effort stays within 0 to `sheet_max` in the equilibrium;
  the performance file's `sheet_min` for the main is −3° (`boatclass.MAIN_WINDWARD`: the traveller carries the
  boom to windward). With a front sail F set, the main's `optimal_angle` is its slot trim (`sails.md` §5.1,
  `Generator._main_in_slot`): the main's best angle, from its sail model without sheeting limits, for a wind
  from F's best angle instead of the free stream's effective angle (the flow leaving F's leech), fading back to
  the free stream from 110° to 180° for a jib, genoa or symmetric spinnaker. With a kite or code zero set it is
  at least `MAIN_KITE_FLOOR` (10°, the backwind floor). The equilibrium keeps the main at
  its own best angle, so the polars do not change; with a front sail up only its trim drives the core's speed.
  (The class key `kite_sheet_in`, a fixed offset for the kite configs, is gone: a class file with it is an error.)
- Multihulls (`hull.type`, `hull.floats`, `hull.hull_spacing`, `boards`, `rudder.count`) and the `vpp` block
  (`max_heel`, `max_heel_kite`) are specified in `data_format.md` §3.9 and §3.10, with their units and defaults. The float
  bodies are extra polygons of the same hydrostatics; the boards are read like a keel fin without a bulb. A
  catamaran's hulls take their sheer beam from `hull.hull_beam` (`hull.beam_max` is the overall beam).

## Output: performance file

`windmark.perf/1` exactly as `data_format.md` §4 and §5 define it: header with the class hash and the
`handling` multipliers used, `dynamics`, `sails`, one entry per config (main alone, main + each front sail) with
`polar`, `heel`, `accel`, `accel_rest`, `trim_speed`, `trim_heel`, `weather_helm`, `fall_off`, `flog_drag`,
`drift`, `drift_flog` (and `leeway` with `full_leeway` on), `optimal_angle`, and `start`. Axes follow the spec's recommendation: TWS 0 to 20.6 m/s (40 kn), TWA 0°, 7°, the
no-go edge twice, then 2° steps to 60° and 5° steps to 180°; AWA every 5°; trim error −60° to +2° fine, then
every 5° to 130°, 150° and 180°; apparent wind speed 0 to 40 m/s (fine below 10 m/s).

What each table holds:

- `polar`: equilibrium speed at the best depowering and trim. Below the no-go edge (1.5° below the first TWA
  where the config makes way at 8 kn or more) the steady sternway the windage drives, capped at 0.15 TWS, with
  the spec's step to +0.1 m/s at the edge. Above the edge the polar is never 0: see "Broached speed".
- `heel`: equilibrium heel. `accel_k` (1/s, WM-244): the slope of the net force (drive − resistance, heel in
  equilibrium) over the mass plus added mass at the polar speed, from 97 % to 100 % of it: the exponential tail of the
  build-up near the target. `accel`: the ramp of the core's law `min(accel, accel_k·(V − v))` that, with that tail,
  reproduces the time to build speed from 50 % to 90 % of the polar (the speeds a boat rebuilds through after a tack
  or a gybe), integrating (drive − resistance)/(mass + added mass) with the heel in equilibrium at each speed
  (8-point Gauss-Legendre), solved by bisection; where the tail alone is slower than that time the tail's slope is
  raised to match. Floor 0.005 m/s²; `accel_k` 10/s (no tail) in the no-go, broached and windless cells.
- `accel_rest`: the acceleration from rest: the drive of the trimmed sail plan in the true wind (with the heel it
  raises) over mass plus added mass; the hull has no resistance ahead at rest (the keel's side force is taken by
  the boat sliding to leeward until it has way on). The core blends from it to `accel` below half the target
  speed. Same no-go, broached and floor rules as `accel`.
- `trim_speed`: equilibrium speed with every sail of the config sheeted `eps` away from its optimum (the single
  manual sheet of `sails.md` §5.2), clamped to the sheet limits and the wind line, relative to the trimmed speed;
  `trim_heel`: the roll equilibrium of the same mistrimmed sails at the trimmed boat's speed and apparent wind,
  relative to the trimmed heel there (the core looks it up at the boat's own apparent wind, so an over-sheeted
  boat heels by what its stalled sails push at the speed it makes; sails sheeted in past the stall keep their stall
  normal force, `solver.over_sheeted`); both resampled from TWA onto AWA per TWS row. With the driving sail (the front sail,
  else the main) on the wind line the flogging sails give no drive: from the `eps` point at or below the smallest
  wind-line error `AWA − m_opt` of the neighbouring (TWS, AWA) points `trim_heel` is 0 and `trim_speed` holds the
  let-fly share (see "Luffing and let-fly"), which is exactly 0 up to 90° AWA, so the core's interpolated lookup
  at the wind line is 0 there.
- `weather_helm`: the helm balance, from the yaw moment of the sail plan (see "Helm balance").
- `flog_drag`: the brake of the sails flogging on free sheets (see "Luffing and let-fly").
- `fall_off`: turning away from the wind with no way on (`boat.md` §7.4), the same for every config: the
  reference rate of the owning spec by waterline length (S 8°/s, L 5°/s) from 20° to 60° TWA, fading out by
  90° (a stopped boat lies beam on), none below 10° (a boat right head to wind stays in irons); full in sternway
  and at rest, fading as `1 − (v/v_f)²` to 0 at `v_f = 0.05 sqrt(g LWL)` ahead (Froude number 0.05: the keel
  holds the heading; light-air sailing speeds are above it).
- `drift`, `drift_flog`: the sideways drift of the boat at rest (see "Sideways drift").
- `optimal_angle`: best sheet angle of each sail against AWA (resampled the same way).

### Luffing and let-fly

A sail on the wind line with its sheet in (a tack, a luff head to wind, in irons) lies in the wind and shivers:
drag coefficient `CD_luff` 0.06 on its area, part of the windage `decel_windage` and the sternway drift use. Let fly
(or eased on a free sheet) it flogs: the cloth, the clew and the sheets whip in the wind like a heavy flag, with a
drag an order of magnitude above a taut cloth's (flag drag grows with the cloth's weight and the flutter; Hoerner
1965, flags). Windmark takes `CD_flog` 0.30 on the sail area, an estimate at the heavy end of flag drag, not a
measurement. Two tables carry it:

- `flog_drag` (per config): the extra drag of the config's sails flogging over luffing, along the heading, per
  apparent wind speed and angle, `0.5 ρ aws² (CD_flog − CD_luff) A_sails cos(awa) / (m + m_a)`, 0 from 90° AWA.
  The core's apparent wind is at the 10 m reference height, so the wind profile factor at the centre of effort is
  applied. The core brakes with it in proportion to the drive the trim has lost, only with free sheets.
- the let-fly share of `trim_speed`: abaft the beam the windage of hull and rig and the flogging sails push the
  boat along. The steady let-fly speed is where that push equals the upright hull's resistance (a bisection,
  `Solver.let_fly_speed`), 0 where the apparent wind is forward of the beam; the share is that speed over the
  polar, resampled per TWS row with the apparent wind angle at the let-fly speed as the abscissa (so the core,
  looking up at its own apparent wind, finds the let-fly speed when it sails at it). Let fly holds every sail at
  its fully eased angle (`sails.md` §5.3), so only a sail whose `sheet_max` lies abaft the beam can reach the
  wind line there; the shipped sails (at most 74°) never do, and running they take the regular trim value of the
  fully eased sail instead.

Results at 10 kn close-hauled, let fly (the drive gone in the first tick): wm7 under 1 kn in 7.9 s (14.7 s with
the hull alone), wm12 in 15.3 s (29.7 s): the heavier boat has about half the sail area per tonne and carries its
way twice as long. Running in 10 kn (150° TWA), let fly costs nothing: the fully eased sheet is the optimum there.

### Sideways drift

A boat with no way on is pushed sideways by its windage until the cross-flow drag of its underwater body balances
the push (`boat.md` §6.4). The VPP writes that steady drift per config on (TWS, TWA every 5°), for the boat at rest:

- the push: the cross-wind component of `Rig.windage_force` (hull topsides, mast, and the config's sails on the
  wind line: `CD_luff` for `drift`, `CD_flog` for `drift_flog`) at the apparent wind the drifting boat feels (the
  true wind at the rig's centre of effort less the drift), so it is 0 head to wind and dead downwind;
- the drag: `c·drift²` with `c = ½ ρ (1.2 (A_keel + A_rudder) + 0.7 (0.7 LWL Tc + A_bulb))`: the fins as plates
  normal to the flow, the canoe body (its lateral profile taken as 0.7 LWL × Tc) and the bulb as blunt bodies
  (Hoerner 1965, cross-flow drag); a catamaran counts two canoe bodies;
- the balance by bisection.

Two `dynamics` values go with it: `drift_grip = 4c/k`, with `k = ½ ρ (A_keel + A_rudder) · 2π AR/(AR + 2)` the lift
slope of keel and rudder against leeway (the same lift line as the leeway diagnostic, upright), so the grip speed
`drift_grip · drift` is where the keel's lift slope `k·v` reaches twice the cross-flow drag's `2c·drift`; and
`drift_length = m_sway / c`, the sway mass (boat plus the added mass of the fins, `ρ π c²/4` per metre of span,
and of the canoe body, `ρ π Tc²/2` per metre over 0.7 LWL) over `c`, which sets how fast the drift builds.
`full_leeway` is written false; a class file can set it in `handling` (`data_format.md` §3.7.1), and then every
config also gets a `leeway` table (the leeway diagnostic on the polar's axes, 0 in the no-go zone). No `handling`
multiplier touches the drift.

| class | `drift_grip` | `drift_length` | drift beam on, jib config, luffing (flogging), kn, at 6 / 10 / 16 / 22 kn TWS |
| --- | --- | --- | --- |
| wm7 | 1.87 | 1.74 m | 0.35 / 0.58 / 0.93 / 1.28 (0.48 / 0.81 / 1.29 / 1.78) |
| wm12 | 1.95 | 2.98 m | 0.37 / 0.61 / 0.98 / 1.34 (0.51 / 0.85 / 1.36 / 1.87) |

### Helm balance

`weather_helm` is the yaw moment of the sail plan about the centre of lateral resistance (CLR), as a turn rate:

- moment `N = F_x (z_ce sin φ + y_ce) − F_h (x_ce − x_clr)`: the drive `F_x` at the centre of effort, carried out
  to leeward by the heel (`z_ce sin φ`) and by the sheet angles (`y_ce`: each sail's centre of effort swung about
  its luff, the mast, the forestay or the tack, by its optimal sheet angle), luffs the boat; the side force `F_h`
  at a centre of effort ahead of the CLR bears it away. Forces, heel and sheet angles are those of the polar.
- `x_clr`: the class's balance point, where the start config's moment vanishes close-hauled at its VMG angle in
  12 kn (`WH_BALANCE_TWS`), as a racing boat is designed and its rig raked to sail straight upwind with the helm
  centred. One point for every config (the lateral plane does not change with the sails): the main alone has
  weather helm, a kite far forward on its sprit pulls the bow off close reaching, and heel and drive give weather
  helm broad reaching in a breeze (the broach).
- the helm that holds it on a straight course, `h_e = N / (0.5 ρ_w v² A_r n_r C_Lα δ_max (x_clr − x_rudder))` (the
  rudder's yaw moment per unit helm in its linear range; the boat is not turning, so the whole rudder angle
  reaches the blade), held to ±3; the rate is the turn rate that helm gives on the radius law, `v / R(h_e)`, and
  beyond full helm `v h_e / R_full`, so a boat the rudder cannot hold broaches. It is also the rate at which the
  boat turns with the helm centred: in a helm turn the blade loses the share `1 − s` of its angle to the turn's
  cross-flow, and in a free turn at the same rate the centred blade meets that cross-flow and damps it, so the
  moment `N` meets the same yaw damping as the helm turn of `h_e`. Holding a course against it therefore takes
  `h_e` and pays that helm's rudder drag.
- broached cells from 45° TWA where the heel is what failed (`heel_limited`) are overpowered: the boat lies over
  at its heel limit and rounds up at the full-helm turn rate of its broached speed, `v_b / R_full` (a full helm at
  speed can still catch it). The other broached cells (pinching in a strong breeze) take the value of the last
  wind the config holds at that angle; no-go and no-wind cells are 0.

wm7 jib: within ±0.1°/s at the balance point, −0.7°/s at the VMG angle in 6 kn, +1.2 to +1.3°/s from 60 to 110° in
10 kn (a helm of about 0.02, under a degree of rudder), +4.4°/s at 90° in 14 kn and +4.6°/s at 110° in 17 kn
(pressed near its heel limit, a helm of about 0.05). Kite: −5 to −6°/s from 50 to 80° in 10 kn (the wrong sail
there), +3 to +4°/s broad reaching in 17 kn, +5°/s at 130° in 22 kn; overpowered (from 50° in 14 kn, reaching
from about 20 kn) it broaches at +10 to +20°/s. Before the straight-course helm and the linear-range radius law
(below) the same cells read +15°/s (jib, 100° in 16 kn) and −9 to −17°/s (kite close reaching).

### Broached speed

Some cells above the no-go edge have no equilibrium: no depowering keeps the config within the heel limit (a
spinnaker close reaching in a gale), or the boat cannot make way at that angle at all (pinching in a strong
breeze, where the keel stalls before the boat has speed). A real boat there broaches or wallows: it lies over,
sails flogging or stalled, and crawls. The polar holds a low **broached speed** instead of 0, so the core slows
the boat towards it rather than stopping it:

- speed: 0.4 × the speed the config makes at the same TWA in the strongest wind it still holds there (the last
  sailing TWS row below), at least 0.1 m/s (the value at the no-go edge);
- heel: the heel limit (`vpp.max_heel`, under a kite `vpp.max_heel_kite`, or the heel of the maximum righting
  moment when lower) where it was the heel that failed, else the heel of that last sailing row;
- acceleration: that of the last sailing row, so the boat settles to its broached speed about as quickly as it
  sailed there.

The step down where a config stops holding is deliberate: it is the cost of carrying the wrong sail. Broached
cells are marked in the config's `vpp.broached` table (1 = broached) and are left out of the trim and sheet-angle
tables, the VMG optima and the `dynamics` fits.

`dynamics` values derived from the design:

| key | how |
| --- | --- |
| `turn_radius_full` | `0.35 LWL sqrt((A_keel + A_rudder)/A_rudder)` (lateral-plane balance; matches the spec's references) |
| `turn_radius_offset` | `−(1 − h_s) turn_radius_full`: the turn rate grows with the helm until the rudder stalls at `h_s`, where half the rudder angle (the rest is the flow curving round the stern and the drift the turn needs) reaches the stall of the blade's lift line, `h_s = 1.1 / (0.5 · 2π AR/(AR + 2) · rudder_max)`, held in [0.6, 1]; the law then has the slope of the linear-then-stalled rudder at small helm, `R(h) → h_s R_full / h`, where the boat is steered and held against its helm balance (half helm gives 58 %, `h_s` about 80 % of the full-helm rate; wm7, wm12: `h_s` 0.72, 0.69) |
| `coast_decel` | the upright hull's resistance over the mass plus added mass at each speed (0 to 20 m/s), less its value at rest, non-decreasing: the core's coast law above the target (`boat.md` §5.8). The linear `decel_linear` below stays in the file for the AI's and the rules' coasting predictions |
| `decel_windage_sq` | the windage of `decel_windage` as the square law it is: per (m/s)² of apparent wind, the same force at `WINDAGE_AWS_REF`; the core charges it instead of the secant (`boat.md` §5.8, WM-244) |
| `decel_linear` | the rate for which `dv/dt = −(k v + decel_const)` coasts from the close-hauled VMG speed to half of it in the time the upright hull does with the drive gone, `dv/dt = −(R(v)/(m + m_a) + decel_const)`; median over 6 to 16 kn TWS (a tack, a luff, let-fly) |
| `decel_const` | the hull at 1 m/s (a crawl), over the mass plus added mass |
| `decel_windage` | windage of hull, mast and the start config's sails luffing on their sheets head to wind per m/s of apparent wind: the square law's secant through `WINDAGE_AWS_REF` 3.4 m/s, with the wind profile factor at the centre of effort (the core's apparent wind is at 10 m), over the mass plus added mass; the core charges it at its own apparent wind, times `max(cos awa, 0)`, only for the waves' share of the speed and for files without `decel_windage_sq` (`boat.md` §5.8) |
| `heel_speed_factor` | 1 up to `vpp.max_heel`; beyond, the surge equilibrium with the heel held there, relative to the limit |
| `rudder_drag_luff`, `_bear` | rudder lift-line drag with stall beyond the centred blade's own drag (which is in the hull resistance, so in the polar: 0 at helm 0, `boat.md` §4), plus the keel's induced drag carrying the turn's centripetal force at the turn radius of that helm (the radius law with the offset above), over the mass. The blade's incidence is the same share (0.5) of the rudder angle the radius law's offset assumes, so the drag's stall knee is the radius law's stall helm `h_s`; past the stall incidence the flow separates over 5° and the blade's force becomes a normal force of about its maximum lift, whose drag is `cl_max sin α`. The bear-away table is the same evaluated 0.75 m/s slower |
| `heel_max` | heel of the maximum righting moment, at most 65° |
| `heel_freq`, `heel_damping` | roll stiffness (righting-moment slope) over roll inertia (hull, rig, bulb, crew, +20 % added); aerodynamic roll damping of the sail plan |
| `pitch_freq` | waterplane pitch stiffness over pitch inertia (+80 % added) |
| `collision`, `hull_points`, `wind_shadow` geometry | the generator's `perf_inputs` when given, else the reference constructions of `collisions.md` §2.1 and `wind_shadow.md` §2 |
| `heel_rise`, `heel_trim` | the generator's `perf_inputs.heel_attitude` (how the drawn hull floats when heeled, `boat.md` §5.6) when given, else absent (0) |

The rest (`helm_rate`, `yaw_time` (S 0.35 s, L 0.6 s), `pitch_damping`, `heave_time`, `surf_gain`, wobble, wave gains, sail rates, handling
times, slowdowns) use the reference values of the owning specs, interpolated between the sportsboat and
large-monohull archetypes by waterline length. The `vpp` block (ignored by the core) records the notes, VMG
optima, the righting-moment curve, the added-mass coefficient and diagnostic tables (flat, reef, AWA, leeway,
broached).

### Heel and depowering

The heel comes from the roll balance of the equilibrium (below): the side force of the sails at the height of
their heeling force plus 0.45 of the draft, against the righting moment of the lofted hull at that heel (boat
weight at its VCG against the heeled buoyancy) and of the crew on the rail. The crew sit at
`crew.hiking_arm` (0.45 `beam_max`, about 0.9 of the half-beam: the rail position of the ORC VPP's crew model,
2023 eq. 4.30, whose helm and trimmer sit at 0.7 of the half-beam), hiking from a quarter of the arm upright to
the whole arm by 14°. The optimiser then depowers (flat, reef) to the fastest heel; nothing aims at a target
heel. Three things keep that heel where crews sail:

- the heel itself costs speed: the rig sees only the wind normal to the heeled mast (Kerwin), the keel's
  residuary resistance grows with heel and the effective draft shrinks (Keuning and Sonnenberg), and past deck
  edge immersion the hull drag grows fast (the ORC VPP's rail-under drag does the same from 30°);
- flattening lowers the heeling arm (the twist function above), so a crew depowers with less loss of drive than
  a lift cut alone would give. Without it (before 2026-10) the optimiser carried wm12 at 21 to 22° from 12 kn;
- under a spinnaker or gennaker the heel is held within `vpp.max_heel_kite` [21.5°]: beyond about
  that the rudder nears the surface and the boat broaches, and crews ease the main and the kite to stay below it.
  The ORC VPP has held spinnaker heel to about 21.5° since 2014 (2023 documentation §5.2.3), which also moves the
  crossover from kite to jib to where it is seen on the water. A spinnaker has no flattening controls (backstay,
  outhaul, traveller), so in a spinnaker config the flat goes no lower than the ORC VPP's minimum of 0.42; a kite that
  still heels the boat beyond the limit is overpowered and broached ("Broached speed"). wm7 and wm12 broach an
  asymmetric kite at 110° TWA from 12 m/s (23 kn), and hold it at 135° to 16 m/s. A code zero is a flying headsail (ORC
  measures it apart from the spinnakers), sheeted flat and set low: it sails to `vpp.max_heel` like a jib. It allows
  very little depowering: with a code zero set the reef goes no lower than 0.91 (`solver.FLYING_HEADSAIL_REEF_MIN`,
  the ORC VPP's value, 2023 documentation §5.2.5), and the code zero itself is never reefed.

Reference heel figures (racing practice and design data; the shipped classes are checked against them):

| boat | upwind heel | source |
| --- | --- | --- |
| J/70 (7 m sportsboat) | about 10° is fast; 14 to 17° target in 17 to 22 kn, a "cliff" past 20° | Quantum J/70 tuning guide; North Sails, "J/70 upwind tips for big breeze and chop" |
| J/111 (11 m) | 10° to 8 kn, 10 to 15° in 9 to 13 kn, 18 to 22° in 14 to 25 kn (18 flat water, 22 in waves) | W. Cross (Quantum), "Three modes of upwind sailing", Sailing Scuttlebutt 2021-09-22 |
| J/121 (12 m) | 12 to 15° "magic"; water ballast filled from 18 to 20°, about 15 kn fully crewed | North Sails J/121 notes |
| ClubSwan 50 (15 m) | hull optimum about 22° upwind; 15 to 22° reaching | Doyle Sails, ClubSwan 50 one-design notes |
| any, under spinnaker | held to about 21.5° | ORC VPP Documentation 2023 §5.2.3 |

Righting moment at 1° (boat in sailing trim, no crew; kg·m) from ORC one-design certificates (2019): Farr 40
171.6 (4,967 kg, beam 3.96 m, default crew 777 kg), J/122E 185.8 (6,902 kg), X-41 195.2 (6,802 kg), J/70 21.6
(811 kg), Melges 24 25.3 (821 kg). The VPP gives wm12 206 (5,000 kg, beam 3.75 m, crew 680 kg) and wm7 24.5
(900 kg, crew 340 kg), in line with them.

Equilibrium heel of the shipped classes (jib config at 42° TWA; kite config at 110° and 135°; TWS in m/s):

| class | 4 | 6 | 8 | 10 | 12 | kite 110°, 4 / 8 | kite 135°, 4 / 8 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| wm7 | 12.1° | 14.9° | 16.2° | 18.5° | 17.6° | 10.4° / 20.0° | 2.4° / 10.4° |
| wm12 | 12.7° | 18.5° | 20.4° | 22.2° | 21.1° | 12.1° / 20.5° | 3.5° / 10.5° |

## Model

### Geometry and hydrostatics
Each canoe body is lofted from its class parameters: waterline half-breadth and keel-line depth follow power
laws from the maximum section to the ends (forefoot and transom from `rocker`, aft waterline beam from
`transom_width`), sections are superellipses whose area coefficient is the midship coefficient, topsides flare
straight to the sheer (three freeboards). The fore-and-aft exponent is solved for the prismatic coefficient and
the maximum-section station for the LCB. Heeled hydrostatics clip every section polygon at the waterline and
integrate area and moments with Green's theorem (level trim), vectorised over heel; the sinkage is solved for
the displaced volume. Multihull floats are extra polygons, so the same code gives the righting moment of a
trimaran lifting its main hull. Appendage buoyancy sits at its centroid and rolls with the boat.

### Hydrodynamics
- Friction, as the ORC VPP charges it (2023 documentation §6.1; since 2026-11, WM-223). Monohull canoe body: the
  Hughes line `0.066 / (log10 Re − 2.03)²` with the Reynolds number on 0.85 LWL and a form factor of 1.05
  (`hydro.cf_hull`), on the heeled lofted wetted area. Fin, rudder and bulb: ORC's section line (eq. 6.3, a fit
  through foils with a laminar run: a fifth under the turbulent ITTC-57 line at Re 10⁶, a tenth at 10⁷;
  `hydro.cf_foil`) on the mean chord, with the form factors `1 + 1.75 t/c + 30 (t/c)^4` (t/c capped at 0.18) and,
  for the bulb, ORC's eq. 6.6. Until then the canoe body took ITTC-57 on 0.7 LWL with no form factor (the Delft
  convention) and the appendages ITTC-57 with Hoerner's form factors, 10 to 20 % more friction; "Calibration
  against ORC" has the reason for the change. A multihull's bodies keep ITTC-57 with a slender-body form factor.
- Residuary, monohull: the Delft Systematic Yacht Hull Series bare-hull regression of Keuning and Katgert (2008),
  Fn 0.15 to 0.75, made monotone and fading as Fn⁴ below the range:
  `Rr / (ρ g ∇) = a0 + (a1 LCBfpp/LWL + a2 Cp + a3 ∇^(2/3)/Aw + a4 BWL/LWL + a5 LCBfpp/LCFfpp + a6 BWL/Tc + a7 Cm) ∇^(1/3)/LWL`.
  The constant `a0` is added as published, not scaled by `∇^(1/3)/LWL` with the other terms. Until 2026-11 the VPP
  scaled it too (a transcription error): `a0` is negative from Fn 0.15 to 0.6, so the residuary was too high by
  `0.84 |a0|` of the weight, a fifth to a quarter at Fn 0.3 to 0.4 and a third at Fn 0.5. That was the light-air
  deficit against ORC (WM-139, "Calibration against ORC"), and the planing stretch below had been fitted on top of
  it.
- Sailing length. The bow and stern waves lengthen the waterline into the overhangs as the speed builds, so a
  hull with long ends makes its waves as a longer boat (the ORC VPP's sunk lengths, 2023 documentation §6.3.1; the
  rule every metre-class and classic design was drawn to). The regression is read at the Froude number of the
  sailing length `LWL + 0.5 (LOA − LWL) u`, with `u` rising smoothly from 0 at Fn 0.15 to 1 at Fn 0.40
  (`hydro.OVERHANG_GAIN`, `OVERHANG_FN`, `sailing_length_ratio`; the Froude numbers on the static LWL). Half the
  overhangs was fitted on the Etchells and 12 Metre models (below, "Calibration against ORC": 6 to 8 % slow from
  10 kn without it, within 2 % with it); a plumb-ended hull (LOA near LWL) gets next to nothing.
- Planing. The Delft models were towed at fixed displacement; a hull light for its length is lifted by its bottom
  and lengthened by its own bow and stern waves as it speeds up (the ORC VPP models the second with a
  speed-dependent dynamic length, 2023 documentation §6.3.1), so it meets its wave hump later and more gently. A
  hull that can plane takes the regression at the effective Froude number
  `Fn_e = 0.38 + 0.7 (Fn − 0.38)` beyond Fn 0.38 (`hydro.HUMP_FN0`, `HUMP_STRETCH`; the curve as is below), and
  holds it where it levels off (`Fn_e` 0.7 for the shipped classes, a real Fn of 0.83). The stretch was fitted to
  ORC velocity predictions of real boats (below, "Calibration against ORC": 0.4 on the residuary with the `a0`
  error, 0.7 since 2026-11 on the corrected one, fitted on models of the reference boats); its start was set where close-hauled
  speeds end (wm7 beats at Fn 0.34 to 0.37), so the upwind polars, which the owner tuned, keep the towed curve
  (an earlier start, Fn 0.35, widened wm7's best beating angle in 16 to 20 kn from 40 to 45° with a faster,
  lower beat).
  - How much of the stretch a hull gets, its planing ability, is gated on its weight for its length, the
    displacement-length ratio `DLR = (displacement / 1016 kg) / (LWL / 30.48 m)³` on `hull.displacement`
    (without crew, the usual convention): 1 up to DLR 100, 0 from DLR 200, smooth in between (wm7: 82, ability 1;
    wm12: 108, ability 0.98; the residuary coefficient is `(1 − a)` of the towed curve plus `a` of the stretched
    one). Froude-similar hulls of DLR 80 to 120 (wm7, wm12, J/70, Melges 24, Farr 40) are treated alike, as ORC
    does; the gate's far end was set so that wm12 made 40 % heavier (DLR 150, ability 0.5) keeps the same
    offset to the ORC J/122 in a breeze as in light air.
  - A hull that cannot plane keeps climbing its wave wall from the point where the monotone regression levels
    off, with the regression's log slope just before it (bounded to 2 to 6) scaled by `1 − a`, so it never gets
    over the hump however hard it is driven.
  - The total upright resistance (canoe body, appendages) is made to grow at least in proportion to the speed:
    where a levelling curve would make it flatter, the residuary part ahead of it is lowered to the largest
    curve that does. The drive of a reaching rig grows with the boat's speed, so a flatter resistance curve has
    two speed roots and the polar would jump where the lower one disappears; with this rule a planing boat's speed
    climbs steeply but continuously with the wind (at most 1.5 kn of boat speed per knot of wind under a kite and
    3 under the jib on a reach, `tests/test_planing.py`).
- Keel residuary and its heel increment: Keuning and Sonnenberg (1998), on the fin volume (the Delft keel series
  were fins; a deep bulb is charged through its friction and form drag).
- Induced resistance: `Fh² / (π Te² q)` with the effective draft `Te` of Keuning and Sonnenberg (1998) (heel and
  Froude dependent); beyond a lift coefficient of 1.1 on keel plus rudder a quadratic stall term.
- Deck-edge immersion (Windmark term): residuary resistance grows with the square of the heel beyond the angle
  where the sheer meets the water, so the optimiser never settles at a knock-down.
- Multihull bodies are slender (L/B 10 to 20, outside the Delft series): Michell's thin-ship wave resistance
  (Michell 1898; Tuck 1989), integrated numerically on the lofted body at a range of immersions (a transom is
  closed by a virtual run), with ITTC-57 friction on LWL and a slender-body form factor. The floats' immersion
  and wetted area at each heel come from the hydrostatics.
- Added mass in surge: prolate spheroid of the canoe body and its mirror image (Lamb 1932).

### Aerodynamics
The classic VPPs (Hazen 1980; the ORC VPP) give each sail's lift and parasitic drag against the apparent wind
angle with the trim folded in. The game also needs the trim, so each sail has coefficients against its angle of
attack `α = β_e − δ` (sheet angle `δ` from the centreline, limited by the deck layout): luffing below
`alpha_luff`, attached lift rising as a quarter sine to `cl_max` at `alpha_stall` with profile drag
`cd0 + kp Cl²`, then a blend over `blend` into a stalled plate (normal force saturating at `cn_max`), a twist
drag `kt δ²` for eased sheets, and for front sails a blanketing loss behind the main from 110° to 180°. For each
`β_e` and flattening the best sheet angle maximises the drive coefficient; the envelope of these optima is fitted
to the ORC (2023) per-sail coefficient tables (main and jib "high", symmetric and asymmetric spinnaker, and the
headsail set flying for the code zero; `tests/test_sails.py` re-checks the fit). The code zero is the ORC
headsail set flying of HHW/HLP 62.5 % (Table 5.9, a flat reacher; `analysis/fit_code0.py` fits it): `alpha_luff`
3°, `alpha_stall` 10°, `cl_max` 1.358, `cd0` 0.005, `kp` 0.0059, `cn_max` 0.40, `blend` 50.5°, `kt` 0.351, and
it is blanketed behind the main downwind (`blanket` 0.50) as the gennaker is. Its sheet runs from 18 to 55°: its
luff, tacked on the sprit and unsupported, sags to leeward, so it cannot be sheeted as close as a jib (the ORC
table starts at 27° AWA and its lift falls below 41°; with an 18° stop the fit is as good as with 12°, and the
sail no longer beats the jib close-hauled). The crossover this gives is in `sails.md` §6.

Rig: coefficients summed by area; induced and lift-dependent drag `Cl² (KPP + Aref / (π heff²))`, the efficiency
coefficient of the ORC VPP that its sail coefficient tables are used with (2023 documentation §5.4.3, eqs. 5.41 to
5.46): `KPP` the quadratic parasitic drag of each sail type, area-weighted (main 0.0138, jib, genoa and code zero
0.016, spinnakers 0.0265; `solver.KPP`), and `heff` the effective rig height (`Rig.heff`). Upwind (no spinnaker set)
`heff = eff_span_corr · kheff(AWA) · b`, with `b` the main head above the water (the mean of main and headsail heads
where the headsail goes higher), `eff_span_corr = 1.1 + 0.5 (0.68 + 0.31 frac + 0.075 overlap − 1.1)` (`frac =
I / (P + BAS)`, `overlap` the jib's LP over J; ORC's roach term is left at its reference, a roach of 0.2) and
`kheff` ORC's Figure 5.14 (1.0 at 0°, 1.45 at 20°: the headsail sealed to the deck; 1.03 at 40°, 0.90 at 50°, 0.80
from 80° as the sails are eased; `solver.KHEFF`). Under a spinnaker or gennaker `heff = b`. Until 2026-11 the VPP
used Hazen's (1980) heights with these coefficients (`1.1 mast_height` close-hauled, fading to `1.1 (mast_height −
freeboard)` off the wind, and 0.005 for `KPP`): 20 to 35 % more induced drag close-hauled than ORC charges with the
same sail tables, the larger part of the beat's deficit against ORC (WM-139). ORC's depowering drag multiplier
(`fcdmult`, eq. 5.47) is not used.

Windage under sail, as the ORC VPP charges it (2023 documentation §5.3, Table 5.10; since 2026-11, WM-223;
`Rig.windage`): hull, mast, rigging and crew each have a drag coefficient on a front and a side area, blended as
`Cd (A_front |cos β| + A_side sin β)` (eq. 5.26), and the dynamic head of the apparent wind at their own height.
Hull: 0.816 on `freeboard × beam` and `freeboard × LOA`, at 0.66 of the freeboard. Mast: 0.4 on its front (the
section's width, 0.6 of its chord) and 0.6 on its side, at mid-height. Rigging: 1.2 (wire with the spreaders'
20 %) on `I ×` four stays of diameter `0.0005 I`, at half of `I`. Crew: 1.08 on 0.25 m² from ahead and 0.25 m² each
from abeam, 0.5 m above the deck. The forces go into the surge and roll balance beside the sails' (the drag along
the apparent wind; its heeling moment at the element's height). The hull lies low in the wind profile, so
close-hauled it is charged about 60 % of what the same area costs at the rig's centre of effort. Until then the
windage was Hazen's `1.13 (beam · freeboard + mast height · mast chord)` in the sail plan's dynamic head at every
angle: a fifth more drag close-hauled, the larger part of the beat's remaining deficit. Hazen's figure stays for
the boat with no way on (`Rig.windage_force`: drift, sternway, let fly, `decel_windage`). The main-only config (no front sail at all) loses
the slot: the main's lift is scaled by 0.72 close-hauled, recovering by 110° (calibrated). Behind a drawing front
sail (jib, genoa, code zero or a kite) the main keeps its ORC coefficients, which ORC uses unchanged with a
spinnaker. A kite draws only from about 30 to 40° effective AWA (the ORC spinnaker tables have no lift at 28° and
most of it by 41°); closer to the wind it luffs and gives the main no slot, so under a kite the 0.72 fades out
from 28 to 41° instead (`solver.KITE_SLOT_AWA`), and the kite configs keep their no-go edge near 45° TWA.
The true wind is given at 10 m and scaled to the centre of effort (and to each windage element) with the ORC VPP's
logarithmic profile, roughness length `z0` = 5 mm (2023 documentation eq. 7.1; 0.2 mm until 2026-11: a small boat's
rig now sees 3 to 4 % less wind, a tall one's a little more); the rig sees the apparent
wind component normal to the heeled mast (Kerwin 1978).

Depowering: `flat` (0.1 to 1, scales attached lift) and `reef` (0.55 to 1, area × reef², heights × reef;
main and jib or genoa). Every sail is trimmed to its best angle. Flattening also twists the heads off, which lowers
the height of the heeling force: the twist function of the ORC VPP (2023, eq. 5.49, from wind tunnel tests),
`z_ce × [1 − 0.406 (1 − flat) − 0.902 (1 − flat)(1 − frac)]`, `frac = I / (P + BAS)` (BAS: boom above the
sheer), so a fractional rig depowers more readily than a masthead one. The wind on the sails is still taken at
the untwisted centre of effort (see "Heel and depowering").

### Equilibrium and optimisation
Two degrees of freedom: surge (drive = resistance) and roll (side force × (centre of effort + 0.45 draft) =
righting moment). For each (TWS, TWA, flat, reef) the roll equation is solved for the heel at every probe speed,
so the surge balance is one equation in the speed, solved by a scan up from rest and a bisection, all
combinations at once. The speed is the lowest stable root: a boat that cannot get over a resistance hump stays
below it. The fastest valid combination (heel within `vpp.max_heel`, under a kite within `vpp.max_heel_kite`,
and below the maximum righting moment) wins, ties going to more power. VMG optima are searched on a 0.5° grid around the table
optimum with the neighbouring controls.

## Calibration

The generic model coefficients were checked against reference performance tables of four archetype classes (a
24 m grand-prix monohull, a 14 m offshore racer, a 7 m sportsboat and an 18 m ocean trimaran), running the VPP on
estimated designs of comparable boats and comparing shapes: speed against TWA per TWS, VMG angles, heel and sail
crossovers. The references are game tables, not measurements, so only shapes and systematic trends were used;
no table was copied. Changes it drove, all generic:

- sail envelopes refitted with physical bounds (gentle stall, luffing margin) so trim errors cost speed smoothly,
  and a blanketing term for front sails dead downwind (asymmetric spinnakers no longer run square);
- the keel regressions on the fin volume only;
- the mainsail-alone slot loss (0.72);
- the planing blend on the bottom's dynamic lift share (start 0.3, full 0.9, drag/lift 0.055), and the lowest
  stable speed root;
- later, on owner decisions: planing gated on the displacement-length ratio, the upright resistance growing at
  least with the speed, and speed and heel solved together (the alternating solution could settle on either of
  two states near the heel limit). The comparison was rerun after these; see the calibration report.
- 2026-10, against ORC (below): the planing law (the stretched hump and the wider gate replaced a blend towards a
  drag/lift of 0.055 gated from DLR 100 to 106), the code zero fitted to ORC, and the main's slot loss limited to
  the main-only config.
- 2026-11, against models of the ORC reference boats (below, WM-139): the Delft residuary's `a0` added as
  published, the sail plan's induced drag as the ORC VPP charges it, and the planing stretch refitted (0.4 to 0.7).

Resulting agreement: shape correlation of speed against TWA per TWS 0.71 to 0.97 per config, mean upwind VMG
angle difference 3 to 8°, downwind 7 to 14°, sail crossovers 65 to 88 % in agreement. The remaining
differences (the references are faster upwind and pointing higher, penalise the main alone more, and heel more)
were judged to be properties of the references, not of the physics, and left alone.

### Calibration against ORC

Downwind the model was fitted to ORC velocity predictions (best sail in each cell, flat water) of the nearest real
boats: the 2019 one-design certificates of the Melges 24 and J/70 for wm7 (the Melges 24 has the same sail area
per tonne) and of the Farr 40 for wm12 (its near twin in size, weight and sail area), with the 2026 J/111 and
J/122 certificates as checks (`analysis/downwind_2026-10.md` has the references, scripts and full tables). From
12 to 20 kn TWS, run VMG and 135 to 150°:

| | 12 kn | 16 kn | 20 kn |
| --- | --- | --- | --- |
| wm7 run VMG (Melges 24 / J/70) | 6.07 (5.97 / 5.52) | 7.66 (7.57 / 6.67) | 10.27 (10.64 / 9.13) |
| wm7 150° | 7.00 (6.90 / 6.37) | 8.68 (8.74 / 7.70) | 11.30 (12.29 / 10.55) |
| wm7 135° | 8.06 (7.89 / 7.14) | 10.64 (10.46 / 9.03) | 13.48 (13.33 / 12.62) |
| wm12 run VMG (Farr 40) | 6.83 (7.20) | 8.30 (8.38) | 10.24 (10.21) |
| wm12 150° | 7.89 (8.19) | 9.59 (9.64) | 11.50 (11.79) |
| wm12 135° | 8.99 (9.00) | 11.05 (10.88) | 13.78 (12.42) |

(The figures of the tables as of WM-139; the tables since WM-223, further below, are in
`analysis/classes_2026-11.md`. The 2026-10 fit gave wm7 6.02 / 7.60 / 9.84 run VMG, 6.95 / 8.62 / 10.82 at 150° and
8.05 / 10.45 / 13.32 at 135°, wm12 6.65 / 8.26 / 10.11, 7.68 / 9.53 / 11.36 and 8.98 / 11.10 / 13.47.)
wm7 lies between its two references, within 2 % of the Melges 24 in every cell but 150° in 20 kn (−8 %, above the
J/70). wm12 is within 5 % of the Farr 40 from 12 kn except at 135° in 20 kn (+11 %, where its 20 % larger righting
moment carries the asymmetric kite harder than the Farr 40's symmetric one; the Farr 40 model below is +6 % there).
Before 2026-11, under 12 kn both classes sat 5 to 10 % below ORC (12 to 19 % on the beat).

#### Light air: the VPP on models of the reference boats (2026-11, WM-139)

Comparing the game classes with their nearest real boats mixes model error with design differences, so the VPP
was run on class files of the reference boats themselves (`analysis/reference/`: J/70, Melges 24, Farr 40, from
their published dimensions and the certificates' sail areas, displacement, crew, beam, draft and sailing length
LSM0; the Farr 40 with ORC's sailing displacement, 300 kg above the measured one; lines, appendages and rig heights
estimated) and compared with their 2019 one-design certificates, best sail in each cell
(`analysis/orc_reference.py`; `analysis/lightair_2026-11.md` has the full tables and the variants tried). All
three reproduced the game classes' pattern: 5 to 10 % slow at 6 to 8 kn, 8 to 17 % slow on the beat at every
wind, close to ORC downwind from 12 kn. Two causes, both errors in how published models were used, not in the
physics they describe:

1. **The Delft residuary's constant term** (`a0` scaled with the other terms instead of added; "Hydrodynamics"):
   the residuary was too high from Fn 0.15 to 0.6, by a fifth to a quarter at Fn 0.3 to 0.4 where a boat sails in
   light air and on the beat. With it corrected the planing stretch, which had been fitted on top of the error,
   over-shot downwind in a breeze by 10 to 20 %; refitted on the three reference models (12 to 20 kn, every row)
   it is 0.7 instead of 0.4 (0.6 and 0.8 bracket it: mean bias +1 and −2 %).
2. **The induced drag of the sail plan**: Hazen's effective heights with ORC's sail coefficients ("Aerodynamics"),
   20 to 35 % more induced drag close-hauled than the ORC model the coefficients belong to.

Checked then and not the cause: the crew's hiking law (the crew on the rail from upright: under 1 %). The wind
gradient and the windage were judged not to be causes either (ORC's profile is stronger, its windage coefficients
larger); WM-223 below found that both matter once each element is charged at its own height. Mean of the ten ORC rows (beat VMG, 52° to 150°, run VMG), % off ORC, before / after:

| boat | 6 kn | 8 kn | 10 kn | 12 kn | 14 kn | 16 kn | 20 kn |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Melges 24 model | −5.6 / **−3.1** | −4.5 / **−1.9** | −1.9 / **−0.2** | −0.5 / **0.0** | −0.5 / **−0.3** | +0.1 / **+0.4** | −1.8 / **−1.2** |
| J/70 model | −5.5 / **−3.6** | −5.4 / **−2.9** | −3.1 / **−1.6** | −1.1 / **−0.9** | −1.0 / **−1.5** | −1.5 / **−2.2** | −4.5 / **−4.4** |
| Farr 40 model | −10.3 / **−7.7** | −9.7 / **−6.6** | −6.3 / **−3.8** | −3.6 / **−1.8** | −1.0 / **0.0** | +0.5 / **+1.1** | +2.4 / **+2.4** |
| wm7 (Melges 24) | −6.7 / **−4.1** | −5.7 / **−3.2** | −3.3 / **−1.8** | −2.0 / **−1.6** | −2.0 / **−2.0** | −1.4 / **−1.4** | −3.0 / **−2.5** |
| wm12 (Farr 40) | −9.3 / **−6.3** | −9.4 / **−6.4** | −5.9 / **−4.1** | −3.5 / **−2.3** | −0.7 / **−0.3** | +0.6 / **+0.5** | +2.4 / **+2.4** |

Beat VMG at 6 / 8 kn: Melges 24 model −10 / −12 % before, −4 / −6 % after; J/70 −8 / −9 to −4 / −4; Farr 40 −15 /
−17 to −8 / −10. In light air the Melges 24 and J/70 models are now within 5 % of ORC on average and within 6 % in
every row. The Farr 40 model stays 7 % slow at 6 to 8 kn (5 to 10 % per row), for two recorded reasons:

- ORC's friction is lower than the Delft convention Windmark keeps: the Hughes line with a form factor of 1.05 on
  0.85 L for the canoe body and a transitional line for the appendages (2023 documentation §6.1), 10 to 20 % under
  ITTC-57 on 0.7 LWL at these Reynolds numbers. The Delft residuary was derived as the towed resistance less the
  ITTC-57 friction, so Windmark keeps the line the regression belongs to; ORC's line instead would make the Farr 40
  model 2 % faster in light air (the Melges 24 model 3 %).
- the reference model's own uncertainty: lines, appendages and rig heights of the Farr 40 are estimates (its
  measured displacement instead of ORC's sailing displacement is 0.7 % faster), and a heavier boat at a lower
  Froude number is the most sensitive to them.

(Since WM-223, below, the VPP uses ORC's friction: with seven models instead of three the shortfall was plainly
general, and the certificates are computed with it.)

From 12 kn downwind (the 2026-10 fit) nothing got worse on average: the mean error per wind fell or held for every
boat. Single cells moved by up to 4 %: 90° in 16 to 20 kn 2 to 4 % slower (J/70 model 90° in 20 kn −4 to −8 %),
wm12 135° in 20 kn +8 to +11 %.

#### Seven reference boats: windage, wind profile, friction, sailing length (2026-11, WM-223)

A comparison of every game class with 2026 ORC certificates (the public feed
`data.orc.org/public/WPub.dll?action=DownRMS&CountryId=<ISO>&ext=json`; speed = 3600 / allowance) showed the beat
8 to 14 % slow on every modern class and wm16 6 to 14 % slow at every angle. Four more reference models were built
from certificates (`analysis/reference/`: TP52, Sun Fast 3300, Etchells, a 1938 12 Metre; hull lines, appendages
and rig heights taken from the nearest game class and scaled to the certificate's length, beam, draft,
displacement, crew and sail areas, so they are rougher than the first three). All seven models were slow: the
beat 4 to 14 %, the mean of all rows 1 to 8 %, the classic boats with long overhangs 7 to 10 % from 10 kn. Four
things, each from the ORC documentation, brought them in (`analysis/classes_2026-11.md` has the tables):

1. **Windage per element at its own height** ("Aerodynamics"): the beat +1.5 to +2 % on the larger boats.
2. **ORC's wind profile** (`z0` 5 mm): the rig of a small boat sees less wind than before, a tall rig more.
3. **ORC's friction lines** for canoe body and appendages ("Hydrodynamics"): +1.5 to +2 % everywhere, most on
   the beat and in light air.
4. **The sailing length** of a hull with overhangs ("Hydrodynamics"): the Etchells model from −6.3 to −1.5 %, the
   12 Metre from −4.1 to +0.9 %, the Farr 40 +1.8 %, the plumb-ended boats under 1 %.

The planing stretch stays 0.7: over the four planing models the mean error at 16 to 20 kn is +0.3 % with it (−1.5 %
with 0.85). Mean of the ten ORC rows at 6 to 20 kn, % off ORC, before / after, and the beat alone:

| model | all rows | beat VMG | 6 to 8 kn | 16 to 20 kn |
| --- | --- | --- | --- | --- |
| Melges 24 | −1.0 / **+0.1** | −6.8 / **−3.0** | −2.5 / −1.2 | −0.4 / +0.4 |
| J/70 | −2.6 / **−0.9** | −8.0 / **−3.5** | −3.3 / −1.8 | −3.3 / −1.4 |
| Farr 40 | −2.7 / **+0.2** | −8.5 / **−3.5** | −7.1 / −4.1 | +1.7 / +4.7 |
| TP52 | −7.9 / **−3.4** | −13.5 / **−6.8** | −9.4 / −4.7 | −7.0 / −2.5 |
| Sun Fast 3300 | −6.8 / **−4.0** | −9.9 / **−4.2** | −8.3 / −5.4 | −4.7 / −1.9 |
| Etchells | −6.5 / **−1.5** | −9.7 / **−3.9** | −4.4 / +0.1 | −7.8 / −2.7 |
| 12 Metre | −5.3 / **+0.9** | −4.3 / **+2.7** | −2.9 / +2.3 | −7.5 / 0.0 |

What is left: the beat 3 to 4 % slow on the fin-keel boats (7 % on the TP52 model), the Farr 40 model 5 to 9 %
fast reaching in 16 to 20 kn, the two roughest models (TP52, Sun Fast 3300) 3 to 4 % slow overall. The game
classes are their own designs, not copies: wm7, wm9, wm12, wm16 and wm21 are within 3 % of their nearest real boat
on average; wm10 is 7 % faster than the Sun Fast 3300 (a fifth lighter on a longer waterline). The asymmetric
kites at 165° stay 4 to 8 % under ORC's figures on wm12 and wm16 (150° and 180° agree): the sail's coefficients
match ORC's table there, so the cause is elsewhere and open.

## Sources

- Keuning, J.A., Katgert, M. (2008). A bare hull resistance prediction method derived from the results of the
  Delft Systematic Yacht Hull Series extended to higher speeds. Innovation in High Performance Sailing Yachts,
  Lorient.
- Keuning, J.A., Sonnenberg, U.B. (1998). Approximation of the hydrodynamic forces on a sailing yacht based on the
  Delft Systematic Yacht Hull Series. 15th International Symposium on Yacht Design and Yacht Construction,
  Amsterdam.
- ITTC (1957). Friction correlation line, 8th International Towing Tank Conference, Madrid.
- Hoerner, S.F. (1965). Fluid-Dynamic Drag. Hoerner Fluid Dynamics.
- Michell, J.H. (1898). The wave resistance of a ship. Philosophical Magazine 45, 106 to 123.
- Tuck, E.O. (1989). The wave resistance formula of J.H. Michell (1898) and its significance to recent research
  in ship hydrodynamics. Journal of the Australian Mathematical Society B 30, 365 to 377.
- Hazen, G.S. (1980). A model of sail aerodynamics for diverse rig types. New England Sailing Yacht Symposium,
  SNAME.
- Offshore Racing Congress (2023). ORC VPP Documentation (sail force coefficient tables; crew righting moment
  eq. 4.30; twist function eq. 5.49; spinnaker heel limit §5.2.3; rail-under drag eq. 6.60).
- Offshore Racing Congress (2019). One-design certificates: Farr 40, J/70, Melges 24, X-41 (righting moment at 1°;
  velocity predictions for the downwind calibration); J/122E ORC International certificate (2018); ORC
  International certificates J/111 and J/122 (2026, ORC public feed).
- Offshore Racing Congress (2023). ORC VPP Documentation: headsail set flying coefficients (Table 5.9) and its
  minimum reef (§5.2.5); dynamic length in the residuary resistance (§6.3.1).
- Code zero use: North Sails and UK Sailmakers sail guides (code zero 55 to 90° AWA; 50 to 125° TWA); ORC Tripp 40
  speed guide (flying headsail best from 60 to 90° TWA).
- Heel practice: Quantum Sails J/70 tuning guide; North Sails, J/70 upwind tips for big breeze and chop and J/121
  notes; W. Cross, Three modes of upwind sailing (Sailing Scuttlebutt, 2021); Doyle Sails, ClubSwan 50.
- Kerwin, J.E. (1978). A velocity prediction program for ocean racing yachts. MIT report 78-11.
- Lamb, H. (1932). Hydrodynamics, 6th ed. Cambridge University Press (added mass of a spheroid).
- Larsson, L., Eliasson, R.E., Orych, M. (2014). Principles of Yacht Design, 4th ed. Adlard Coles (general VPP
  structure).

The regression coefficients and sail tables are published numerical data, used with attribution; no third-party
code is included.

## Deliberate simplifications

Five points of the model are kept simple on purpose: the boats handle the way they should with them, and a
physical fix would change the handling. Each is listed with what it is, why it stays, what it affects and what a
real fix would need.

1. **Flogging drag `CD_FLOG` 0.30** (`solver.py`, next to `CD_LUFF` 0.06). An estimate at the heavy end of flag
   drag (Hoerner), not a measurement of a sail on a free sheet. *Why*: no published data for flogging sails was
   found, and the let-fly feel is right with it. *Affects*: `flog_drag`, the let-fly share of `trim_speed` (the
   downwind push of flogging sails) and `drift_flog`. *Real fix*: wind tunnel or full-scale data for flogging
   cloth by weight and aspect ratio, or a calibration against timed let-fly runs; the VPP would then take
   `CD_flog` per sail type.
2. **Windage linear in the apparent wind** (`decel_windage`, `perf.py` `_dynamics`, `WINDAGE_AWS_REF` 3.4 m/s).
   Since WM-244 (2026-12-06) the core charges the square law `decel_windage_sq·aws²` when the file has it (every
   generated file does); the secant through 3.4 m/s stays only as the reference law the waves' share of the speed
   follows (`boat.md` §5.8) and for older files. What remains simplified: the start config's sails for every config,
   and the topsides' side area dropped off the wind line. The secant was kept before because the whole square law
   made a tack in a breeze lose most of its way; measured against the sailing record (`boat.md` §7.3) a tack in a
   breeze does cost more than in a moderate wind, and with the hull's own coast table and the build-up's tail the
   tack losses now come out near the record, so the square law is charged as it is. *Real fix still open*: sails
   that draw part of their drive into the no-go zone (a drive curve through the tack).
3. **`fall_off` rates are reference values** (`perf.py`: `FALL_OFF_RATE` 8°/s for S and 5°/s for L by
   waterline length, `FALL_OFF_FN` 0.05, shape `FALL_OFF_TWA`/`FALL_OFF_SHAPE`). The rates are the spec's
   (`boat.md` §7.4, `sails.md` §6), not a yaw balance of the windage forward of the keel against the hull's yaw
   damping. *Why*: getting out of irons is a feel target, and the reference rates give it. *Affects*: how fast a
   boat with no way on (or in sternway) swings off onto a tack. *Real fix*: the yaw moment of hull, rig and
   flogging sail windage about the lateral plane at a crawl, against the yaw damping and inertia of the hull and
   keel at that speed (which `yaw_time` would need as well).
4. **`accel_rest` is the drive at rest** (`perf.py` `_accel_rest`). The steady VPP keel carries the whole side
   force, and its induced drag grows without bound as the speed goes to 0, so the VPP cannot give the build-up
   from rest. `accel_rest` is the drive of the trimmed sail plan in the true wind at rest over the mass plus added
   mass, with no hull resistance (the boat slides to leeward until it has way on); the core blends it into
   `accel` below half the target speed (`boat.md` §5.8). *Why*: it gives sensible starts from rest with no
   unsteady model. *Affects*: acceleration from a standstill (start line, out of irons, after a collision).
   *Real fix*: an unsteady low-speed model with leeway free to grow at a crawl (keel stall, the hull sliding
   sideways), integrated in time instead of a steady equilibrium.
5. **Helm balance without hull terms** (`perf.py` `_yaw_moment`, `x_clr`, `_weather_helm`; `WH_BALANCE_TWS`
   6.17 m/s, `WH_HELM_MAX` 3.0, `WH_BROACH_TWA` 45°). Only the sail plan's yaw moment is computed; the heeled
   hull's asymmetry and the Munk moment of the canoe body are folded into `x_clr` at the balance point
   (close-hauled in 12 kn), and their change with speed and heel is left out. *Why*: the balance point is a design
   statement (a racing boat is set up to go upwind with the helm centred), and the sail plan gives the trends
   that matter (weather helm when pressed, lee helm from a kite far forward). *Affects*: `weather_helm` away from
   the balance point, and so the rudder drag of holding a course. *Real fix*: the heeled hull's yaw moment per
   speed, heel and leeway (towing tank data or a regression such as the Delft series heeled tests) and the
   lateral plane's own centre from the keel, rudder and hull geometry.

## Limits and next steps

- Five deliberate simplifications (flogging drag, the windage law, `fall_off`, `accel_rest`, the helm balance's
  hull terms): see "Deliberate simplifications" above. Besides them: the balance point is not derived from the
  lateral plane geometry. The sail plan's forces act at its area-weighted centre of effort (a kite far forward on
  its sprit gives lee helm close reaching). The polar is the fastest trim, not a balanced one: a crew easing the main to keep the helm light on
  a breezy reach is not modelled, so near its heel limit the boat carries 4 to 7°/s of weather helm.
- `yaw_time` is a reference value by length, not derived from the yaw inertia and damping.
- The drift tables take the cross-flow drag coefficients from Hoerner's plates and blunt bodies, not a measurement
  of a hull drifting; the drift is the windage alone (sails on the wind line), so the side force of stalled,
  over-sheeted sails at a crawl is not in it.
- The radius law's offset and the rudder drag rest on an assumed share (0.5) of the rudder angle reaching the
  blade in a turn (the rest is the flow curving round the stern and the drift the turn needs), the same for
  every helm; a manoeuvring model would give it per helm and speed.
- Level trim only; no pitch trim with speed, no wave added resistance, no leeway in the apparent wind.
- The planing stretch and the mainsail-alone loss are calibrated, not derived; flat-bottomed sportsboats sit at the
  edge of the Delft series.
- Multihull resistance ignores hull interference; the float wave resistance uses the upright shape.
- Sail handling times are reference values scaled by length, not a crew-work model.
- The broached speed is a rule of thumb (a share of the last held speed), not a model of a broach.
- Planing is a gate on the displacement-length ratio and a hump stretch fitted to ORC, not a planing-hull model
  (no dynamic trim, no spray drag, no bottom shape). The gate is dimensionless and wide (DLR 100 to 200), so it
  separates hulls by weight for their length, not by size, with no cliff between similar hulls. It was fitted on
  two classes and five reference boats of DLR 80 to 150; skiffs and heavy cruisers are extrapolation.
