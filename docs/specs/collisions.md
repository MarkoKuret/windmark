# Collisions

Contact between boats, marks, course objects, fixed obstacles and land: detection on 2-D shapes in the water plane,
a simple impulse response that fits the boat model (`boat.md`), and the contact events the rules engine reads
(`rules.md`). Runs in tick step 6 (`conventions.md` §4.1), after every boat has moved.

## 1. Principles

- **2-D**: everything that can touch a boat is at the waterline, so shapes are outlines in the water plane.
  Rigs and sprits do not collide (a sprit touching another boat is not detected).
- **Convex boats**: a hull is a convex polygon; marks are circles; course objects and fixed obstacles are circles
  or convex polygons; land is arbitrary polygons.
- **Resolve, then report**: penetration is removed by moving the boats apart, closing speed by an impulse split
  into the boat's forward speed, a decaying lateral "contact velocity" and a yaw kick. Every contact is reported.
- **Buoys give**: a mark is a float on a mooring line. Struck, it throws the boat off; pressed, it yields and the
  hull slides along it and off it (§4.3).
- **Deterministic order**: contacts are found and resolved in a fixed order, one pass per tick.

## 2. Shapes

### 2.1 Boat hull
`dynamics.collision.outline` in the performance file (`data_format.md` §4.2): a convex polygon in the body frame
(x forward, y port), counter-clockwise in `(x, y)`, 6–32 vertices, written by the boat generator from the hull.
Validated at load: strictly convex, counter-clockwise, containing the origin.

Reference construction (the generator's rule): with `x_s`, `x_b` the body x of the transom and the stem,
`L = x_b − x_s`, `B` the maximum beam, `T` the transom width and `s_m` the station of maximum beam (fraction of `L`
from the transom, default 0.45), the half-breadth at station `s ∈ [0, 1]` is
```
s <= s_m : b(s) = T/2 + (B/2 − T/2) · (1 − (1 − s/s_m)²)
s >  s_m : b(s) = (B/2) · (1 − u^1.8),  u = (s − s_m)/(1 − s_m)
```
sampled at `s = 0, 0.15, 0.3, s_m, 0.6, 0.75, 0.87, 0.95` on both sides plus the stem point `(x_b, 0)`.

Per class at load: `r_hull` = the largest vertex distance from the origin (broad phase), `mass` =
`dynamics.collision.mass` (kg, sailing displacement with crew), `yaw_inertia = mass · k²` with
`k = dynamics.collision.yaw_gyration` (reference 0.28 · LOA).

World vertices each tick: with `f = (sin ψ, cos ψ)`, `p = (−cos ψ, sin ψ)` (bow, port),
`w_k = (pos + x_k·f) + y_k·p` in vertex order.

### 2.2 Course objects and obstacles
From the course (`race.md`) and the venue (`data_format.md` §6.5):

| kind | shape | data |
| --- | --- | --- |
| `mark` | circle | centre, radius (at least 0.8 m; reference 0.8 m for an inflatable, 1.5 m for a large buoy) |
| `course_object` (committee and mark boats; every buoy, including pin end and gate buoys, is a `mark`) | circle or convex polygon with a heading | course spec |
| `obstacle` (moored boats, piers, rocks) | convex polygon or circle | venue file |
| `land` | polygon, counter-clockwise, interior = land; islands are separate polygons | venue file |

All of them are static (they never move and have infinite mass). A course object's polygon is given in its own
body frame (x forward, y port) around its position and placed with its heading like a hull (§2.1); obstacle and
land polygons are in world coordinates.

## 3. Detection

### 3.1 Order
Contacts are collected into one list in this order, on the positions after all boat steps of the tick:
1. boat–boat pairs `(i, j)`, `i < j`, ascending `i` then `j`;
2. for each boat ascending: marks and course objects in course order;
3. for each boat ascending: venue obstacles in file order, then land polygons in file order.
Only boats with `collides = true` take part (the race layer clears it for boats that are not racing, `race.md`).
Each pair gives **at most one** contact.

Broad phase: a boat pair is tested only if `|pos_i − pos_j| < r_i + r_j`; a boat and a circle only if
`|pos − centre| < r_hull + radius`; polygons use their bounding circle likewise. Land uses a spatial index built
at load; it must return the same contacts as testing every edge.

### 3.2 Polygon vs polygon (separating axes)
For boat (or polygon) `A` and polygon `B`, both convex, counter-clockwise:
```
best = +inf
for each edge of A (in order), then each edge of B (in order):
    n = unit outward normal of the edge
    project both polygons on n: [minA, maxA], [minB, maxB]
    o = min(maxA - minB, maxB - minA)
    if o <= 0: no contact, stop
    if o < best: best = o ; axis = n ; from_A = (edge belongs to A)
depth = best
normal = axis, flipped if dot(axis, centre_A - centre_B) < 0     // points from B toward A
point  = from_A ? the vertex of B with the largest projection on +normal    (the B vertex deepest inside A)
                : the vertex of A with the largest projection on -normal    (the A vertex deepest inside B)
```
Vertex ties go to the lower index. `centre` is the boat's `pos` (its hull reference point), a course object's
position, or for an obstacle polygon the mean of its vertices (summed in order). The same centre and the largest
vertex distance from it give a polygon's bounding circle for the broad phase.

### 3.3 Circle vs polygon
Circle `(c, r)`, polygon `A`:
```
if c is inside A (all edge tests <= 0):
    e = the edge with the smallest distance from c to its line (lowest index on ties)
    normal = -outward_normal(e)            // from the circle toward the inside of A
    depth = r + dist(c, line(e)) ; point = c
else:
    q = the closest point to c on A's boundary (clamped projection on each edge; the smallest squared
        distance wins, lowest edge index on ties)
    d = |q - c| ; if d >= r: no contact
    normal = (q - c) / d ; depth = r - d ; point = q
```

### 3.4 Boat vs land
For boat `A` and land polygon `L`:
```
candidates:
  (a) each vertex w of A inside L (crossing-number test, below), in vertex order:
        e = the edge of L nearest to w ; depth = dist(w, e) ; normal = outward normal of e (toward water) ; point = w
  (b) each vertex q of L strictly inside A (every edge test < 0), in vertex order:
        e = the edge of A nearest to q ; depth = dist(q, line(e)) ; normal = -outward_normal(e) ; point = q
contact = the candidate with the largest depth (first found on ties: (a) before (b), then by index);
          no contact if no candidate has depth > 0
```
Crossing number of point `p` against `L` (half-open rule, deterministic on vertices):
edge `(a, b)` crosses when `(a.y > p.y) != (b.y > p.y)` and
`p.x < a.x + (p.y − a.y) * (b.x − a.x) / (b.y − a.y)`; `p` is inside when the count is odd.
Distances to edges use the clamped projection on the segment; the nearest edge of `L` is the one with the smallest
squared distance (lowest index on ties), and `depth` is the square root of it.

Spatial index (built once when the scene is set up): the polygon's y range is cut into `clamp(n/8, 1, 1024)`
equal bands; each band lists, in index order, the edges whose y range touches it and the vertices inside it. The
crossing test reads only the edges of `p`'s band (every edge that can cross the horizontal through `p` is there);
the nearest-edge search scans bands outward from `p`'s band and stops once the unscanned bands are more than the
best distance away (with one band of slack for rounding); candidates (b) come from the bands the boat's bounding
circle covers. A boat whose bounding circle misses the polygon's bounding box skips the polygon. The results are
identical to testing every edge and vertex.

### 3.5 Tunnelling
The fastest boats move under 1.2 m per tick and the smallest shape is about 1.6 m across, so discrete tests are
enough; there is no swept test.

## 4. Response

Constants:

| name | value | meaning |
| --- | --- | --- |
| `SLOP` | 0.02 m | penetration left alone |
| `PUSH` | 0.8 | fraction of the remaining penetration removed per contact |
| `PUSH_MAX` | 0.5 m | largest correction per contact |
| `REST_BOAT`, `REST_MARK`, `REST_FIXED` | 0.2, 0.3, 0.1 | restitution boat–boat, boat–mark/course object, boat–obstacle/land |
| `FRICTION_BOAT`, `FRICTION_MARK`, `FRICTION_FIXED` | 0.3, 0.2, 0.5 | Coulomb friction coefficients: boat–boat, boat–mark (a round float), boat–course object, obstacle or land |
| `YAW_KICK_MAX` | 1.0 rad/s | clamp of `contact_yaw_rate` |
| `CONTACT_KEEP` | 0.9 per tick | decay of the contact velocity and yaw rate (`boat.md` §5.10; e-folding time 0.47 s) |
| `CONTACT_GAP` | 30 ticks (1.5 s) | ticks without contact before the same pair gives a new `begin` (§5) |

All contacts are detected first (§3.1, on the positions after the boat steps), then each is resolved in list order
(a single pass; each contact sees the velocities left by the previous ones and moves the boats further, but its
`point`, `normal` and `depth` stay as detected):

### 4.1 Separate
```
corr = min(max(depth - SLOP, 0) * PUSH, PUSH_MAX)
boat-boat: A.pos += normal * ((corr*mB) / (mA+mB)) ; B.pos -= normal * ((corr*mA) / (mA+mB))
fixed:     A.pos += normal * corr
```

### 4.2 Impulse
Ground velocity of a boat: `V = ((v·f + sway·s) + current) + contact_v` (`boat.md` §5.10), with `s` the unit
vector to starboard, `sway` the sideways drift of a boat with next to no way on (`boat.md` §6.4) and `current` the
current at the boat that its step read this tick (step 5); fixed objects have `V = 0`. `vr` is taken before the separation of the
same contact (the separation moves positions only).
```
vr = V_A - V_B ; vn = dot(vr, normal)
if vn < 0 and not pressed:                              // closing (pressed: a mark that gives, §4.3)
    inv = 1/mA + (boat-boat ? 1/mB : 0)
    j  = -(1 + e) * vn / inv
    t  = (-normal.y, normal.x) ; vt = dot(vr, t)
    jt = clamp(-vt / inv, -mu*j, mu*j)
    J  = normal*j + t*jt                                 // impulse on A (N·s); -J on B
    apply(A, +J) ; if boat-boat: apply(B, -J)
apply(boat, J):
    dV = J / m
    dv = dot(dV, f)                                      // forward part
    v  = v + dv
    contact_v = contact_v + (dV - f*dv)                  // the rest, over the ground
    r = point - pos                                      // pos as detected (before this tick's separations)
    torque = r.x*J.y - r.y*J.x                           // counter-clockwise positive
    contact_yaw_rate = clamp(contact_yaw_rate - torque / yaw_inertia, -YAW_KICK_MAX, YAW_KICK_MAX)
```
(the minus turns the counter-clockwise torque into a clockwise heading rate). Positions and velocities changed
here are the ones stored at the end of the tick; their effect on heading and track starts with the next boat step. `e` is `REST_BOAT`,
`REST_MARK` (marks and course objects) or `REST_FIXED`; `mu` is `FRICTION_BOAT`, `FRICTION_MARK` (marks only) or
`FRICTION_FIXED` (course objects, obstacles, land).

### 4.3 A pressed buoy gives
A mark is a float on a mooring line, not a post. Struck, it throws the boat off like any static shape (§4.2, with
the low friction of a round float). Pressed, by a boat's drift, her sails or the stream holding her on it, it heels,
dips and swings aside on its line instead of holding her, and the hull scrapes along it. So a contact with a
`mark` is **pressed** when its pair is already in the pair set (§6: the boat touched the same mark within the last
`CONTACT_GAP` ticks, the contact is not a `begin`), and a pressed contact gets no impulse: only the push-out of
§4.1 keeps the hull off the buoy. The boat keeps her speed through the water, her drift and her contact velocity;
the push-out takes away only the part of her motion into the buoy, so she slides along it, tangentially, at the
rest of her ground speed and comes off it at the end of her hull. With no impulse there is no friction and no yaw
kick from a pressed buoy. At a steady press of `u` m/s into the buoy the hull sits `SLOP + u·DT/PUSH` into it
(about 8 cm at 1 m/s). Course objects (committee and mark boats), obstacles and land do not give.

The first touch of an incident is a `begin` and gets the full impulse, so a boat that hits a mark is bounced off
it as before; one that stays on it (stopped against it with her drift or the stream pressing her on, or sailing
along it) slides off within a few seconds: before, the friction of every tick's impulse held a stopped boat on
the buoy, where she could not steer (no way on) and could not slide.

What it feels like: two boats touching bounce apart gently (restitution 0.2), the one hit in the side is pushed
sideways and spun a little, a boat that rams another loses most of its forward speed. A boat pressed against land
or a pier is held off it: the push-out removes the penetration each tick, the impulse removes the closing speed,
friction slows it along the shore. A boat pressed onto a buoy scrapes along it and off it (§4.3). There is no
damage and no special grounding state.

## 5. Contact events

Every resolved contact produces one event, in list order:

| field | meaning |
| --- | --- |
| `tick` | tick index |
| `boat` | index of boat `A` |
| `other_kind` | `boat`, `mark`, `course_object`, `obstacle`, `land` |
| `other` | boat index, mark or object index in the course, obstacle or land index in the venue |
| `point`, `normal`, `depth` | as detected |
| `closing_speed` | `max(0, −vn)` before the impulse, m/s |
| `impulse` | `j` (0 when not closing, or pressed on a mark, §4.3) |
| `begin` | true if the same pair had no contact in the previous `CONTACT_GAP` ticks |

A pair is `(boat A, other_kind, other)`. `begin` is debounced so that a glancing touch that bounces off and
touches again a moment later (a hull sliding past a mark, a boat grinding along a pier) is one incident for the
rules, the audio and the camera: a pair gives a new `begin` only after `CONTACT_GAP` ticks without contact. The
pair set is state (§6).
Every contact is reported, pressed ones included, so a boat scraping along a mark keeps touching it for the rules.
Consumers: the rules engine (boat–boat contact, touching a mark or a course object, `rules.md`) in tick step 1 of
the next tick, the audio and camera shake (`begin` with `closing_speed`), replays.

## 6. State

| name | meaning |
| --- | --- |
| per boat: `collides` | set by the race layer |
| contact pair set | pairs with a contact in the last `CONTACT_GAP` ticks, for `begin` |

The pair set is a list of `(key, age)` sorted by `key`: `key = (uint64)boat << 36 | (uint64)kind << 32 |
(uint32)other` with `kind` numbered `boat` 0, `mark` 1, `course_object` 2, `obstacle` 3, `land` 4, and `age` the
ticks since the pair's last contact. At the end of each collision step every pair with a contact now gets
`age = 0`, every other pair `age + 1`, and a pair whose age reaches `CONTACT_GAP` leaves the list. Serialised after
the boats (conventions.md §9): `count` (uint32), then per pair `key` (uint64) and `age` (uint8), in list order.
A new race starts with an empty list.

The boat values changed by collisions (`pos`, `v`, `contact_vx/vy`, `contact_yaw_rate`) are boat state
(`boat.md` §3).

## 7. Tests

1. Head-on at 3 m/s each, equal masses: after the contact the closing speed along the contact normal is 0.2 × the
   one before and both boats' forward speeds dropped by the same amount (momentum is kept). Pointed bows meeting
   stem to stem touch along a bow edge, so the normal is oblique and the boats glance off each other.
2. T-bone: the struck boat gains lateral `contact_v` and a yaw rate in the direction of the push; both decay to
   under 10 % within 1.1 s.
3. A boat sailing into land at 45° slides along it without passing through for 30 s.
4. Mark touch: a boat whose track passes 0.5 m inside a mark's radius produces exactly one `begin` event (it may
   graze the mark more than once as it bounces off).
5. Rotating the vertex list of a land polygon (a different start vertex) does not change whether a contact is
   found or its depth.
6. A buoy gives (§4.3): a wm12 stopped with her port bow 0.2 m off a 1.5 m mark (the hull edge there about 19° off
   her heading), pressed onto it (a) by her leeway drift in 10 kn on the starboard beam with the sheets let fly and
   (b) by a 1 m/s stream on her starboard beam in a calm, slides along it and is clear of it within 10 s (measured
   7.8 s and 7.2 s; with an impulse and `FRICTION_FIXED` on every tick, as before §4.3, she lay on it for the whole
   minute of the test in the drift and 41 s in the stream), never more than 0.2 m into it, with one `begin`.
