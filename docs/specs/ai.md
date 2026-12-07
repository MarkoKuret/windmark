# AI skippers

Computer-sailed boats that fill every race: they start, sail the course with sensible tactics, respect the racing
rules, and differ by level. They run in the core on the authoritative side (the server online) in step 2 of the tick
(`conventions.md` §4.1), after the race and rules update of step 1, and write the boat's controls for this tick
through exactly the same **input frame** a human produces (`h_cmd`, `sheet_cmd`, `auto_trim`, `let_fly`, sail
requests; `boat.md` §2, `networking.md` §4). They cannot do anything a human boat cannot.

Conventions: `conventions.md` (`twa` positive = wind from starboard, compass angles, binary32, `wm_*`) and the race
helpers of `race.md` §0. Polar quantities come from the class performance file (`data_format.md` §4, `sails.md` §6);
rules information from the rules engine records (`rules.md` §11); wind from `wind.md` and `wind_shadow.md`.

## 1. Principles

- **Same boat, same controls.** The AI steers with the tiller and trims with the sheets through the input frame.
  Its boat uses the normal physics. The only physical difference is the level's `performance_scale` (§13).
- **Same information.** The AI reads its own boat's instruments, the positions and motion of the other boats, the
  course, the rules engine's published verdicts, and the wind at its own boat. No AI
  evaluates the wind at a future time or reads the race-wide `global_from` / `dir_offset` (`wind.md` §9 allows it
  technically; Windmark's AI does not, so it knows no more than a good sailor could see), and no AI reads another
  boat's inputs. Two things a sailor knows before the gun it may use: the **tidal stream** (`wind.md` §7: the current
  anywhere on the course now, as from a tidal atlas and the stream round the marks; it is steady through a race), and
  the **briefing** (`menus.md` §1.3: the venue's trend over the race, the same number the race card shows). Both hold
  in every weather mode, Random included, where the player sees no briefing (owner decision, 2026-10-06).
- **No catch-up.** Nothing in the AI or its boat depends on the race position or the gap to others.
- **Deterministic.** Same seed, same inputs, same results: all randomness comes from the generator of
  `conventions.md` §7 with the race seed, in the AI streams: stream 16 = start choices (spot spread, start error),
  stream 17 = other random choices; `index = (boat_index << 32) | k`, with `k` a per-boat draw counter for that
  stream (kept in the AI state, reset at race start). All loops run in a fixed order.
- **Budget.** Decisions run at 10 Hz, the helm every tick. The decisions are staggered by boat: boat index `i`
  decides on the ticks `n` with `n + i` even, so half the fleet decides on each tick and the cost of a tick does not
  peak every second tick (the fleet assignment of start spots, §5.2, stays on even ticks). A boat with no decision yet
  decides on her first tick whatever its parity. Average cost ≤ 0.2 ms per AI per decision on the server reference
  machine, so a 40-boat race costs < 1 ms per tick for the AI; no single tick should cost more than 2 ms for
  16 boats on the development machine (`windmark_race_bench`).

## 2. Structure

```
Perception (every tick) ─► Strategy (10 Hz): route for this leg, tack/gybe plan
                          ─► Tactics (10 Hz): start, marks, rules avoidance, bad air, cover, penalties
                          ─► Manoeuvre state machine: straight / tack / gybe / rounding / penalty turn / brake
                          ─► Helm and trim (every tick) ─► input frame for the next tick
```

Tactics can override strategy; rules avoidance (§7) can override everything except an emergency (§7.5). Each
decision records its reason (`AiTactic` enum, §15) for tests and the debug overlay.

## 3. Perception

### 3.1 Polar tables (per class, built at load)

From the performance file's `polar` table of every config (main only, main + each front sail; `sails.md` §6), for
every true wind speed on a grid of 0.25 m/s from 0 to 20 m/s:

- `θ_up(TWS)`, `V_up(TWS)`: the upwind VMG optimum (TWA and boat speed maximising `V·cos θ`, searched in 0.25° steps
  over 25°–90°);
- `θ_dn(TWS)`, `V_dn(TWS)`: the downwind optimum (maximising `−V·cos θ` over 90°–180°);
- `V(TWS, TWA)` of the best config, and `best_sail(TWS, TWA)` (its front sail, or none);
- `VMG_up = V_up·cos θ_up`, `VMG_dn = −V_dn·cos θ_dn`.

Each is taken over the configs the boat can fly (the best one wins). Lookups interpolate linearly in TWS.

**What a tack and a gybe cost** (2026-12-06, WM-237): for every class the AI measures its own manoeuvres with the
class's boat model, on a wind grid of 3, 4.5, 6, 8, 10 and 13 m/s (clamped outside, linear between): from 20 s
settled at `θ_up` (`θ_dn`) on starboard under `best_sail`, a tack or a gybe sailed as §10 sails it (helm 0.6 held
to 20° past the wind; 15°/s on the radius law through the stern), then the new angle held, flat water, the helm
balance off, for 40 s. `t_loss` is the progress up (down) the wind lost against a boat that sailed on, in seconds of
her VMG (at least 0); `t_turn` the time from the helm going over until the bow is within 8° of the new angle. The
grid is sailed when the tables are built (`AiSkippers::prepare`, at load: 30 to 130 ms a class), never in a race
tick; it is a pure function of the performance file, rebuilt with the tables and not part of the skippers' memory
(§16). These replace the fixed 6 s tack / 5 s gybe scaled by length that the AI used before: the cost is the
class's own, from its data. Measured at 12 kn (wm7 / wm12 / wm21): tack lost 0.9 / 0.7 / 1.6 s, turn 3.4 / 4.8 /
7.3 s; gybe lost 0.2 / 0.8 / 1.7 s, turn 4.8 / 5.1 / 4.6 s (the full tables: `boat.md` §7.3, and
`MANOEUVRE_PROBE=1`). Since the hull's laws of `boat.md` §5.8 (WM-244, 2026-12-06) the same measurement gives tack
lost 2.6 / 2.6 / 3.8 s, turn 3.6 / 5.2 / 7.6 s; gybe lost 1.1 / 1.9 / 3.4 s, turn 4.9 / 5.1 / 4.6 s; in 25 kn a
keelboat's tack costs 8 to 12 s (wm7 10.4 s, wm12 11.9 s): the AI picks it up from the tables and needs no change.
Tacks and gybes per boat in 63 AI_DEV races (seven classes, 8 / 12 / 16 kn, seeds 1 to 3) stayed 6.6 / 4.5 before
and 6.5 / 4.5 after; penalties per boat 0.48 and 0.47. Disqualifications (three unserved penalties at once, mostly
from pile-ups at marks) rose from 65 to 82 of 630 boats, with more rule 21.2 penalties (a boat taking a penalty
fouling another: 95 to 134): a 360 now loses more speed and takes longer, while the clear-water test of §7.6
predicts the turn at constant speed. The turn times are close to the old constants (wm7 5.2 s tack, 4.3 s gybe; wm21 9.2 s,
7.7 s), so the layline timing barely moves; the losses are much smaller than the old constants, which priced a tack
at its whole duration.
**What a penalty 360 costs** (2026-12-07, WM-247): on the same wind grid, from 20 s settled on a beam reach on
starboard under the upwind front sail, the AI sails a 360 luffing first at a fixed helm of 0.6, 0.8 and full and
keeps the fastest (its helm, time and entry speed, and its track every 0.5 s in the frame of the start); the same
helm is sailed again from half and from a fifth of the entry speed. A turn that slows below 2°/s for 3 s does not
get round (the engine's tracker resets it, `rules.md` §9.3) and counts as 120 s. At 6 / 12 kn: wm7 19 / 13 s, wm12
27 / 19 s, wm16 29 / 20 s, wm21 40 / 30 s (full helm), wmc 13 / 7 s; from a fifth of the speed wm21 takes 86 s in
6 kn. It is used by §7.6 and printed by `MANOEUVRE_PROBE=1`.
`θ_CH` (close-hauled, as used by the rules) is `θ_up` of the best upwind config. The polar already includes the
boat's optimal leeway (`boat.md` §6.4); the tables are multiplied by the boat's `performance_scale` only where the
AI predicts its own speed.

### 3.2 Own state

Position, heading ψ, `sog`/`cog`, boat speed `v`, `turn_rate`, heel, sail state, tack, race state (next step,
OCS, penalties, deadline), rules records involving the boat.

### 3.3 Wind

- Clean wind at the boat: `wind_speed_clean` and its direction (`boat.md` §2, `wind.md` §9 `wind_clean`), taken
  **relative to the water** (the wind over the ground minus the current at the boat, as her instruments read it and
  as she sails in it, `boat.md` §5.1; without current it is the ground wind itself), smoothed with a 2 s exponential
  filter: `TWD_f`, `TWS_f`. Every TWA, close-hauled heading and polar speed of this file uses it; so does the tack of
  another boat (her clean water wind).
- Felt wind: the boat's `wind_speed`, `wind_from` (with other boats' shadow), relative to the water, smoothed 2 s:
  `TWS_felt`.
- `TWD_ref`: the AI's idea of the mean direction: exponential average of `TWD_f` with a 90 s time constant (angles
  averaged as unit vectors).
- Shift `Δ = wrap_pi(TWD_f,5s − TWD_ref)`, with `TWD_f,5s` a 5 s average (positive = clockwise veer).
- Deficit `d = 1 − wind_speed / wind_speed_clean` (unsmoothed values; 0 = clean air), then smoothed 2 s. This is
  the shadow loss `l` of `wind_shadow.md` §5.

### 3.4 Others

The other racing boats within `20·L` sorted by hull gap, each with position, heading, speed, turn rate and the pair
record from the rules engine (`rules.md` §11.1: obligation, states, room, ttc). Ghosts are ignored.

### 3.5 Course

Next step and its geometry, laylines (§4.3), leg type (§4.1), the step after (for planning the rounding and the
sail change), mark zones.

## 4. Strategy: sailing a leg

### 4.1 Leg type

With the target point `R` (buoy, gate buoy chosen in §6.3, or the nearest point of the finish line) and
`θ_R = |wrap_pi(TWD_f − compass(R − c))|`:

- **beat** if `θ_R < θ_up + 3°`,
- **run** if `θ_R > θ_dn − 3°`,
- **reach** otherwise,

with a 3° hysteresis on each boundary so the type does not flicker.

### 4.2 Reaching

Steer the direct course to the aim point of the mark approach (§6.1), adjusted for the current so the course over
ground points at it: `ψ = compass(R − c) − wrap_pi(cog − ψ)` with the present drift angle (the boat model folds
the leeway of a sailing boat into the polar, `boat.md` §6.4, so with way on the drift is the current alone). The
correction is solved for the speed she will make on that course, her own and at least `0.8 ×` the polar speed: a
slow boat's own speed would turn the heading into the wind and keep her slow. Sail: `best_sail` for the present TWA.
When that course lies on the other tack through the wind (a boat past the layline, where the leg has turned into a
reach), a racing boat with way on (≥ 0.6 × the polar speed) **tacks** (tactic `Layline`, the checks of §4.4 for a
forced tack); she never loops the long way round or turns through the wind on the helm alone (WM-091). Only before
her start, returning after OCS, slow or finished does she go the other way round, through a gybe.

### 4.3 Beating and running: headings, laylines, tack points

- Target headings on the two tacks: upwind `ψ_port = TWD_f + θ_up`, `ψ_stbd = TWD_f − θ_up` (port tack has
  `twa < 0`); downwind `ψ_port = TWD_f + θ_dn`, `ψ_stbd = TWD_f − θ_dn`.
- **Speed build**: if boat speed < 0.85 × the polar target, sail 4° lower upwind (away from the wind) or 4° higher
  downwind until it is back above 0.92 ×.
- **Laylines**: the layline of tack t through R is the ray from R backwards along the course over ground the boat
  would have on tack t: `COG_t = compass(V_t·dir(ψ_t) + current)` with `V_t` the polar speed on that tack. The present
  tack's track takes the current at the boat; the layline through R takes the mean current between the boat and R
  (three samples at 1/6, 1/2 and 5/6 of the way, `wind.md` §7), so a stream that is stronger mid-channel or weaker
  near the mark sets the tack point; without current, `COG_t = ψ_t`.
- **Tack point** `I`: the intersection of the ray from `c` along the current COG and the layline of the other tack.
  If it exists, `d_I = |I − c|`.
- **Layline trigger**: tack (gybe) when `d_I ≤ 0.5·V·t_man + M_lay`, with `t_man` the class's measured turn time
  `t_turn` of a tack (gybe) at `TWS_f` (§3.1; until WM-237 the constants 6 s tack, 5 s gybe scaled by
  `0.5·(1 + L / 10 m)`) and `M_lay` the level's overstand margin (§13). A boat already beyond
  the layline (no intersection and the mark on the other tack's side) tacks at once.

### 4.4 Beating and running: when to tack or gybe

Checked at every decision, the first that fires wins. A tack (gybe) is only started if the **manoeuvre checks** pass:
cooldown `T_cool` since the last tack or gybe has elapsed (§13), boat speed ≥ 0.6 × target (not for layline, rules
or obstruction triggers), and the tack is legal and safe (§7.3).

1. **Rules or obstruction**: the avoidance layer (§7) or the land check (§4.6) asks for it.
2. **Layline** (§4.3).
3. **Corridor**: the lateral offset from the wind axis through the mark `e = cross(w, c − R)` (w = unit vector
   towards `TWD_ref`) with `|e| ≥ W_c = max(4·L, min(0.35·D_axis, 500 m))`, `D_axis = dot(R − c, w)` for a beat
   (the opposite sign for a run), and the boat sailing away from the axis.
4. **Shift**: the current tack is **headed** when the shift rotates its optimal heading away from the mark:
   `Δ · sgn(wrap_pi(ψ_t − compass(R − c))) > 0` with `|Δ| ≥ h_up` (beat) or `h_dn` (run, §13), and that has held for
   6 s; the other tack must not overstand (its COG ray must still intersect the current tack's layline, i.e. it is
   not already past it). Easy does not play shifts.
5. **Stream and trend** (§4.7, all but Easy): the other tack first is the quicker route by the level's margin, three
   evaluations in a row (tactic `Pressure`).

While the present tack first is the quicker route (§4.7 "stay"), triggers 3 and 4 do not fire: the boat holds on to
the side that pays.
6. **Bad air** (§8).
7. **Cover** (§9, match races). The leader's cover comes right after the layline, before triggers 3 to 6: it
   yields only to laylines and rules avoidance (§9), so a tack the leader makes to stay with the opponent is a
   cover, not a corridor or shift tack that happens to put her there.

### 4.5 Finish leg

The finish line is the target: aim at the point of the line that is closest on the current tack's COG ray if that
point is more than `L + B` inside the ends, else at the line's middle third nearest to the boat; on a beat use the
laylines to the favoured end (the end that is farther upwind along the wind axis).

### 4.6 Land and obstructions

Every decision: if `PredGap(boat, obstruction, 8 s)` on the current motion is below `2·L`, the boat tacks (beat),
gybes (run) or turns away to the side of the course (reach) — the side where the obstruction's nearest point is not.
Fixed courses may give waypoints per step (`courses.md` §8); when the direct line to R crosses land the AI routes
through them in order.

### 4.7 Stream and trend: which side pays

Once a second (on the decision ticks with `(n + i) mod 20 = 0`), on a beat or a run outside `6·L` of the mark, the AI
times the two routes to R of two legs each: the present tack first, then the other tack along its layline, and the
other tack first (a tack now), then back. Each leg is sailed at the polar target speed `V` (`V_up` or `V_dn`) on its
VMG heading in the mean wind `TWD_ref` turned by the briefed trend `r` (§1: the trend term's rotation from the gun to
the gun plus the course's target time, divided by that time; 0 without a trend), with the mean current along that
leg (three samples, §4.3):

```
leg 1 heading ψ1 from TWD_ref + r·T1/2, leg 2 heading ψ2 from TWD_ref + r·(T1 + T2/2)
g1 = V·dir(ψ1) + c1 ; g2 = V·dir(ψ2) + c2          c1, c2: the current at the boat and the mean of boat and R,
c + g1·T1 + g2·T2 = R  (solve for T1, T2 ≥ 0)       then (a second pass) the means along the legs found
T_route = T1 + T2 ; a route with T1 < 0 or T2 < 0 is not timed
gain = T_present − (T_other + t_loss)                t_loss of §3.1: what the tack (gybe) costs the class
tack (trigger 6 of §4.4)  when gain > m·T_present + 1 s for three evaluations
stay                      while T_other − T_present > 3 s
```

With a uniform current and no trend both routes take the same time (they are the two sides of one parallelogram):
only a stream that differs across the course (stronger mid-channel, weaker inshore or over a bank) or a turning wind
makes a side pay. The margin `m` is the level's (§13). The wind's own shifts are left to trigger 4.

## 5. The start

### 5.1 Phases

| Phase | When | Goal |
| --- | --- | --- |
| Position | from spawn until −75 s (fleet) | get to the setup point S (§5.4) |
| Hover | from −75 s or on reaching S, until the go signal | stay near S, slow, in clear water |
| Final approach | from the go decision (§5.5) to the start signal | reach the target spot at full speed at the gun |
| Launch | from the start signal | sail the first leg; handle OCS |

Before the warning signal (free sailing) the AI sails upwind and downwind near the line at 70 % of its setup
distance to sample the wind: it feeds `TWD_ref` so the start decision uses a mean wind, not the gust of the moment.

### 5.2 Line analysis

With `n̂` the line normal towards the course side and `w` towards `TWD_ref`:

- **bias** `β = wrap_pi(compass(n̂) − TWD_ref)` (0 = square); the end that is farther upwind is **favoured**:
  `Δu = dot(B − A, w)` (> 0: B end favoured). Significant if `|Δu| > max(1·L, 0.05·|B − A|)`.
- **Target spot** `u* ∈ [0.05, 0.95]` along the line: each AI's wanted spot is, with a significant bias, 0.15 from
  the favoured end, else 0.5, plus `spread·(rng() − 0.5)` (§13), clamped.
- **Fleet assignment**: the spots of a fleet are given out together. The wanted spots of all AIs not yet started are
  sorted and spread to at least `2·L` apart (`L` the largest hull; closer only when the line is too short for the
  fleet, and kept inside `[0.05, 0.95]`), and handed to the boats in the order of their present positions along the
  line (ties by boat index), so no two approaches to the spots cross. The draw of each AI still shapes where the
  spots are; which boat takes which follows the positions. The assignment is made when the race is created, again
  at −75 s (the mean wind is known better by then), and whenever an AI's bias estimate changes by more than 5°.
  A match race boat takes her side's spot (§5.8).

### 5.3 Approach heading

Starboard tack, towards the spot: the heading of the bearing to the spot corrected for the current (§4.2), its TWA
kept between `θ_CH + 2°` and 115° (after the correction too). The **setup bearing** `ψ_app = TWD_f − (θ_CH + 25°)` is the middle of the sector
from which the spot can be laid on starboard (between close-hauled and a beam reach): a setup point on it stays
inside that sector when the boat drifts while parked, where a point on the close-hauled edge would not.

### 5.4 Setup point and hovering

`S = spot − d_back·dir(ψ_app)` with `d_back = V_up·T_final`, `T_final` from §13; the setup points of neighbouring
spots (odd places in the fleet assignment) lie `1.5·L` farther back, so a boat on her way to her point passes the
parked ones instead of sailing into them. Before the warning signal the AI waits `1.2·d_back` back along the same
bearing (§5.1). While hovering the AI **parks** near S: starboard, `twa ≈ 50°`, the sails in until the boat has
turned onto that heading (a stopped boat does not steer) and let fly after that. More than `3·L` from S it sails
back to S, easing the sheets within `5·L` so it arrives slowly, and parks again within `1·L`; when S lies through
the wind it tacks if it has way on (at least 0.6 of the polar speed on its course), else it turns through a gybe
(a slow boat tacking stalls head to wind; WM-259: a big boat's loop through a gybe at the gentle helm of §11 took
half a minute and carried her 100 m to leeward, twice when the spot moved at −75 s, and she started a minute late).
It respects the rules against boats around it (§7).

### 5.5 Go decision (time to the line)

The time to reach the spot from the current state is simulated with the class's own tables (`accel` and `polar`
of the current config at `TWS_f` and the approach angle `θ_a = θ_CH + 8°`), from the current speed `v0`:

```
v = v0 ; x = 0 ; t = turn_time (+ 2 s if the sails are let fly: they take that long to come in)
                                                  turn_time = t_react + Δψ / (max(v0, 0.5) / R(h_gentle)), at most
                                                  60 s; Δψ the turn onto ψ_a the way the helm makes it (on port
                                                  the long way round, bearing away through a gybe), h_gentle the
                                                  heading controller's helm limit at that speed (§11), t_react the
                                                  class's reaction time (yaw lag and helm travel); 0 below 5°
while x < d_path:                                 steps of 0.1 s, at most 120 s
    V = polar(TWS_f, θ_a)·scale
    a = v < V ? (v < V/2 ? accel_rest + (accel − accel_rest)·v/(V/2) : accel) : 0     boat.md §5.8, at θ_a
    v = min(v + a·0.1, V) ; x = x + v_g·0.1 ; t = t + 0.1
                                                  v_g = sqrt(max(0, v² − c_x²)) + c_a: over the ground, with the
                                                  current along (c_a) and across (c_x) the path to the spot
t_run = t
θ_a, ψ_a = the approach TWA and heading of §5.3 from the present position
d_path = distance from the bow to the spot (straight line); out of reach on starboard (below), the beat to it:
         d_path·cos φ / cos θ_CH (φ the spot's angle off the wind), and t starts with two of the class's measured
         tacks (§3.1)
go when  (−t_race) ≤ 1.1·t_run + 2 s + 1.0 s + e_start      t_race = race time (negative), e_start = the level's start error
```

The go decision uses `1.1·t_run + 2 s`: a boat reaches her table speed later than the tables alone say (the trim
settles, the heading wanders), and an early boat can take the time off by letting fly while a late one cannot make
it up. The final approach (§5.6) uses `t_run` itself. If at the go the spot is above close-hauled from where the
boat is, she takes the spot where her close-hauled course (`θ_CH + 2°`) meets the line, when that is inside
`[0.08, 0.92]`. When it meets the line outside that band (or not at all) the spot is **out of reach on starboard**:
she cannot lay any start on starboard from there and beats up to the spot instead (§5.6). With the old 8 s turn at
full helm a wm21 or wm16 decided to go half a minute late, and on a line biased to the pin (a 250 m line is 12 L of
a wm21) a boat that had drifted below the starboard layline sailed past the pin end and came round again (WM-259).

`e_start` is drawn once per start from the level distribution (§13): positive = late. Hard starts are within half a
second of the gun; Easy boats start seconds late.

### 5.6 Final approach

Sail the approach heading of §5.3 towards the spot with sails trimmed. Every decision, re-solve `t_run`: if the
boat would arrive more than 1.0 s early (against `−t_race + e_start`), let fly until back on time. Late, she sails
on at full speed on the course to the spot (bearing away from it only makes her miss it). **Brake**: while the bow
would reach the line before the gun at the present speed and is within the let-fly stopping distance (about 5 s of
the present speed towards the line: a let-fly boat loses speed slowly, `boat.md` §5.8), let fly. The speed towards
the line is taken on the heading she is about to sail (near the spot the approach heads up to close-hauled, which
points her more at the line), not the present one. **Hard brake**, within the same stopping distance: the distance she coasts until the gun with the
sails let fly (the deceleration law of `boat.md` §5.8 from the present speed, down to `let_fly_drive · v`, the drive
the let-fly sails keep), times the share of it towards the line, would bring the bow to within `0.3·L` of the line
before −0.3 s, or she is within `0.3·L` already: let fly and luff to `|twa| = 40°`. The coast is read from the
class's own deceleration and let-fly drive, so a class that coasts far starts braking earlier. A current setting
towards the line adds its drift until the gun (`max(0, current·n̂)·min(−t_race, 30 s)`) to both the distance within
which she brakes and the coast. Never cross early on purpose.

**Out of reach on starboard** (§5.5): she beats up to the spot (port, then starboard on its layline, §4.3), at full
speed, with her tacks as §10 sails them.

### 5.7 Launch and OCS

- At the gun: trim on, sail the first-leg heading (beat: close-hauled on starboard, then the strategy of §4).
- **OCS (P flag)**, and a boat not yet seen completely on the pre-start side after the gun (`race.md` §4.2, her bow
  over at the gun): bear away and gybe back to `2·L` behind the line by the shortest turn that does not cross a boat
  (§7 avoidance still applies; the boat now keeps clear of everyone under rule 21.1), then start again at full speed.
- **OCS-I**: route around the nearer end: a waypoint `1.5·L + B` beyond the end and `1·L` on the course side, then
  one as far beyond the end and `2.5·L` behind the line, then start. The second waypoint is taken once the boat is on
  the course side beyond the end, so the crossing back is around the end; a boat that dives back through the band
  starts over.
- **Outside the band** after the gun (not OCS): sail to a point `1.5·L` behind the line inside it (`u` clamped to
  `[0.12, 0.88]`), then up through it.
- **Inside the band** after the gun, behind the line: when her close-hauled course on this tack heads away from the
  line, the other tack; when it meets the line beyond an end (outside `[0.02, 0.98]`, she would sail out of the band
  and have to come round again) while the other tack's meets it inside, she tacks (with way on, at least 0.6 of the
  close-hauled polar speed, and the checks of §7.3).

### 5.8 Match race pre-start (v1, simple)

The entry duties of `race.md` §3.4 are sailed with waypoints: before −4:00 hold `6·L` beyond the assigned end,
outside the line band; from −4:00 enter through the line from the course side within 30 s; then hover `4·L` behind
the line's middle and start as in fleet with `u* = 0.5`. Dial-ups and hooks are not in v1.

## 6. Marks

### 6.1 Approach and rounding

- **Rounding circle**: centre M, radius `ρ = r_mark + 0.5·B + c_lvl + n_in·(B + 1 m) + |v|·t_r` where `c_lvl`
  is the level's clearance (§13), `n_in` the number of boats the rules engine says are entitled to mark-room from
  this boat at this mark (they need space inside it), and the last term the way the boat runs on before a turn
  takes hold: the **reaction time** `t_r = yaw_time + 0.5 / helm_rate` (the hull's yaw lag and the rudder's travel
  to half helm, `boat.md` §5.9), read from the class's data, so the margin follows the boat and its speed. `ρ` is at
  least the turning radius at the helm of a smooth turn (0.6, §10): a tighter circle cannot be followed, and a boat
  that cannot follow it swings out of it on the exit. In a current `c` the circle grows by the set over the reaction
  and the first quarter of the turn, half of it towards the mark on average:
  `0.5·|c|·(t_r + (π/2)·R_0.6 / max(|v|, 1 m/s))`.
- **Aim point** while more than `4·L` away: the tangent point of the circle on the required side as seen from the
  boat. Within `4·L`: follow the circle; the turn starts when the distance to the tangent point is below the turning
  radius at the planned helm (`boat.md` §5.9 radius law), so the boat leaves the circle on the exit tangent towards the next leg's
  heading (the VMG heading of the next leg if it is a beat or run, the direct course if a reach).
- Beats and runs to a mark use §4 until the layline, aiming at the **pass point**: the circle's point on the required
  side across the wind (upwind for a beat, downwind for a run), `0.5·L` farther out than `ρ` as a margin; the
  rounding plan takes over within `ρ + 4·L` of the mark.
- **Inside the rounding plan** the guide is the tangent point of the circle ahead in the rounding direction (outside
  `1.15·ρ`), or the point `55°` ahead on the circle (inside it). The race's own winding angle φ and its target
  `φ_done` (`race.md` §5.1) tell how far round the boat is: a boat that came in on the wrong side is behind (φ small
  or negative) and simply goes on round the circle, which takes her back the way she came and round, the way the
  winding test counts it. With less than `70°` of winding to go she leaves on the exit heading once the guide has
  turned past it.
  - Guide above close-hauled: the present tack if it moves round in the rounding direction and passes the mark on
    the required side by at least `0.9·ρ` (or the mark is behind), both judged along the course over ground the tack
    makes (§4.2: the current sets her on or off the mark; so does the wrong-side test below and in §7.2), else a beat to the pass point on its laylines, so
    a boat that cannot lay the mark tacks away early and comes back on the layline, not at the mark. A present tack
    that runs at the mark on the wrong side, passing it closer than `ρ + 0.5·L` within `ρ + 3·L`, tacks away at
    once (if the tack is safe) instead of sailing on to the mark.
  - Guide on the other tack with the shorter turn through head to wind: a tack if the boat has way on (≥ 0.6 ×
    target) and the tack is safe (§7.3); if not, as close to the guide as the present tack goes, and wait. A turn
    the long way round (through a gybe) only when the boat is nearly stopped: a loop near a mark and other boats is
    worse than a late tack.
  - A tack in progress keeps its target; pending tacks of the strategy are dropped when the rounding plan starts.
- If entitled to mark-room: keep `c_lvl` and ignore boats outside (the engine protects the corridor): the keeping
  clear of §7.2 is not run towards the boat that owes her the room, even where she is the windward or clear-astern
  boat (within her mark-room she is exonerated, `rules.md` §4 and §6.1), only the emergency evasion of §7.4 when that
  boat is in `Breach` and `ttc < 1.5 s`. Steering away from the giver would only push her onto the mark. If giving
  room: add the entitled boats' widths to ρ (above), run the evaluation of §7.2 towards an entitled boat while the
  engine's room state towards her is `Warning` or `Breach` (the giver's course runs into her mark-room), and, if still
  overlapped outside when 1 L from the zone, slow (let fly partially) so they can go inside. If clear astern at the
  zone with no room: aim at the stern of the boat ahead + `1·L` until she has rounded.

### 6.2 Sails around marks

Requests are those of `sails.md` §4.2: `hoist(X)` (a peel: the new sail goes up and drives, then the old one comes
down) or `drop_front()`; a rejected request (a change already running) is retried on the next decision. Plans come
from the next leg's TWA:

- **Hoist** (windward mark → downwind leg): start the hoist when the boat is 1 L past the mark and has borne away to
  a TWA where the new sail is faster (`best_sail`), not within `2·L` of another boat's hull ahead-to-leeward.
- **Drop** (downwind → beat, or a reach too tight for the downwind sail): request `hoist(upwind sail)` when the
  distance to the rounding tangent point is ≤ `V·(t_drop + 4 s)`, with `V` the larger of the boat's speed through the
  water and her speed over the ground toward the mark (the current sets her on to it; a kite still up after the
  rounding flogs and stops her, `boat.md` §5.8; 2026-11-07), and `t_drop` the whole peel: the new sail's
  `prepare_hoist_time + hoist_time` plus the old sail's `prepare_drop_time + drop_time` at the present wind
  (`sails.md` §4.4); Hard uses 3 s instead of 4 s, Easy 7 s.
- **Change** on a leg: when `best_sail` differs from the current sail and would be ≥ 3 % faster for 5 s, and the
  remaining leg time ≥ `t_change + 10 s`. Hysteresis 2° in TWA.
- During a penalty turn with a downwind sail up in more than 10 kn true wind: drop first.

### 6.4 Course objects

Every decision, the planned heading is checked against every course object (marks, committee and mark boats,
`courses.md` §2) ahead within `max(3·L, 6 s)` of travel along the course over ground it makes (§4.2; a tangent found
there is turned back into the heading that makes it good): one whose centre is closer to the track than
`r + 0.5·B + 1 m + 0.15·L` (a committee or mark boat another `0.5·L`: the bow of a boat still turning onto the
tangent reaches its long flat side first) is passed by the tangent to that clearance circle on the side it is on
(the other side when that side is above close-hauled, or through the wind on the other tack: close to the object the
tangent swings round towards the beam, and a heading the boat could only reach by tacking is not a way past it).
The mark being rounded is only checked for a collision course (clearance `r + 0.5·B + 0.5 m`, the rounding circle
keeps the planned one), and it is never passed on the other side (the side
it is passed on is the rounding side, whichever side of the planned track it lies on at that moment): if its
side is above close-hauled the AI tacks away from it (if safe); if it cannot tack, it bears away past the mark on
the other side when that is sailable on the present tack and the turn onto it keeps the hull off the mark (the
predicted track below; close to the mark bearing away swings the bow into it) (the rounding then goes on round,
§6.1: going round again costs less than a touch and its turn), and only when neither is possible pinches and lets
fly (only with way on, faster than 0.5 m/s: nearly stopped at the mark it keeps its sails drawing so that it can
steer away; not while the stream sets her towards the mark, where slowing only lets it carry her onto it; and not
with the mark to leeward, where a slow boat's drift, `boat.md` §6.4, carries her onto it and leaves her stopped
against it head to wind with no way to steer off: WM-228. With the mark to leeward she pinches with the sails
drawing and keeps her way). The mark being
rounded is also checked along the predicted track, not only the straight line: the planned heading sailed from here
(the reaction time `t_r` of §6.1, then the turn at the radius law's full rate) for 4 s must keep the hull 0.3 m off
the mark, or the rounding is re-planned on the nearest heading that does, turning away from the mark (from the side
the mark is on now: the rounding side, or the other side for a boat on the wrong side of it) in 5° steps up to 90° and
not above close-hauled. When none does, it is handled as a mark side not sailable on this tack (above: tack or gybe
away, else past it on the other side if that turn keeps off it, else pinch and let fly, not into a setting stream).
So a rounding that would touch is
dropped before the touch, whatever the class's turning circle and speed.
Tacks, gybes (§7.3) and the avoidance candidates (§7.2) are rejected when the predicted hull would touch a course
object.

**The turn onto the planned heading.** After the start, a planned change of heading of more than 20° near a course
object (within 4 s of sailing) is checked along the track of the turn (the reaction time `t_r`, then the radius law's
rate, 4 s; the mark being rounded is left to the rounding check above): the bow and stern sweep as she turns, and a
slow boat turns slowly. A turn whose hull would come within 0.3 m of an object is replaced by the heading nearest the
planned one, between it and the present heading, on the present tack and not above close-hauled, whose turn keeps
clear; if there is none, a tack away (upwind, with way on: at least 0.6 × the polar speed, and if the tack is safe,
§7.3), else whichever of these headings (the planned one included) keeps farthest off, letting fly if even that
touches. Before the start the boats manoeuvre round the line's ends at speed and the check is not made. A heading turned to pass a course object is not
limited by holding course (§7.4): rule 16 does not make a boat sail into a committee boat.

### 6.5 Pinned on an object

A boat in contact with a course object, an obstacle or land (the contacts of the last collision step, felt as a
bump; one within the last second counts, since the contact comes and goes while she lies against it) with less than
1 m/s over the ground for 0.5 s is **pinned** (a current holding her on a mark, a crowd pressing her onto a committee
boat, a slow rounding that ends against the buoy). A boat pressed against an object by her own drive, her drift or a
stream soon loses the last of her way, and with no way on the rudder cannot turn her: a hard helm only wedges her
harder against it, and against a course object, an obstacle or land the contact friction (`collisions.md` §4, 0.5)
eats the drive from rest while the drift presses her on. A buoy gives (`collisions.md` §4.3, WM-245): pressed on it,
she scrapes along it and off it with her drive, her drift or the stream, so the escape is mostly needed at committee
and mark boats, piers and the shore. What still moves a stalled boat is the physics of `boat.md` §6.4 and §7.4: she falls off the
wind at up to 8°/s between 20° and 60° off it (nothing head to wind, nothing beam on), she drifts to leeward at
0.3 to 0.5 m/s, head to wind the windage pushes her astern at up to 1 m/s, the eased sails give her a crawl ahead
across the wind, and the object itself kicks her bow round as it presses on the hull. The escape works with these:
she turns so that the object comes round to her **windward side**, where the drift and the sternway carry her off it.
Racing, she tries three ways off in turn, changing over whenever a check passes without progress (she moved less
than 0.4 m and turned less than 8°):

1. the sails drawing, the helm steady on her present heading (checked every 3 s): lying along the object, she slides
   and pivots off it (with the helm balance on, `boat.md` §2, the sail plan's luff does the pivoting);
2. the sails let fly and the helm hard over for the turn that brings the object round to windward (checked every
   6 s, progress from 5° of turn: the turn from rest is slow): an object to windward, or one on the lee bow close
   enough for the fall-off to swing it past the bow before she lies beam on (`|twa|` + its angle off the bow + 20°
   within 90°), goes round by **bearing away**, and the drift then slides her off; any other object to leeward by
   **luffing**: on the crawl ahead of the eased sails the rudder takes her through the wind onto the other tack,
   where the fall-off finishes the turn and the drift carries her off; or, once she backs, the stern swings to
   windward and she backs off it. The helm is set for that turn with way ahead (`+tack` to luff, `−tack` to bear
   away) and held for the stint; with sternway it works the other way, which takes her off a leeward object as well.
   The object's bulk is taken 1 m behind the contact point along the contact normal (a mark's centre, about). Without
   progress the stint is repeated once with the helm the other way before the next way off;
3. the heading on her present tack whose course over the ground leads most directly away from it
   (`dot(V(ψ)·dir(ψ) + current, n) + 0.5·dot(dir(ψ), n) − 0.3·|ψ − ψ_now|`, `n` the contact normal towards her, 5°
   steps, not above close-hauled), the sails drawing and the helm free of the drag limit (checked every 3 s): against
   a stream that holds her on it, with way on (|v| ≥ 0.3 m/s; without way it is skipped: the rudder is idle).

With no way on (|v| < 0.3 m/s, the crawl in which the fall-off acts and the rudder hardly does) she starts with the
second; with way on she keeps the sails drawing, since letting fly would throw that way away (with the helm balance
on, the drawing sail plan's luff pivots a boat with a crawl on off a mark; let fly at once, she stalls on it): in a
stream of more than 0.2 m/s setting her onto the object with the third, otherwise with the first. The escape (tactic `Land`) lasts until the contact has been
gone for 3 s; meanwhile no other plan steers her (no rules avoidance, no tack, no penalty turn, §7.6), since none can
until she is off it.

Measured with the helm balance on, on the contact states of 38 fleet races (each sailed on for 40 s with one fixed
choice, from the moment the boat counts as pinned): the sails drawing freed 23, let fly 31, drawing for 3 s then let
fly 32, a hard helm either way 15 to 16. With the helm balance off (the game's default) the luff that pivoted a boat
off a mark is gone, and the three pinned states of the Solent fleet test (WM-202: flood seed 1 on the gate mark, flood
seed 2 and slack seed 2 on the leeward mark, the mark on the lee side each time and in the flood the stream setting
her onto it) were probed the same way: the sails drawing with the helm steady freed none for good, let fly with the
helm steady one, and let fly with the helm hard over toward the wind all three (through the wind and off on the other
tack in 20 s in the flood; backing off stern first; falling off and sliding off to leeward in the slack). The fleet
runs went from stuck 72 and 118 s (flood), 0 and 12 s (ebb), 19 and 114 s (slack) to 27 and 17, 0 and 12, 19 and 23 s.
Once a boat has lost all way with a mark on her lee bow near head to wind, the contact kicks luffing her and the
fall-off bearing her away can balance for tens of seconds (slack seed 2), until she luffs into the no-go zone and
backs off; the mode cycling and the second let-fly stint keep that from being undone.

### 6.3 Gate choice

Score each gate buoy and pick the lowest, fixed when the boat is `8·L` from the gate line (re-evaluated only if a
buoy becomes blocked by 3 or more boats within `3·L`):

```
score = distance to the buoy's tangent point / V
      + 2 s × (number of other boats within 4 L of that buoy and heading to it)
```

(A bonus for the buoy that leaves the boat on the lifted tack was removed in WM-236: over 150 races it never
changed a choice.)

## 7. Rules-aware sailing

### 7.1 Inputs

For every other racing boat within `10·L` the AI takes the pair record (`rules.md` §11.1): who keeps clear, the
keep-clear state (`Clear`/`Warning`/`Breach`), room entitlements, rule-17 flag, ttc. The AI does not re-derive
right of way; it trusts the engine, which is the same verdict that will penalise it.

### 7.2 Keeping clear (the AI must keep clear of B)

Trigger: state `Warning` or `Breach`, or `ttc < H` with `H = H_avoid + clamp(t_60 − 2.2 s, 0, 6 s)`: the level's
horizon (§13) plus the time this boat takes to turn 60° at her speed beyond what a 7 m sportsboat at 3 m/s takes,
`t_60 = t_react + (π/3)·turn_radius_full / v_t` (`t_react` the class's reaction time, yaw lag and helm travel;
`v_t = max(|v|, 0.5 m/s, 0.6·V)`, `V` the polar speed on her course, not below close-hauled: a nearly stopped boat
that kept clear of everyone in sight would brake and stay stopped). A big or slow boat turns late and slowly (wm21 at 1.5 m/s: 9 s), so she starts keeping clear sooner
(WM-250). The same evaluation runs for a boat that owes B
mark-room while the pair's room state is `Warning` or `Breach` (§6.1), and not towards a boat that owes the AI
mark-room (§6.1).

Candidate evaluation (runs at 10 Hz while triggered, and 1.5 s after the trigger ends):

```
candidates: headings ψ + k·5°, k = −8 … +8 (hold, bear away, luff),
            tack or gybe (if §4.4 manoeuvre checks allow),
            slow: hold heading, let fly (brake; the speed decays towards let_fly_drive · v, boat.md §9, as in
                  the rules' escape test, rules.md §3.6: running, letting fly hardly slows the boat)
for each: move own hull with CTRV at the candidate heading (after the class's reaction time t_react, turn at
          `|v| / turn_radius_full` to the candidate heading, then straight; with the sails drawing the speed grows
          towards the polar speed at half the table acceleration, so a stopped boat sees a way out) for
          max(6 s, min(12 s, H + 2.5 s)); move B and every other boat within 5 L on their current motion (a turn
          held for 6 s, then straight); a candidate whose hull touches a course object (§6.4) is dropped
cost = ∞                                    if PredGap to B < m (rules.md §3.1) or to any other boat < 0
     + 20 / max(gap_min_m, 0.5)             proximity to B
     + 4 · (VMC_ref − VMC_candidate)/V_ref   loss of progress to the mark
     + 3 · tack_or_gybe                      manoeuvre cost
     + 10 · creates_new_obligation           the candidate makes the AI a give-way boat to someone else (e.g. tacking to port)
     + 30 · wrong_side                       rounding (§6.1): the candidate heading runs at the mark on the wrong side
                                             (passing it closer than ρ + 0.5·L within ρ + 3·L, the test of §6.1)
choose the minimum; keep it for at least 1.5 s unless a new ∞ appears
```

The `wrong_side` term keeps the avoidance from trading a keep-clear penalty for a touch: a port boat luffing to let
a starboard boat by at the windward mark must not luff onto the wrong side of the mark, from where the rounding can
only turn her into it. It is a cost, not a ban, so a candidate that is the only way clear of a boat is still taken.
The usual manoeuvres come out of this: ducking a starboard boat (bear away behind her stern), tacking to leeward
and ahead ("lee-bow") when that clears, slowing when crossing is impossible. When no candidate clears, she lets fly
and turns 30° away from B, unless that turn (predicted as the `slow` candidate) touches a course object: then she
holds her heading and brakes, since a turn onto a mark or a committee boat leaves her pinned on it (§6.5) with a touch
to clear as well. The brake (the `slow` candidate, and letting fly when no candidate clears) is dropped for a boat
that has started and has been nearly stopped (under 0.3 m/s) for more than 5 s: she keeps her sails drawing so that
she can gather way and steer clear.

### 7.3 Before gaining right of way (rules 13, 15, 16)

Before a tack, gybe, luff of more than 10°, or an overtaking move that would make the AI the right-of-way boat
over a boat B within `5·L`, it predicts its pose 3 s after the manoeuvre and evaluates the rules engine's
`Escape(B, me)` (`rules.md` §3.6) from that pose. If B would have no escape, the manoeuvre is not made (the AI waits
or chooses another). It never tacks within `3·L` directly into the path of another boat (rule 13): a tack whose
predicted hull comes within `L` of hers (over the 6 s of §7.2) and closer than the two are now by more than `0.1·L`. A
tack that only keeps the present distance, such as the boat astern of two sailing a length apart on the same tack
turning away behind the other, is not into her path: counting the gap the two already have would bar both from tacking
until they drift apart, and at a layline both would sail on past it.
The predicted hull of a tack or gybe must clear every course object by `0.3 m + 0.4 s × |v|`: the arc is only as
good as the speed it assumes, and a boat slows through the turn so her arc tightens (a catamaran gybing at 8 m/s
towards the pass point of a gate swept 3 m inside her predicted arc onto the buoy and stopped dead against it,
running, where nothing frees her). A gybe is predicted as the helm sails it (§10): at `|v| / turn_radius_full`, at
most 15°/s, so a fast boat's gybe is a wide arc; a tack at the radius of helm 0.6.
Nor does it tack or gybe onto a heading that, sailed on from where the manoeuvre ends, runs at a course object within
the object check's reach and clearance (§6.4; the buoys of the boat's next step excepted): the object check would
then have to turn her across the object's bow or stern straight after the manoeuvre, too close to clear it.

### 7.4 With right of way

- **Hold course**: while a give-way boat is within `5·L` and not in `Breach`, the AI makes no course change of more
  than 5° towards it (rule 16; towards it the way she turns, the long way round when the plan bears away round
  rather than through the wind, §11) unless rounding a mark within its mark-room, passing a course object ahead
  (§6.4) or getting off one (§6.5): she never holds a course into a mark or a committee boat (rule 16 lets a
  right-of-way boat change course; the give-way boat's room is the keeping clear of §7.2 on her side).
- **Rule 17**: when the pair has the rule-17 flag with the AI as holder, the AI's heading is limited to not above its
  proper course (`rules.md` §3.7); not while rounding a mark (§6.1), where the rounding is her proper course.
- **Emergency (rule 14)**: if the give-way boat is in `Breach` and `ttc < 1.5 s`, the AI evades with the candidate
  evaluation of §7.2 but only among candidates that do not turn towards the other boat; it prefers turning parallel
  to her. This avoids damaging contacts (`rules.md` §5.1).

### 7.5 Priority

Emergency evasion (§7.4) > keeping clear (§7.2) > room at marks (§6.1) > starts and rounding plans > strategy.
A manoeuvre started by the avoidance layer is not cancelled by strategy for 1.5 s.

### 7.6 Penalty turns

A penalty is one 360° turn that must be completed within 120 s of the incident, and in a fleet race it counts
anywhere (`rules.md` §9.3, §9.4). The AI turns with the class's **measured 360** (§3.1, WM-247): its helm (the
fastest of 0.6, 0.8 and full at that wind; the big boats turn at full helm) and its time `t360(v)` from her present
speed `v` (linear in the entry speed between full, half and a fifth of the measured entry speed, towards a stall,
120 s, at a tenth: wm21 in 6 kn 40 s from full speed, 62 s from half, 86 s from a fifth; wm7 19, 29, 37 s). With a
pending penalty the AI starts a turn when all of:

- **match races only**: the turn's circle keeps the hull out of the zones of the next mark and the last one rounded
  (a turn only counts there, Appendix C): the circle's centre, `1.3·R` to the side of the turn (`R` the radius at
  the turn's helm, a margin for the speed the turn loses), is at least `Z + r_mark + 1.3·R + 0.6·L` from those
  marks, and the next zone is more than 20 s of sailing (plus the circle) away. A fleet race has no zone condition;
- **speed**: not on a run (`|twa| > 110°`, from where the turn is slow), and building speed first would not be
  quicker: she turns now unless sailing a reach (90°) up to 0.85 of the measured entry speed, the time the class's
  `accel_rest` / `accel` tables give for it (`boat.md` §5.8), plus `t360` from there, beats `t360(v)` by more than
  2 s. While it pays (or on a run) she sails a reach to build speed: from a beat she bears away to `twa 80°`, from a
  run she comes up to `100°`, unless rounding a mark. A heavy boat gathers way slowly (wm21 in 6 kn: about 26 s to
  gain 0.6 m/s), so in light air she mostly turns from the speed she has; not within 5 s after a failed turn;
- clear water (checked twice a second, on the decision ticks with `(n + i) mod 10 = 0`: it predicts every boat
  around): the turn itself, the hull on the class's measured track (placed at her pose, mirrored for a turn to port,
  stretched in time by `t360(v) / t360(full)`: the radius law does not depend on the speed, so a slower boat sails
  about the same circle more slowly; WM-261: a turn predicted at constant speed saw a boat coming up from astern go
  by, where the slowing boat was still in her way), over the whole turn up to 15 s, keeps the rules' margin
  (`rules.md` §3.1) plus `0.5·L` from every boat moved on her present motion with her drift (a turn she is making
  held for 3 s, then straight), none is within `3·L` ahead, and the turning hull clears every course object by
  0.5 m (a turn started beside a mark wedges her on it). In a fleet race she turns either way: the other way when
  only that one is clear.

It is **urgent** once the **slack** is below `t_best + 10 s`, `t_best` the quicker of turning now and building speed
first: the slack is the least, over her pending penalties in order (from 0), of the time left to that penalty's
deadline (`rules.md` §9.4: completed by then) less `k + 1` turns (a second penalty often comes seconds after the
first, and they are taken one after the other). Urgent, the clear-water test keeps only the rules' margin, without
the half length and the boats ahead; then only the zones (match) and that test hold it back. With a slack under 5 s
she turns at once from whatever course she is on. Direction: from a beat or a reach start by luffing into a tack
(turn towards the wind; the turn keeps its way through the wind), from a run by bearing away into a gybe; in a match
race the other way when only that keeps the circle out of the zones. Sheets on auto-trim through the turn, downwind
sail dropped first in more than 10 kn. The turn is kept up until the engine reports it served, through the tracker's
resets; stopped for 4 s (in irons) it is given up and started again after 5 s of speed building, and so is a turn
that enters a zone in a match race.

A boat taking a penalty keeps clear of all others (rule 21.2, which the engine applies once her turn is clearly under
way, `rules.md` §9.3): when the engine reports a boat she must keep clear of in `Warning` or `Breach`, or a contact
within 2 s, she breaks the turn off and the keeping clear of §7.2 takes over. The engine's tracker does not reset
while she keeps clear, so she goes on with the same turn as soon as the threat has gone and the next 3 s of the turn
are clear (before the tracker's 3 s pause runs out), and while broken off a keep-clear candidate that turns back
more than 15° against the turn (or tacks or gybes against it) costs 15 (§7.2: a reversal of more than 20° resets the
tracker). Once the tracker has reset, the turn starts again from the top once the checks above pass.

A pinned boat (§6.5) does not start a turn, and one in progress is given up: she gets off the object first.

While a penalty waits, the AI makes the conditions: before the start it leaves the parking and sails a broad reach
(`twa 100°`) on her present tack away from the line with the sails in until it can turn (not round onto starboard:
a big boat's loop through a gybe loses the way the turn needs); racing, it sails the reach above while speed pays,
and steers up to 15° away from the boat in the way (not above close-hauled). In a match race, when only the zones
hold the turn back and the boat is outside the zone of the mark she is heading for, she sails away from the marks
whose zones are in the way (the next and the last rounded, those within `3·Z`), on her present tack and not above
close-hauled, until the turn's circle is clear of them. A pre-start penalty is taken before the start
(`rules.md` §9.3), except in the last 20 s.

**Measured (WM-247, WM-248, WM-261, 2026-12-07).** In a sweep of 168 races the boats' time with a penalty pending
at 6 kn was 53 % turning, 13 % rounding and 11 % keeping clear; serving took 50 to 90 s from the incident (median).
Before the rule 21.2 change of `rules.md` §9.3, 168 of 172 rule 21.2 penalties came from tacks, roundings and
avoiding turns of boats with a penalty pending, not from their penalty turns. **Open**: light-air disqualifications
for late penalties stay far above 5 % in the bigger classes (penalties come when the boats are slow and in a crowd,
and a turn at 1 m/s takes a minute or more); see WM-247.
## 8. Bad air

The AI must escape bad air it actually gets, and the thresholds are set relative to the wind shadow model, so that the
behaviour triggers whatever the shadow's calibration.

- **Measure**: the deficit `d` (§3.3), smoothed 2 s.
- **Threshold**: `d_bad = 0.35 · d_peak`, where `d_peak` is the source boat's peak blanket loss:
  `blanket_depth` (or `blanket_depth_spinnaker` when the source flies a spinnaker) of its class
  (`wind_shadow.md` §2). With the reference 0.30, `d_bad ≈ 0.105`: the AI reacts in the inner part of a blanket
  (the loss exceeds it over roughly the first two thirds of the blanket's length, about 4 mast heights in a moderate
  breeze, on and near its axis) and in the first half of a backwind band (peak 0.20), not at its faint edges. Being
  relative to the model's own depth, the trigger keeps working if the shadow is recalibrated: with the deeper and
  longer blanket of WM-093 the factor 0.35 was checked against 0.45 (fewer triggers) and kept (§15.1).
- **Trigger**: `d ≥ d_bad` for 3 s continuously, the source boat (the boat `j` with the largest loss
  `shadow(j, x, y)` at the AI's position, `wind_shadow.md` §7) is within `8·L`, and the AI is not inside a mark zone or in the last 10 s before
  the start. The source is the tick's (`EnvAtBoat::shadow_source`); where there is none for a moment (the smoothed
  deficit outlasts the loss at a blanket's edges) the last one seen stands in. The check runs on every leg, beats,
  runs and reaches, also close to the marks outside the zone.
- **Escape**, by leg type:
  - beat: tack, if the §4.4 manoeuvre checks pass, the other tack does not overstand, and no boat within `5·L` on
    the other tack would have to be ducked (rules check §7.3); otherwise **foot**: bear away 5° for up to 20 s to
    sail out below the shadow; if the source is to leeward and ahead (backwind), luff 3° instead to climb above it
    when there is clear water to windward;
  - run: gybe if the checks pass; otherwise head up 10° to cross out of the shadow cone on its edge;
  - reach: head up 10° if the boat to windward is the source, else bear away 10°.
- Level: Easy reacts after 6 s, Medium after 3 s, Hard after 2 s. (Hard also used to anticipate bad air when it scored a
  tack, from the other boats' predicted shadows; removed in WM-236 with no measurable loss, and with it the per-tick
  shadow snapshot it needed.)

## 9. Cover

- **Match race**: when the AI leads (`D_me < D_opp`, `race.md` §8.2) on a beat and the opponent is within `12·L`
  behind along the axis:
  - **tight cover** (opponent within `5·L`): keep her in the AI's shadow: when she tacks, tack within 2 s (if the §4.4
    checks pass) so both are on the same tack with the AI ahead and to windward;
  - **loose cover** (farther): stay between her and the mark: when she has been on the other tack for 10 s, tack.
  - On a run the leader gybes to stay between the trailing boat and the leeward mark and out of her shadow.
  - Cover yields to laylines (never overstand to cover) and to rules avoidance.
- **Fleet races**: no cover. (Hard used to cover the nearest boat behind on the last beat and, leading a group, to halve
  its corridor; removed in WM-236: over 150 mixed-level races Hard placed no better with it, 3.21 against 3.11.)

## 10. Manoeuvre execution

- **Tack**: target heading = the new tack's VMG heading; the helm goes to `h = ±0.6` (a smooth tack: hard helm
  bleeds speed, `boat.md` §4 rudder drag) and holds it until `|twa|` passes 20° on the new tack, then settles on the new heading. Entry speed below 0.6 × target: the AI first
  sails 5° lower for up to 8 s (unless forced). If the boat stops head to wind (in irons: speed < 0.5 m/s and
  `|twa| < 25°` for 3 s), it puts the tiller over to fall off on the new tack with sails let fly for 2 s.
- **Gybe**: controlled rate: helm for a turn rate of 15°/s (radius law of `boat.md` §5.9); the sails follow on
  auto-trim (`sails.md` §5).
- **Brake**: let fly and head up to `|twa| = 40°`.
- **Rounding**: as §6.1.

## 11. Helm and trim

- **Heading controller**: target turn rate `r* = clamp(wrap_pi(ψ_target − ψ) / T_h, −r_max, r_max)`, `T_h = 1.2 s`,
  `r_max = |v| / turn_radius_full`. Helm from the inverse of the radius law (`boat.md` §5.9): for `|r*| > 0`,
  `R* = |v| / |r*|`, `|h| = min(1, (turn_radius_full + turn_radius_offset) / (R* + turn_radius_offset))`,
  `h = sgn(r*)·|h|` (reversed in sternway), plus a damping term `−K_r·(turn_rate − r*)` with `K_r = 0.5 s/rad`,
  clamped to [−1, 1]. Unless forced, `|h|` is limited to the largest value whose rudder drag (`rudder_drag_luff` /
  `rudder_drag_bear` at the present speed) is at most 0.1 m/s² (never below 0.25, so the boat can always turn), so the
  AI steers as gently as a good helm. The actual helm follows `h_cmd` at `helm_rate` in the physics.
- **Heading hold**: the boat turns with the helm centred (weather helm and fall-off, `boat.md` §5.9: a wm7 under jib
  in 16 kn at TWA 100° turns at about 5°/s; a spinnaker close reaching pulls the bow away; an overpowered kite
  broaches), and it answers the helm with its yaw inertia (`yaw_time`), so the controller adds
  an integral term: `I += tack·(r* − turn_rate)·DT` (per second of turn-rate error, only with `|v| > 0.3 m/s`),
  clamped to ±0.6, and the helm gets `+ tack·I` (reversed in sternway). It is kept relative to the tack because the
  balance of the sail plan flips with it; the tack here is the side the sails are on (`−sgn(β_main)` with the boom
  out 10° or more, else `sgn(twa)`), which running by the lee is not the side of the wind (`sails.md` §5.4). Taken
  from the wind, the bias flipped every time the wind crossed the stern on a dead run and kicked the helm, and the
  heading swung ±4° at 7°/s, enough to throw the boom across (WM-237).
- **Trim**: `auto_trim` is always on for AI boats (`boat.md` §2): the sails sit at their optimum (`sails.md` §5.2).
  The level does not add trim errors (the `performance_scale` represents crew quality).
- **Let fly**: used for braking (start, room at marks, avoidance "slow").
- **Output**: the input frame for the next tick (`networking.md` §4.1 fields), identical in form to a human's.

### 11.1 Finished boats

After finishing, an AI boat is sailed by the finished-boat autopilot of `race.md` §6.2: to the point `5·L` beyond the
finish line's middle and `2·(i + 1)·L` along it (`i` = her finishing place), where she stops (luffed to `twa 50°`,
sails let fly, the spinnaker dropped: a kite let fly is held at its fully eased angle and still draws on a reach,
`sails.md` §5.3) while within `2·L` of the point. Once she has lost her way there (under 1 m/s), she stays stopped
while she creeps on (a boat luffed with her sails let fly still makes about 0.2 m/s), until she is more than `4·L`
from the point, when she sails back to it; without this margin she would creep out of the `2·L` circle and sail a
loop back to it about once a minute. It keeps doing so after the race has closed. A ghost that did not finish (retired, disqualified)
and any boat still sailing when the race closes stop where they are. `AiSkippers::add_autopilot` gives a human boat
(offline) only this autopilot: it steers her from her finish on and never before.

## 12. Easy starts and mistakes

The AI is predictable by design; the levels (§13) change speed and the precision of timing and tactics, not whether it
obeys the rules. It does not make deliberate rule mistakes. When it does get a penalty (it misjudged), it serves it like
anyone else.

## 13. Levels

Three levels: **Easy**, **Medium** and **Hard** (owner decision, 2026-12-06: only these three settings).

| Parameter | Easy (0) | Medium (1) | Hard (2) |
| --- | --- | --- | --- |
| **`performance_scale`** | **0.90** | **1.00** | **1.04** |
| Start error `e_start` (s), `rng_range` in stream 16 | +1 … +6 | 0 … +2.5 | −0.3 … +0.5 |
| Start spot spread | 0.9 | 0.6 | 0.35 |
| `T_final` (s) | 35 | 30 | 22 |
| Overstand margin `M_lay` | 3·L | 2·L | 0.5·L |
| Shift thresholds `h_up` / `h_dn` | off | 10° / 15° | 5° / 8° |
| Tack cooldown `T_cool` | 30 s | 20 s | 12 s |
| Keep-clear horizon `H_avoid` | 6 s | 5 s | 3.5 s |
| Rounding clearance `c_lvl` | 1.5·B | 1.0·B | 0.4·B |
| Bad-air reaction | 6 s | 3 s | 2 s |
| Covers (match races) | no | yes | yes |
| Stream and trend margin `m` (§4.7) | off | 2 % | 0.6 % |

- **Easy** is a club crew in a slower boat: late, cautious starts, wide roundings, no shift play. A newcomer can beat
  it once the boat handling is learned.
- **Medium** sails the same boat as the player (`performance_scale` 1, as every human boat): sound starts, plays the
  big shifts and the stream. A player who sails cleanly and picks the shifts beats it.
- **Hard** is a sharp crew 4 % quicker through the water: punctual starts, tight laylines and roundings, plays the
  small shifts, covers in a match. Only a very good race beats it.
- The rows are the old Easy, Intermediate and Pro rows unchanged (the two in between were too close to tell apart:
  Expert's speed was 1.025 against Pro's 1.04, its other rows halfway between; a fourth step added choice without a
  difference a player could feel). **Old values map** to the new levels: 0 (Easy) → Easy, 1 (Intermediate) →
  Medium, 2 (Expert) and 3 (Pro) → Hard; by name `easy` → Easy, `intermediate` → Medium, `expert` and `pro` →
  Hard. Saved settings, race history, scenario files and the C API read old values that way (`menus.md` §1,
  `data_format.md`); anything else falls back to Medium.
- The race layer sets the AI boat's `performance_scale` (`boat.md` §2, §5.8: it multiplies the target speed of
  every config at every angle) to the level's value at spawn, for the whole race (`race.md` §3.5). It is the main
  difference between the levels, and the only physical one. It does not depend on anything that happens in the race.
- The other rows shape decision quality (timing, margins, shift play). A lobby may set **"speed only"** levels, which
  use the Medium row for every level and keep only `performance_scale`.
- Online, AI fill boats get the level matched to the lobby (`networking.md` §12). Human boats always have
  `performance_scale = 1`.

## 14. Replacing a disconnected human

When a human loses the connection during a race, after 3 s their boat is sailed by an AI at Medium decisions
with the boat's existing `performance_scale` of 1.0 until the player reconnects (`networking.md` §9); the result is shown
with an "AI" mark. The AI takes over the current state as is (including pending penalties and OCS).

## 15. Telemetry and tests

Every AI records per race: tacks, gybes, penalties received, OCS, tactic activations by kind
(`None, Start, Rounding, KeepClear, Emergency, BadAir, Cover, Shift, Pressure, Layline, Corridor, PenaltyTurn, Land`;
`Pressure` now marks the stream and trend trigger of §4.7),
time stuck (speed < 0.3 m/s for > 5 s after the start), and the minimum hull gap to any boat.

Headless acceptance tests (on the default course, 10 AI boats at Medium unless said, 5 seeds):

- every boat finishes; no boat is stuck for more than 20 s in total;
- average penalties per boat per race ≤ 0.4, contacts per race ≤ 1;
- OCS rate: Hard < 5 % of starts, Easy < 15 %; average start delay after the gun: Hard < 2 s, Easy 3–8 s;
- tacks per boat on a 1 nm beat between 3 and 14;
- **bad air triggers** at least 2 times per boat per race on average, and the boats that trigger have a lower average
  deficit 20 s later than at the trigger;
- **cover**: in a match race (two Hard boats, 5 seeds) the leader on a beat covers at least once per race;
- level separation: in a mixed fleet the average finishing order is monotonic in level, and with "speed only" levels
  the finishing time ratios follow the `performance_scale` values within 3 %;
- scenario tests: port boat ducks a starboard boat; AI does not tack into a starboard boat's path within 3 L; AI gives
  room to an inside boat at the windward mark; AI with right of way holds course while a give-way boat ducks; AI
  escapes a boat's shadow on a beat by tacking and, with a boat on its hip on the other tack, by footing.

### 15.1 Where the tests are, and what they measure now

The fast checks and the scenarios run in `core_tests` (`core/tests/test_ai.cpp`): the level table, the polar
tables, a lone boat sailing the default course clean, the memory block (§16) saved and loaded mid-race and in the
sequence continuing bit for bit and rejected when damaged or of another tick, projected finishes and the
finished-boat autopilot, and the scenarios above (duck, hold course, no tack into a starboard boat's path, escape a
shadow by tacking and by footing). The mark-room scenario is covered by the fleet runs only so far.

The fleet runs are a separate test, `ai_races` (`core/tests/test_ai_race.cpp`, ctest label `ai_long`, about half
a minute): `ctest --test-dir core/build -L ai_long` runs them, `-LE ai_long` leaves them out. They print their
measurements. Measured on the default course (11 kn, stable shifts), with the decisions staggered by boat (§1,
WM-102; the runs before it, all boats deciding on even ticks, in brackets where they differ):

| run | measured | spec target |
| --- | --- | --- |
| 10 Intermediate, 5 seeds | 96 % finish (the rest DSQ) [94 %]; 0.66 penalties/boat [0.64]; 5.4 contacts/race [3.8]; stuck ≤ 22 s [18 s] | all finish; ≤ 0.4; ≤ 1; ≤ 20 s |
| same | bad air 2.4 triggers/boat [3.3], deficit 0.14 → 0.04 twenty seconds later (93 % lower) | ≥ 2, lower |
| every level, 10 boats, 2 seeds | 85–100 % finish [90–95 %]; OCS 0–5 % [0–15 %]; mean start delay 18–30 s [14–19 s] | Pro OCS < 5 %, delay < 2 s; Easy < 15 %, 3–8 s |
| 1 nm beat, 10 boats | 4.2 tacks/boat [5.1] | 3–14 |
| match race, 2 Expert, 5 seeds | the leader covers in every race (2–7 activations), no penalties or contacts, both boats finish every race (before WM-126 a boat of seed 5 lay pinned on the committee boat to the end) | ≥ 1 |
| mixed fleet (2 per level, 3 seeds) | mean place Easy 7.3, Intermediate 3.5, Expert 3.8, Pro 3.3 [6.3, 5.5, 4.0, 2.3] | monotonic |
| speed only (same) | mean place Easy 7.2, Intermediate 4.3, Expert 3.3, Pro 3.3 [7.2, 3.5, 2.8, 4.7]; mean finish times 733 / 666 / 626 / 629 s [737 / 614 / 616 / 657]: since WM-095 the ratios do not follow `performance_scale` (before: within 2.5 %), the six races are dominated by start delays and a few penalties | within 3 % |

After WM-128 (the centred rudder's drag charged once, in the polar; course objects passed without holding a course
into them or tangents through the wind, §6.4, §7.4; a rounding the stream sets onto the mark handled as a collision
course; the match-race cover ahead of the strategy triggers, §4.4), same runs and seeds: 10 Intermediate 98 % finish,
0.44 penalties/boat, 2.8 contacts/race, stuck ≤ 15 s, bad air 1.2 triggers/boat (0.14 → 0.03, 98 % lower); every
level 95–100 % finish, OCS 0–5 %; 1 nm beat 4.5 tacks/boat; the match leader covers in every race (1–8
activations); the Solent fleets stuck ≤ 10 s (before: up to 33 s, and boats pinned on the offset mark by the flood).

These few races move a lot with any change of timing. Over 140 races of the 10 Intermediate fleet (`AI_SCENE=1
AI_FLEET=1 AI_LEVEL=1`, seeds 100 to 239) the stagger is neutral: 4.20 contacts/race against 3.91 unstaggered
(difference 0.29, standard error 0.32), 0.63 penalties/boat against 0.60, 78 DSQ against 73; over 40 races each of
Expert and Pro fleets the same (contacts 5.2 / 5.0 and 4.3 / 4.8, penalties 0.72 / 0.72 and 0.62 / 0.67).

The assertions of `ai_races` hold the measured level (finish ≥ 80 %, ≤ 1.3 penalties/boat, ≤ 6 contacts/race,
bad air ≥ 1.0 and lower 20 s later, every level ≥ 70 % finish, tacks 3–14, cover in every match and nine of the
ten match boats finished, Easy behind Pro).
**Open**: the penalty and contact targets, the start delays (a lone boat starts within 1–9 s; in a fleet the
crowd at the line and pre-start penalties make the mean 13–25 s) and strict level order in a mixed fleet are not
met yet. Most remaining penalties come from crowds at the line and the windward mark; the disqualifications left
are boats that do not complete a penalty within the 120 s (`rules.md` §9.4), usually because the crowd at the
windward mark keeps the turn's circle blocked until the urgent phase and the urgent turn then stalls.

**Gybing on a run, heavy boats (WM-237).** A wm21 fleet gybed its boom all the way down a run in a breeze: its
VMG angle is a dead run from 14 kn, and the sails changed sides every time the wind crossed the stern (up to 18
crossings on one leg with no gybe decided), while the heading controller's integral, signed by the wind's side,
kicked the helm at each crossing and kept the heading swinging. With the sails held by the lee (`sails.md` §5.4),
the integral signed by the sails' side (§11) and the measured manoeuvre cost (§3.1) the worst legs have 3 to 6
crossings, roundings included; the table and the light classes' numbers are in `boat.md` §7.3 (count per leg from
the `mb` column of `AI_TRACE`, the main's angle). Over 200 `match7` races 393 / 400 boats finished against 394
before, 80 `fleet7` 774 / 800 against 782, 80 `fleet12` 727 / 800 against 732 (contacts and penalties within the
noise). The match test of `ai_races` now asks for nine of the ten boats to finish (seed 1 leaves a boat on the
windward mark after three touches; over 200 races about 1.5 % of the boats do not finish).

**Rules to the 2025-2028 RRS (WM-095), before and after** (same runs and seeds; "late" counts the penalties not
taken in time: before, each added a `44.1-late` penalty, after, each disqualifies):

| run | before (45 s deadline, zone ban, late = +1 penalty) | after (120 s from the incident, turns anywhere, late = DSQ) |
| --- | --- | --- |
| 10 Intermediate, 5 seeds | 43/50 finish, DSQ 7; 1.00 penalties/boat; late 6; 4.6 contacts/race | 47/50 finish, DSQ 3; 0.64 penalties/boat; late 4; 3.8 contacts/race |
| Easy, 2 seeds | 20/20, DSQ 0; 0.60; late 2; 4.5 | 19/20, DSQ 1; 0.75; late 2; 8.0 |
| Intermediate, 2 seeds | 19/20, DSQ 1; 0.75; late 2; 5.5 | 19/20, DSQ 1; 0.65; late 2; 3.0 |
| Expert, 2 seeds | 18/20, DSQ 2; 0.90; late 3; 2.5 | 18/20, DSQ 2; 0.85; late 2; 3.0 (one boat pinned at the windward mark for 118 s, seed 22) |
| Pro, 2 seeds | 19/20, DSQ 1; 0.70; late 3; 4.5 | 19/20, DSQ 1; 0.80; late 2; 8.0 |
| 1 nm beat, 2 seeds | 17/20, DSQ 3; 0.70; late 4; 5.0 | 19/20, DSQ 1; 0.55; late 2; 6.0 |
| match race, 5 seeds | no penalties, no contacts | no penalties, no contacts |
| mixed fleet, mean place by level | 7.5 / 4.0 / 3.5 / 3.0 | 6.3 / 5.5 / 4.0 / 2.3 |
| speed only, mean place by level | 6.0 / 4.8 / 4.0 / 3.3 | 7.2 / 3.5 / 2.8 / 4.7 |
| full AI race (`core_long`, seed 33) | 6/10 finish | 9/10 finish |

**Current, a trending wind and the venues (WM-111).** `ai_races` also races ten Intermediate boats at the Solent on
its own conditions with the tide forced to a strong flood, a strong ebb and slack (seeds 1 and 2 each): at least
80 % finish, nobody stopped for more than 60 s, at most one windward approach in five overstood by more than 10 s
and at most 8 s overstood per approach on average, and the beats lean further to the left (the shore, out of the
stream) in the flood than in the ebb. The windward approach measure: from a boat's last tack to the mark, the time
sailed more than 10° freer than her own median close-hauled TWA on that leg, farther than `3·L` from the mark.
Measured over 80 seeds each (10 Intermediate boats, `AI_VENUE=<venue> [AI_TIDE=flood|ebb|slack]`), before and after:

| venue | finished | DSQ/race | winner (s) | boats stopped > 60 s (races) | overstood s/approach (> 10 s) | beats' side |
| --- | --- | --- | --- | --- | --- | --- |
| Solent flood | 92.0 → 92.1 % | 0.80 → 0.78 | 1174 → 1134 | 17 → 14 (longest 129 → 132 s) | 1.6 (5 %) → 2.4 (9 %) | +49 → +99 m |
| Solent ebb | 94.4 → 97.6 % | 0.50 → 0.21 | 803 → 796 | 15 → 6 (longest 1101 → 93 s) | 5.5 (12 %) → 5.3 (10 %) | +39 → +35 m |
| Solent slack | 94.9 → 94.0 % | 0.51 → 0.60 | 915 → 915 | 2 → 1 | 3.4 (14 %) → 3.1 (12 %) | +58 → +60 m |
| Solent, drawn tide | 92.1 → 92.6 % | 0.76 → 0.68 | 926 → 918 | 11 → 8 (longest 481 → 118 s) | 3.3 (8 %) → 3.6 (10 %) | +49 → +59 m |
| Fremantle | 95.9 → 95.8 % | 0.41 → 0.42 | 1038 → 1039 | 4 → 6 | 2.4 (6 %) → 2.8 (7 %) | +55 → +68 m |
| Trieste (200 seeds) | 96.3 → 96.3 % | 0.37 → 0.36 | 981 → 987 | 19 → 11 | 2.7 → 2.7 | +43 → +43 m |
| Garda | 95.1 → 95.2 % | 0.46 → 0.45 | 742 → 742 | 3 → 3 | 2.9 → 2.9 | +47 → +47 m |

The flood's start had boats in irons behind the line (the current correction solved at their own low speed turned
them into the wind): mean start delay 76 → 27 s. Open: in a strong stream a boat that touches the windward mark can
still lie pinned on it for up to about two minutes before she gets clear (§6.5); a stream setting the fleet over the
line still gives OCS 13 % of starts in the ebb (no current: 4 %).

**Pinned and stuck boats, and the AI's cost (WM-126, WM-130).** On main before WM-126, match seed 5 of `ai_races`
left a boat pinned on the committee boat for the rest of the race: after rounding the leeward mark (60 m below the
line) she beat up through the line on port, bore away to pass below the committee boat and was held to 5° turns by
the hold-course rule (§7.4) against the other boat, so she sailed into its side; other seeds tacked onto starboard
just beside it and then bore away across its stern into it. Once against it with no way on, nothing the old escape
(a hard helm towards the heading away) did could free her. Over 400 seeds of each run (`AI_REL`, below; the wind
8, 11, 15 or 19 kn by seed; "pinned" = racing, in contact with an object, under 0.3 m/s over the ground), main with
the heel model and WM-119's fixes (2026-10-15) -> with the changes of §6.4, §6.5, §7.3, §7.4 and §7.6 as well:

| run (400 races, `big` 200) | finished | DNF | DSQ | races with a boat pinned > 30 s | pinned s/race | mark touches/race |
| --- | --- | --- | --- | --- | --- | --- |
| `match7` (2 Expert wm7, match course) | 779 → 794 of 800 | 15 → 0 | 6 → 6 | 20 → 0 | 32.3 → 0.1 | 0.35 → 0.29 |
| `match12` (2 Expert wm12) | 770 → 781 of 800 | 17 → 8 | 13 → 11 | 20 → 1 | 27.9 → 2.1 | 0.40 → 0.40 |
| `fleet7` (10 wm7, levels mixed) | 3855 → 3842 of 4000 | 4 → 12 | 141 → 146 | 27 → 19 | 7.0 → 5.7 | 1.08 → 1.06 |
| `fleet12` (10 wm12, levels mixed) | 3536 → 3544 | 63 → 49 | 401 → 407 | 16 → 12 | 5.1 → 3.2 | 0.99 → 0.80 |
| `mixed` (10, both classes and all levels) | 3757 → 3740 | 32 → 37 | 211 → 223 | 16 → 8 | 6.3 → 2.4 | 0.83 → 0.79 |
| `big` (16 Intermediate wm7) | 2961 → 2983 of 3200 | 9 → 10 | 230 → 207 | 29 → 21 | 17.3 → 12.7 | 2.65 → 2.38 |

Contacts and penalties per race are unchanged within the noise. The Solent tide over 42 seeds each: slack 404 → 412
of 420 finished (DSQ 16 → 8), flood 414 → 416, ebb 403 → 403; the windward approaches overstood by more than 10 s
7.8 → 7.8 % (slack), 6.5 → 6.0 % (flood), 10.7 → 11.7 % (ebb). (Against main before the heel model the match runs
went 777 → 798 and 764 → 781 finished, pinned races 51 → 1 and 28 → 0.) **Open**: fleet boats are still pinned for
more than 30 s in about one race in thirty: nearly all of them near head to wind against a buoy (the windward mark in
a crowd after a keep-clear luff, the pin end just after the start, the offset mark) or against the finish mark boat,
where they have lost all way before the escape starts; most of the fleet DSQs are penalties not served in time
(`44.2-late`), many of them by such boats. Keeping the start spots 1.5 L from the line's
ends was tried and dropped (measured worse).

**A stronger wind shadow (WM-093), before and after.** The blanket went from 0.22 deep over 3 mast heights to 0.30
over 6 (`wind_shadow.md` §1.1), with the AI unchanged. `ai_races` (5 seeds, as above): 10 Intermediate 47 → 48 of
50 finish, 0.60 → 0.48 penalties/boat, 3.6 → 3.0 contacts/race, stuck ≤ 9 → 0 s, bad air 2.2 → 3.2 triggers/boat
(deficit 0.145 → 0.042 twenty seconds later, before; 0.202 → 0.079 after); every level 95–100 % → 85–100 % finish,
OCS 0–10 % → 0–5 %; 1 nm beat 4.2 → 5.2 tacks/boat; the match leader covers in every race (1 to 5 → 1 to 8
activations); mixed fleet mean place Easy 7.3 → 6.8, Intermediate 4.5 → 5.0, Expert 2.6 → 3.3, Pro 3.7 → 3.0. The
dev sweeps over more races (`AI_STATS=first,count` races the 10-boat fleet of these runs at `AI_LEVEL`, and also
prints the contacts and penalties before the gun and in its first minute; `AI_REL` as below, winds 8 to 19 kn):

| run | finished | DSQ | penalties/boat | contacts/race | before the gun: contacts, penalties per race | bad air triggers/boat (deficit at → 20 s later) | tacks/boat |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Intermediate, 200 races | 95.8 → 96.2 % | 84 → 77 | 0.42 → 0.47 | 2.65 → 2.85 | 0.76, 0.90 → 0.78, 0.95 (to 60 s after the gun) | 1.7 → 3.1 (0.143 → 0.044; 0.195 → 0.065) | 6.9 → 7.1 |
| Expert, 100 races | 96.0 → 94.5 % | 40 → 55 | 0.49 → 0.53 | 2.91 → 3.60 | 0.61, 0.74 → 0.79, 0.92 | 3.4 → 5.9 (0.140 → 0.041; 0.191 → 0.063) | 8.8 → 9.0 |
| Pro, 200 races | 96.1 → 95.5 % | 78 → 91 | 0.46 → 0.52 | 2.96 → 3.26 | 0.86, 0.92 → 1.00, 1.16 | 2.9 → 5.3 (0.141 → 0.039; 0.189 → 0.059) | 8.7 → 8.9 |
| `mixed`, 200 races | 1871 → 1883 of 2000 | 120 → 101 | 0.47 → 0.50 | 5.8 → 5.7 | | | |
| `match7`, 100 races | 198 → 199 of 200 | 2 → 1 | 0.25 → 0.26 | 0.20 → 0.18 | | | |

The bad air guard works as before: the triggers nearly double (the blanket is twice as long and deeper), the
deficit is a third of the trigger's 20 s later in both, tacks per boat barely change, and the Intermediate fleet
(no anticipation) tangles no more at the start. The Expert and Pro fleets get about 0.15 more contacts and 0.2
more penalties per race before the gun (Pro, by rule: 11 31 → 48, 21.2 21 → 31, 10 72 → 80 over 200 races). The
guard is not the cause: with `d_bad = 0.45·d_peak` (fewer triggers) Pro is no better (3.74 contacts/race, 1.57
penalties before the gun and in its first minute against 1.47); with no bad-air reaction before the gun (1.05, 1.28
before it) or no anticipation before the gun (1.00, 1.16) neither. It is the parked and approaching boats sailing
in each other's longer blankets. A boat with her sails let fly then cast the full shadow; since WM-221 a luffing
sail plan casts a quarter of it (`wind_shadow.md` §1.1 Trim), see below. `match7` seed 5 had a boat pinned on an object for 278 s (before: none over 63 s), the open case of §6.5; the
skippers' mean cost per tick rose from 5.7 to 6.1 µs (`mixed`).

**A luffing sail plan casts a weaker shadow (WM-221), before and after**, the AI unchanged, the same dev sweep
(`AI_STATS`, 10 boats at one level, winds 8 to 19 kn; the four levels Easy, Intermediate, Expert and Pro as they
are on this branch). Before the gun the bad air triggers halve at both levels (the parked fleet luffs at the line);
Pro tangles less before the gun, Expert no less: its pre-start penalties are mostly port and starboard and tacking
calls (rules 10 and 13), not boats slowed in a blanket.

| run | finished | penalties/boat | contacts/race | before the gun: contacts, penalties per race | bad air triggers before the gun / after it, per race |
| --- | --- | --- | --- | --- | --- |
| Expert, 300 races (seeds 1 to 300) | 96.5 → 96.6 % | 0.41 → 0.44 | 2.59 → 2.76 | 0.83, 0.92 → 0.81, 0.92 | 2.72 / 9.04 → 1.41 / 7.54 |
| Pro, 200 races (seeds 1 to 200) | 96.2 → 96.6 % | 0.46 → 0.43 | 2.71 → 2.53 | 0.82, 1.05 → 0.64, 0.95 | 3.08 / 7.13 → 1.59 / 6.33 |

Against the WM-093 "before" figures (Expert 0.61, 0.74; Pro 0.86, 0.92, other seeds and an older fleet) Pro is back
and Expert is not. **Open**: Expert pre-start contacts.

The runs sail with the helm balance off, the game's default (`boat.md` §2; `AI_WH=1` turns it on for a run). After
WM-202 (the pinned escape without it, §6.5), the same runs and seeds off / on: 10 Intermediate 98 % / 98 % finish,
0.24 / 0.60 penalties per boat, 1.8 / 3.0 contacts per race, stuck ≤ 6 / 22 s, bad air 1.6 / 1.9 triggers per boat;
mixed fleet mean place Easy 7.1 / 7.3, Intermediate 4.1 / 4.4, Expert 3.6 / 4.2, Pro 3.3 / 2.2, finishers' mean
times within 2 %; 1 nm beat 5.2 / 5.0 tacks per boat; the match leader covers in every race (1 to 5 / 2 to 6
activations), 6 / 1 penalties over the five races; the Solent fleets stuck ≤ 27 / 0 s in the flood, 12 / 8 s in the
ebb, 23 / 19 s in the slack, 56 / 58 of 60 finish. The boats sail about as well either way; the few races move with
any change of timing, as above.

The keep-clear evaluation (§7.2) takes the candidate held from the last decision first and the others in the order
of a lower bound of their cost; it makes the same choice as evaluating all of them, and halves the AI's time:
`PERFORMANCE.md` ("AI skippers alone") has the numbers.

Development runs (skipped unless asked for, in `test_ai_race.cpp`): `AI_SCENE=1` races the game scene's fleet (6
Expert wm7, 12 kn from 0°, the default shifts) over `AI_SEEDS=first,count` and prints per seed the first-mark
roundings, mark touches, penalties, DSQs, finishes and OCS boats; `AI_FLEET=1` switches to the fleet of the runs
above, `AI_WM12=1` to a mixed wm7 and wm12 fleet, `AI_TRACE` writes a CSV of every boat every 0.5 s (with the reason
of the last manoeuvre and why a penalty turn waits), `AI_VENUE=<venue>` races a venue on its own conditions over
`AI_SEEDS` (with `AI_TIDE`, `AI_N`, `AI_LEVEL`, `AI_MIXED`) and prints the windward approaches and the beats' side,
`AI_REL=fleet7|fleet12|mixed|match7|match12|big|bigmix` with `AI_SEEDS` prints per race the finishes, DNF, DSQ,
the longest stuck and pinned times, contacts, penalties, touches and the skippers' cost per tick (mean, percentiles,
worst), `AI_PIN=<t>` (with `AI_REL`, `AI_FLEET` or `AI_VENUE`, `AI_SEED`, `AI_PIN_B`, `AI_PIN_SEQ`, `AI_PIN_V`) replays a race
to race time t and sails one boat on fixed controls from there (how a pinned boat can get free; `AI_PIN_LOG=1` on any
run lists the pinned episodes to probe), and `AI_SNAP=<dir>` resumes a race the game saved (the world
snapshot and the skippers' block, `world.bin` and `ai.bin`, boat 0 the player) instead of creating one, so a
failure seen in the game scene is replayed in the core.

**Three levels, every class, and the rework of WM-236 (2026-12-06).** Measurements before WM-236 above name the four
old levels (Easy, Intermediate, Expert, Pro); Intermediate is now Medium and Pro is Hard (§13). The sweep `AI_REL`
now covers every class (`fleet<c>`: ten boats of class `wm<c>`, the three levels in turn) and prints the penalties by
rule and the mean place by level; `big` is 16 Medium wm7, `match7` / `match12` two Hard boats, the venues ten boats
of the three levels in turn (`AI_VENUE=<venue> AI_MIXED=1`). 200 races each, main (with the levels mapped: Easy,
Intermediate, Pro) → this branch:

| run (200 races each) | finished | DNF | DSQ | races with a boat pinned > 30 s | contacts/race | penalties/race | mark touches/race |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `fleet7` | 97.8 → 98.3 % | 2 → 0 | 42 → 33 | 4 → 1 | 6.35 → 6.24 | 4.12 → 4.41 | 0.65 → 0.71 |
| `fleet9` | 94.0 → 97.7 % | 5 → 3 | 116 → 44 | 3 → 0 | 3.86 → 3.93 | 4.51 → 4.57 | 0.52 → 0.53 |
| `fleet10` | 94.3 → 96.4 % | 6 → 1 | 107 → 71 | 4 → 5 | 6.22 → 6.18 | 5.37 → 5.49 | 0.68 → 0.76 |
| `fleet12` | 92.5 → 94.9 % | 10 → 7 | 141 → 95 | 3 → 9 | 6.17 → 6.75 | 5.62 → 6.62 | 0.61 → 0.78 |
| `fleet16` | 87.8 → 91.5 % | 25 → 12 | 218 → 158 | 1 → 6 | 10.39 → 10.82 | 7.50 → 8.52 | 0.61 → 0.74 |
| `fleet21` | 61.7 → 77.0 % | 17 → 26 | 749 → 434 | 2 → 1 | 11.37 → 12.93 | 10.23 → 12.69 | 0.29 → 0.75 |
| `fleetc` | 95.5 → 96.3 % | 16 → 11 | 75 → 63 | 29 → 17 | 11.79 → 11.06 | 5.93 → 5.20 | 1.50 → 1.28 |
| `mixed` | 94.9 → 96.7 % | 13 → 10 | 89 → 57 | 4 → 4 | 5.20 → 5.28 | 4.33 → 4.46 | 0.54 → 0.58 |
| `big` | 92.8 → 94.0 % | 3 → 1 | 226 → 191 | 8 → 5 | 8.14 → 8.23 | 11.15 → 11.79 | 1.63 → 1.41 |
| `match7` | 99.0 → 100.0 % | 1 → 0 | 3 → 0 | 0 → 0 | 0.13 → 0.13 | 0.56 → 0.44 | 0.37 → 0.23 |
| `match12` | 98.5 → 97.8 % | 4 → 6 | 2 → 3 | 0 → 0 | 0.27 → 0.16 | 0.68 → 0.52 | 0.49 → 0.42 |
| Solent flood | 99.1 → 99.5 % | 1 → 0 | 17 → 11 | 1 → 5 | 3.62 → 3.75 | 2.27 → 2.74 | – |
| Solent ebb | 99.1 → 98.8 % | 0 → 0 | 18 → 24 | 10 → 12 | 5.04 → 4.70 | 4.18 → 3.86 | – |
| Solent slack | 99.5 → 99.2 % | 0 → 0 | 11 → 16 | 2 → 3 | 4.81 → 4.51 | 3.65 → 3.45 | – |
| Fremantle | 98.5 → 99.2 % | 0 → 1 | 29 → 15 | 2 → 4 | 7.73 → 7.20 | 4.66 → 4.03 | – |

What changed, by cause found in the traces:

- **Big boats' penalties** (wm21, wm16): most disqualifications were penalties never turned in time (`44.2-late`):
  a wm21's 360 takes 24 to 50 s, the turn waited for the whole circle to come clear of a fleet of 21 m boats, and the
  urgent phase began only 45 s before the deadline. Urgency now follows the boat's own turn time, the clear-water
  test is the turn's own track, either direction counts in a fleet, a turn breaks off when it would foul (rule 21.2)
  and never starts from rest or beside a mark (§7.6). wm21 finishes 61.7 → 77.0 %; it still collects many penalties
  (most by rule 21.2 and 10/11 in the crowd) and the extra boats still racing reach the time limit more often (DNF).
- **Catamaran on the gate**: a layline gybe at 8 m/s was predicted on a tighter, faster arc than the helm sails, so
  the boat swept onto the gate buoy and stopped dead, running, where no control frees her. Gybe arcs are now
  predicted at the gybe's rate and manoeuvres keep a speed-scaled clearance from course objects (§7.3).
- **WM-228** (stopped head to wind with the mark on the lee bow): the "pinch and let fly" fallback held her at
  0.5 m/s beside the mark until the drift put her on it; no let fly with the mark to leeward (§6.4). The `ai_races`
  fleet passes again (stuck ≤ 15 s on seeds 1 to 5, was 670 s).
- **WM-091**: a racing boat past the layline whose leg turned into a reach tacks instead of looping (§4.2).
- **Removed** (measured over 150 mixed-level wm7 races each, Hard's mean place with the feature on 3.21, off:
  reading the water 3.10, bad-air anticipation 3.16, fleet cover 3.11; the gate's lifted-tack bonus never changed a
  choice): reading the water, anticipation (and with it the per-tick shadow snapshot the skippers built for every
  boat), fleet cover and the gate bonus. The match-race cover stays.
- **Tried and dropped**: a stricter progress test and a stream-first order for the pinned escape (§6.5): measured,
  more boats stayed pinned in the tide (Fremantle 7 → 12, Solent flood 5 → 7 races), so the escape is as before.

**Open** (AC: no boat pinned over 30 s is not met): about one race in thirty still has a boat pinned for more than
30 s: 72 races of 3000 against 73 before (fewer with the catamaran, more with wm12 and wm16 and in the tide). The
traces show two physical traps the AI cannot leave once in them: a boat stopped against a buoy with the wind or a
stream pressing her onto it (no way, so no steering, and the mark's contact friction, `collisions.md` §4, eats any
drive along it; every fixed control was probed for 60 s, `AI_PIN`, without moving her), and a boat stopped head to
wind with the mark on her lee bow. Whether a buoy should be so sticky is a physics question for the owner.

**Buoys give (WM-245, 2026-12-06).** The owner chose the physics: a pressed buoy gives no impulse and the hull slides
along it and off it (`collisions.md` §4.3; a first touch still bounces, with mark friction 0.2). Races with a boat
pinned for more than 30 s, 40 seeds each (`AI_REL=fleet<c>` and `match12`, `AI_VENUE=solent AI_TIDE=ebb|flood`),
before → after: fleet7 0 → 0, fleet9 0 → 0, fleet10 1 → 0, fleet12 2 → 1, fleet16 0 → 0, fleet21 0 → 0, match12
0 → 0, Solent ebb 2 → 0, Solent flood 1 → 0 (6 → 1 of 360 races). Finishers 3046 → 3046 of 3280 boats, contacts
and penalties within the noise. The one left (fleet12 seed 31) is
a boat stopped against a mark boat (a course object, which does not give) at 19 kn.

## 16. The skippers' memory in a snapshot

`conventions.md` §9.1 leaves the memory of the step-2 controllers out of the world snapshot and out of the tick
checksum: the AI runs only on the authoritative side, and clients never have its memory. The skippers keep it
themselves and serialise it as a **block of their own**, taken at the same moment as the world snapshot (between
ticks) and stored or sent next to it:

```
uint32 magic 0x49414D57 ("WMAI"), uint32 version = 6
uint32 tick (the world's next tick), uint64 race_seed, uint32 boat count of the world
list   AI boats, in the order they were added:
  int32 boat index
  every carried field of the per-boat state (ai_internal.h, AiSkippers::Boat) in declaration order: level,
    speed_only, autopilot_only, active; the RNG draw counters of streams 16 and 17 (§1); the wind filters; the
    manoeuvre, strategy (with the stream and trend routing of §4.7), start, rules, pinned (§6.5), bad air, cover,
    penalty and sail state; the outputs of the last decision
    (target heading, let fly, fixed helm, helm integral, tactic); the telemetry (§15) and the debug record; the
    finished-boat autopilot's stopped flag (§11.1)
  list bad air records (§15): uint32 tick, float deficit at the trigger, float deficit 20 s later
```

Encodings as `conventions.md` §9. The level parameters (§13) are rebuilt from the level and `speed_only`; the polar
tables and shadow classes are caches rebuilt from the world's performance data; the per-tick context is rebuilt
every step. `AiSkippers::save(writer, world)` writes the block; `AiSkippers::load(bytes, world, error)` goes into a
new `AiSkippers` after `World::load` of the same snapshot and before the next step, and rejects a block of another
tick, race seed or fleet, one that is truncated, has bytes left over or holds a value out of range. With both loaded,
the race continues with the same checksums, events and results as the run the snapshot was taken from (tested at
several ticks, `test_ai.cpp`, `test_ai_race.cpp`). A reconnect or resync (`networking.md` §9) needs only the world
snapshot; a server restart or a replay that continues AI boats needs both.
