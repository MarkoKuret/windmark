class_name RaceEstimate
extends RefCounted
## How long the winner of a race will take (menus.md §1.1 Duration), for the Start step's summary: the course's legs
## resolved on the wind direction (CourseMap.resolve, the file's distances), each sailed at the class's VMG upwind
## (beats), VMG downwind (runs) or the faster boat speed of the two (reaches) from the performance file's `vpp.vmg`
## table; a wind-frame course with a target duration is scaled as the core scales it (courses.md §6.3, k clamped to
## 0.5 to 2.0). The factors below are fitted to the core's AI fleet (windmark_race_trace ai --course, every class on
## every shipped course at 6, 9, 12, 16 and 20 kn, 8 boats): the estimate is within about 20 % of the winner's time.

## a scaled course: this share of the target, or in light air (k at its 0.5 floor) this share of the legs' time,
## whichever is longer, plus LEG_S per leg (the start, the roundings, the tacks and gybes)
const SCALED_OVER_TARGET := 0.90
const SCALED_FLOOR := 0.42
const LEG_S := 20.0
## a course at its own distances (world frame, or no target): the legs' time times this
const FIXED_OVER_LEGS := 1.04
const KNOT := 0.514444

## the classes' vpp.vmg tables, read once, by id
static var _vmg := {}


## The class's VMG table: [{tws, up_vmg, down_vmg, reach}] by wind speed (m/s), [] when the file is missing.
static func vmg_table(class_id: String) -> Array:
	if _vmg.has(class_id):
		return _vmg[class_id]
	var out := []
	var d: Variant = BoatClassData._read_json(BoatClassData.repo_path("data/perf/%s.perf.json" % class_id))
	if d is Dictionary:
		for e in (d as Dictionary).get("vpp", {}).get("vmg", []):
			var up: Dictionary = e.get("upwind", {})
			var dn: Dictionary = e.get("downwind", {})
			out.append({"tws": float(e.get("tws", 0.0)), "up": float(up.get("vmg", 0.0)), "down": float(dn.get("vmg", 0.0)),
				"reach": maxf(float(up.get("speed", 0.0)), float(dn.get("speed", 0.0)))})
	_vmg[class_id] = out
	return out


## [VMG upwind, VMG downwind, reaching speed] (m/s) at wind speed `tws` (m/s), linear between the table's rows.
static func speeds(table: Array, tws: float) -> Vector3:
	if table.is_empty():
		return Vector3.ZERO
	var lo: Dictionary = table[0]
	var hi: Dictionary = table[0]
	var f := 0.0
	if tws >= float(table[-1]["tws"]):
		lo = table[-1]
		hi = lo
	elif tws > float(table[0]["tws"]):
		for i in table.size() - 1:
			if tws <= float(table[i + 1]["tws"]):
				lo = table[i]
				hi = table[i + 1]
				f = (tws - float(lo["tws"])) / maxf(float(hi["tws"]) - float(lo["tws"]), 1e-6)
				break
	return Vector3(lerpf(lo["up"], hi["up"], f), lerpf(lo["down"], hi["down"], f), lerpf(lo["reach"], hi["reach"], f))


## The course's path at its file distances on wind direction `twd` (rad, from): the start line's middle, each mark or
## gate middle, the finish line's middle (world m).
static func course_path(c: Dictionary, twd: float) -> PackedVector2Array:
	var pts := CourseMap.resolve(c, twd)
	var out := PackedVector2Array()
	var mid := func(key: String) -> Variant:
		var ends: Array = c.get(key, {}).get("ends", [])
		if ends.size() == 2 and pts.has(str(ends[0])) and pts.has(str(ends[1])):
			return (pts[str(ends[0])] + pts[str(ends[1])]) * 0.5
		return null
	var s: Variant = mid.call("start")
	if s != null:
		out.append(s)
	for e in c.get("sequence", []):
		if e is Dictionary:
			if e.has("mark") and pts.has(str(e["mark"])):
				out.append(pts[str(e["mark"])])
			elif e.has("gate") and (e["gate"] as Array).size() == 2:
				var g: Array = e["gate"]
				if pts.has(str(g[0])) and pts.has(str(g[1])):
					out.append((pts[str(g[0])] + pts[str(g[1])]) * 0.5)
	var f: Variant = mid.call("finish")
	if f != null:
		out.append(f)
	return out


## The legs' sailing time (s) at the file's distances and the number of legs, as Vector2(time, legs): a beat at VMG
## upwind, a run at VMG downwind, a reach at the reaching speed (whichever is slowest of those that apply); (0, 0)
## without a path or speeds.
static func legs_time(c: Dictionary, class_id: String, tws: float, twd: float) -> Vector2:
	var v := speeds(vmg_table(class_id), tws)
	if v.x <= 0.05 or v.y <= 0.05 or v.z <= 0.05:
		return Vector2.ZERO
	var p := course_path(c, twd)
	var w := Frames.compass_vec(twd)
	var total := 0.0
	var n := 0
	for i in range(1, p.size()):
		var d := p[i] - p[i - 1]
		var l := d.length()
		if l < 1.0:
			continue
		var cs := d.dot(w) / l
		var t := l / v.z
		t = maxf(t, l * cs / v.x) if cs > 0.0 else maxf(t, -l * cs / v.y)
		total += t
		n += 1
	return Vector2(total, n)


## Whether the core scales the course to its target (courses.md §6.3): a wind-frame course with a target duration and
## an offset not marked fixed.
static func scaled(c: Dictionary) -> bool:
	if str(c.get("frame", "wind")) == "world" or float(c.get("race", {}).get("target_duration", 0.0)) <= 0.0:
		return false
	for m in c.get("marks", []):
		var at: Variant = m.get("at", {}) if m is Dictionary else {}
		if at is Dictionary and (at as Dictionary).has("dist") and not bool((at as Dictionary).get("fixed", false)):
			return true
	return false


## The winner's expected time (s) on course `c` for the class at wind speed `tws` (m/s) from `twd` (rad); 0 when it
## cannot be worked out.
static func seconds(c: Dictionary, class_id: String, tws: float, twd: float) -> float:
	if c.is_empty():
		return 0.0
	var legs := legs_time(c, class_id, tws, twd)
	if legs.x <= 0.0:
		return 0.0
	if scaled(c):
		var target := float(c["race"]["target_duration"])
		return maxf(target * SCALED_OVER_TARGET, legs.x * SCALED_FLOOR) + LEG_S * legs.y
	return legs.x * FIXED_OVER_LEGS


## The Duration line (menus.md §1.1): `about 12 min`, or `about 10 to 14 min` when the low and the high wind (kn)
## differ by 2 min or more; "" when it cannot be worked out.
static func text(c: Dictionary, class_id: String, kn_lo: float, kn_hi: float, twd: float) -> String:
	var a := seconds(c, class_id, kn_lo * KNOT, twd)
	var b := seconds(c, class_id, kn_hi * KNOT, twd)
	if a <= 0.0 or b <= 0.0:
		return ""
	var lo := roundi(minf(a, b) / 60.0)
	var hi := roundi(maxf(a, b) / 60.0)
	if hi - lo >= 2:
		return Strings.t("summary.minutes_range", {"lo": lo, "hi": hi})
	return Strings.t("summary.minutes", {"n": roundi(0.5 * (a + b) / 60.0)})
