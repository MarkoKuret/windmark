# Wind shadow

Every boat disturbs the air downwind of its sails. A boat sailing in that disturbed air gets less wind and a
header. This is the core of fleet tactics: covering, clearing your air, the safe leeward position, starting-line
positioning. The model is geometric and cheap: two zones per boat (blanket and backwind), evaluated from a per-tick snapshot, the
strongest one wins.

## 1. Zones

For a source boat `B`:

1. **Blanket**: the wind shadow of the sail plan, along `B`'s apparent wind, starting at its centre of effort.
   Long (about 6 mast heights in a moderate breeze), widening downwind, deepest about one mast height behind the
   sails and fading over the rest of its length. It exists on every point of sail: upwind it lies to leeward and behind, downwind it lies ahead of `B`
   (a boat running behind you steals your wind).
2. **Backwind**: upwind only, a band of disturbed air astern of `B`, angled a little to windward of its wake
   line, much shorter and weaker than the blanket. It is what makes sitting astern and to windward of a boat slow even
   outside its blanket, and it is why the safe-leeward position works: the boat to leeward and ahead puts the
   boat to windward and behind in its backwind.

A receiving boat in either zone gets a **speed loss** `l` (fraction of the wind speed) and a **header** `δ` (the
wind bent to follow `B`'s sails, heading boats on `B`'s tack).

### 1.1 Calibration: why these depths and lengths

The blanket is the wake of the sail plan. The air that has passed the sails has given up momentum (the sails' drag,
and the flow turned by their lift) and leaves bent along the leeches. Its speed deficit is largest in the near wake,
about one mast height behind the sails; downwind the wake mixes with the clean wind around it, so it widens and its
deficit fades. Racing practice and two-boat wind-tunnel and CFD studies of yacht interaction agree on the shape: the
disturbed air reaches 6 to 10 mast heights downwind, it costs a boat a large part of her wind within about 3 mast
heights, and beyond about 5 only a few per cent remain. The calibration follows that (reference values of §2,
moderate breeze, 8 m/s apparent wind, on the axis):

| behind the sails | 0 | 1 mast height | 2 | 3 | 4 | 5 | 6 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| loss `l` | 21 % | 30 % (peak) | 27 % | 20 % | 12 % | 3 % | 0 |

- **Depth** 0.30 (0.34 with a spinnaker, whose bigger, deeper sail plan sheds a wider and slower wake): a boat in
  the core of a blanket loses about a third of her wind. Her drive goes with the square of the wind, so at the peak
  she has about half of it; in a moderate breeze (a 7 m keelboat in 11 kn) that is about 13 % of boat speed and
  VMG upwind, plus the 3° header, and still a tenth of her wind at 4 mast heights. The earlier 0.22 over 3 mast
  heights cost about 9 % at the peak and nothing at all 3 mast heights back, so covering and bad air barely cost
  anything, which is not what racers know.
- **Length** (`length_coef` 9): the blanket ends about 6 mast heights downwind in a moderate breeze and 7.5 in a
  strong one (the far end of the 6 to 10 mast heights; the last few per cent are left out). The light-air
  shortening (`length_knee`) stays: there is less wind to disturb.
- **Peak** (`blanket_peak` 0.15): the deepest point stays about one mast height behind the sails, the near wake.
- **Width** (`blanket_spread` 0.10 per metre): a turbulent wake spreads at about a tenth of the distance it has
  travelled (a half-angle of about 6°). The wake keeps its momentum deficit while it spreads, so its depth falls as
  its width grows: with this profile depth × width stays within about a fifth of its value from 1 to 3 mast heights,
  then the wake mixes out.
- **Fade-in ahead** (`blanket_reach_up` 0.025): the upwash ahead of the sails is set by the sail plan, not by the
  wake, so it keeps its size (about 1.5 m for S): the fraction halves as the length doubles, and the safe-leeward
  geometry of §6 is unchanged.
- **Backwind** (`turb_depth` 0.20, `turb_length` 0.2): the flow turned by the sails right astern of the boat is a
  near-field effect of the sail plan and the hull, so it keeps its size (about 1.5 to 2 boat lengths: the fraction
  halves as the blanket doubles) and deepens in proportion to the blanket (0.15 / 0.22 ≈ 0.20 / 0.30). The safe
  leeward position bites as hard as the blanket.
- **Header** (unchanged): `header_coef · l`, so it grows with the deeper loss and reaches its 3° cap from 13 % loss,
  over the inner two thirds of the blanket.
- **Trim** (`luff_depth` 0.25, WM-221): the wake is the momentum the sails take from the air, so it goes with the
  work they do. Sails eased until they luff turn hardly any flow and drag little (on their sheets about
  `CD_luff` 0.06, flogging on free sheets about `CD_flog` 0.30, against a total force coefficient of 1.2 to 1.5
  trimmed, `sails.md` §6 `flog_drag`), and what is left is the windage of the rig, the hull and the shaking cloth. Both
  zones therefore scale with the drive the trim leaves (§3): a quarter of the trimmed depth with the sails on the
  wind line, the full depth trimmed, linear between. A boat that lets fly to kill speed, or lies head to wind
  before the gun, casts a weak shadow; a stalled (over-sheeted) sail plan casts the full one, its wake is no
  smaller; and running, where the fully eased sails still draw, letting fly changes little.

The AI's bad-air trigger is relative to `blanket_depth` (`ai.md` §8); its fleet runs before and after this
calibration (WM-093) are in `ai.md` §15.1.

## 2. Parameters

Per class, in the performance file `dynamics.wind_shadow` (`data_format.md` §4.2). The boat generator derives the
geometric ones from the rig; the rest are model constants with the defaults shown.

| name | unit | S | L | meaning |
| --- | --- | --- | --- | --- |
| `height` | m | 10.5 | 33 | masthead height above the waterline |
| `ce_x` | m | body x | body x | centre of effort of the sail plan (body x) |
| `stern_x` | m | body x | body x | body x of the transom |
| `chord` | m | 6.5 | 30 | fore-aft length of the sail plan (≈ J + E) |
| `width_min` | m | 4 | 12 | source width when the sail plan is seen end-on (running without spinnaker: ≈ 1.5 E) |
| `width_spinnaker` | m | 7 | 22 | the same with a spinnaker up (≈ spinnaker foot + E) |
| `length_coef` | – | 9 | 9 | blanket length per mast height at high apparent wind |
| `length_knee` | m/s | 4.12 | 4.12 | apparent wind speed at which the length reaches half its high-wind value (8 kn) |
| `blanket_depth` | – | 0.30 | 0.30 | peak loss of the blanket |
| `blanket_depth_spinnaker` | – | 0.34 | 0.34 | peak loss with a spinnaker up |
| `blanket_peak` | – | 0.15 | 0.15 | where along the blanket the loss peaks (fraction of its length) |
| `blanket_near` | – | 0.7 | 0.7 | relative loss right at the sails |
| `blanket_reach_up` | – | 0.025 | 0.025 | how far upwind of the centre of effort the blanket fades in (fraction of length) |
| `blanket_spread` | – | 0.10 | 0.10 | half-width growth per metre downwind |
| `turb_length` | – | 0.2 | 0.2 | backwind length as a fraction of the blanket length |
| `turb_depth` | – | 0.20 | 0.20 | peak loss of the backwind |
| `turb_width` | m | 2.5 | 5 | backwind half-width at the stern (≈ beam) |
| `turb_spread` | – | 0.3 | 0.3 | its growth per metre astern |
| `turb_angle` | rad | 10° | 10° | angle of the backwind band to windward of the astern direction |
| `turb_awa_fade`, `turb_awa_max` | rad | 70°, 75° | 70°, 75° | backwind fades out between these apparent wind angles |
| `header_coef` | rad | 0.4 | 0.4 | header per unit of loss |
| `header_max` | rad | 3° | 3° | largest header |
| `luff_depth` | – | 0.25 | 0.25 | share of both zones' depth the sail plan keeps with its sails luffing on the wind line (`drive` 0, §3) |

## 3. Snapshot

In tick step 4 (`conventions.md` §4.1), for each boat, from its state at `t_n` (`boat.md` §3):
`pos_x`, `pos_y`, `psi`, `aws`, `awd_from`, `awa`, `twa`, `spinnaker` (the front sail is a spinnaker of either type and
it is `up` or `prepare_drop`), `drive` (the boat's `trim_speed` output of its last step, `boat.md` §3, when the
driving sail is eased past its optimum, its `trim_error` > 0, `sails.md` §5.6; else 1: an over-sheeted, stalled
sail plan sheds its full wake), and `casts` (the race layer may exclude boats: not yet launched, retired, ghost;
`race.md`). All shadows of the tick are computed from this snapshot, so boat order does not matter and a boat's
shadow lags its motion by one tick (50 ms, invisible).

## 4. Loss from one source

`shadow(B, px, py) → (l, δ)` for a receiving point `(px, py)`:
```
if !B.casts: return (0, 0)
ax = -sin(B.awd_from) ; ay = -cos(B.awd_from)          // unit vector the apparent wind blows toward
nx = ay ; ny = -ax                                      // perpendicular
fx = sin(B.psi) ; fy = cos(B.psi)                      // bow direction
aws = B.aws
Lb = height * length_coef * (aws / (aws + length_knee))  // blanket length, m
if Lb < 1: return (0, 0)
cx = B.pos_x + ce_x*fx ; cy = B.pos_y + ce_x*fy        // centre of effort
dx = px - cx ; dy = py - cy
if dx*dx + dy*dy > (1.25f*Lb + width_spinnaker) * (1.25f*Lb + width_spinnaker): return (0, 0)   // far away

// blanket
xi  = dx*ax + dy*ay                                     // metres downwind of the sails
eta = dx*nx + dy*ny                                     // metres across
wsrc = max(chord * fabsf(sin(B.awa)), B.spinnaker ? width_spinnaker : width_min)
W   = 0.5f*wsrc + max(xi, 0) * blanket_spread
s   = xi / Lb
k   = luff_depth + (1 - luff_depth) * B.drive              // the sails' work (§1.1 Trim)
lb  = (B.spinnaker ? blanket_depth_spinnaker : blanket_depth) * k * p_long(s) * p_lat(fabsf(eta) / W)

// backwind
lt = 0
aa = fabsf(B.awa)
if aa < turb_awa_max:
    fade = aa <= turb_awa_fade ? 1 : (turb_awa_max - aa) / (turb_awa_max - turb_awa_fade)
    tk = sgn(B.twa)                                     // +1: windward side is starboard
    ca = cos(turb_angle) ; sa = sin(turb_angle)         // constants per class
    wx = (-ca*fx) + (tk*sa)*fy ; wy = (-ca*fy) - (tk*sa)*fx   // astern, turned toward windward
    tx = px - (B.pos_x + stern_x*fx) ; ty = py - (B.pos_y + stern_x*fy)
    xt = tx*wx + ty*wy ; et = tx*wy - ty*wx
    Lt = turb_length * Lb
    if xt > 0 and xt < Lt:
        st = xt / Lt ; q = 1 - st*st
        lt = (((turb_depth * fade) * k) * (q*q)) * p_lat(fabsf(et) / (turb_width + xt*turb_spread))

l = max(lb, lt)
delta = min(header_coef * l, header_max)
return (l, delta)
```
Profiles (smooth, zero at their ends):
```
p_long(s):  s <= -blanket_reach_up or s >= 1 : 0
            s < 0            : blanket_near * (1 + s / blanket_reach_up)
            s < blanket_peak : r = s / blanket_peak ; blanket_near + (1 - blanket_near) * (r * (2 - r))
            else             : u = (s - blanket_peak) / (1 - blanket_peak) ; (1 - u*u) * (1 - u*u)
p_lat(q):   q >= 1 : 0 ; else (1 - q*q) * (1 - q*q)
```
(`sin`, `cos` are `wm_sin`, `wm_cos`.) Operations are evaluated in the order written; products of three or more
factors associate left to right.

Sizes: at 8 m/s apparent wind the S blanket is 62 m long (6 mast heights), 30 % loss at about 9 m behind the sails
on its axis, 20 % at 31 m, half-width 3–8 m; the L blanket is 196 m long. In light air (2 m/s apparent) both shrink
to about half, and in a strong breeze (20 m/s) they grow by another quarter: shadows reach further when there is
more wind to disturb. The S backwind is 12 m long (about 1.5 boat lengths), 20 % at its start.

## 5. Wind at a receiving boat

In tick step 5, for receiving boat `i` with clean wind `(U, from)` at its hull reference point (`wind.md` §2):
```
best_l = 0 ; best_d = 0 ; best_tack = +1
for j = 0 .. boat_count-1, j != i:                     // index order
    (l, d) = shadow(snapshot[j], boat_i.pos_x, boat_i.pos_y)
    if l > best_l: best_l = l ; best_d = d ; best_tack = sgn(snapshot[j].twa)
wind_speed = U * (1 - best_l)
wind_from  = wrap_2pi(from - best_tack * best_d)
```
- Only the **strongest** source counts (shadows do not stack), with its own header. Ties go to the lower index.
- **Header sign**: the bent wind follows the source's sails. For a source on starboard tack (`twa > 0`) the wind
  in its shadow backs (`from` decreases), which heads a receiver on starboard tack and lifts one on port. So a boat
  just to leeward and behind on the same tack gets less wind **and** is headed, and has to tack or foot out.
- The receiver's own point is its hull reference point; the whole boat sails in the wind at that point.

## 6. Tactical reading

| position relative to `B` (upwind, same tack) | effect |
| --- | --- |
| directly downwind along `B`'s apparent wind, within 1–3 mast heights | blanket: 20 to 30 % less wind and a 3° header |
| directly downwind, 3–5 mast heights | blanket: 20 % fading to a few per cent, a smaller header |
| astern and to windward, within about 1.5 boat lengths | backwind: up to 20 % less wind and up to a 3° header |
| to leeward and ahead ("safe leeward") | clear air; `B` sits in this boat's backwind |
| to windward and abeam or ahead | clear air |
Downwind, the blanket of a boat behind reaches ahead of it: the boat behind can blanket the boat in front.

Where safe leeward starts: the leeward boat is clear of `B`'s blanket once its hull reference point is more than
`blanket_reach_up · Lb` upwind of `B`'s centre of effort along `B`'s apparent wind (`ξ ≤ −blanket_reach_up · Lb`,
§4), or wider than the blanket (`|η| ≥ W`). Close-hauled in 7 m/s true wind with the reference values of §2:
S is clear about level with `B` at 3 m to leeward (1 m ahead at 2 m, already 3 m behind at 5 m); L about 8 m
ahead at 2 to 5 m to leeward, 3 m ahead at 8 m. Closer to `B` or further back, the leeward boat sails in `B`'s
blanket instead.

## 7. Queries

| query | returns | used by |
| --- | --- | --- |
| `shadow(j, x, y)` | `(l, δ)` from boat `j` at a point | AI (bad-air detection, covering) |
| `shadowed_wind(i, x, y)` | the wind boat `i` would get at a point from all other boats | AI look-ahead |
| `shadow_zones(j)` | the blanket and backwind outlines for drawing | HUD overlay, training mode |

For drawing, the blanket outline is the curve `|η| = W(ξ)` for `ξ ∈ [−reach_up·Lb, Lb]` and the
backwind outline `|η_t| = turb_width + ξ_t·turb_spread` for `ξ_t ∈ [0, Lt]`, in the frames of §4.

## 8. Tests

1. Zero loss upwind of any source and beyond `1.25·Lb`; loss exactly `blanket_depth` at `s = blanket_peak` on the
   axis; symmetric in `η`.
2. Two boats on the same tack, the second placed 2 mast heights downwind on the first's apparent wind axis: the
   second's speed settles lower than the first's by the factor of its polar at the reduced TWS, and its heading
   at optimal VMG turns lower by the header.
3. No dependence on boat order: permuting boat indices permutes the per-boat winds and nothing else (up to the
   tie rule).
4. Trim: with `drive` 0 both zones' loss is `luff_depth` times the trimmed loss at every point, with `drive` 0.5
   halfway between; a sailing boat that lets fly close-hauled casts the weaker shadow from the tick her drive
   falls, and an over-sheeted one the full shadow.
