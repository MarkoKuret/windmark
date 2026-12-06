extends SceneTree
## Headless test of the rules scenarios (WM-016.33, race.md §14, data_format.md §9):
##   - the scenario files of game/data/scenarios load; bad files are refused with the JSON path
##   - degrees and knots (`*_deg`, `*_kn`, data_format.md §9) load as the SI keys do; both keys of one field are refused
##   - port/starboard: every boat started, set up at clip time 0 on her heading, speed and front sail, then the
##     port-tack boat is the one to keep clear under rule 10 and receives the rule 10 penalty; her late bear-away
##     only brushes the starboard boat's stern (a touch well under rules.md §5.1's damage speed, so no rule 14 for
##     the starboard boat, WM-246), in every run (two worlds), with the same checksum every tick; the port boat's
##     `turns` script then sails her 360 and the rules engine reports the penalty served within the clip and well
##     inside the 120 s deadline (WM-179)
##   - windward/leeward: the windward boat keeps clear under rule 11 and receives the penalty
##   - the "Who's wrong?" quiz scenarios (docs/marketing/quiz_scenarios.md): each gives its penalty to the boat and
##     under the rule a real umpire would give (rules 10, 12, 18.2, 18.3), at the clip time the doc quotes, and no
##     other penalty but the listed later ones (none now: port/starboard's boats only brush, WM-246)
##   - `turns` (data_format.md §9.2): parsed in degrees, refused on a non-hold boat, out of order or past the clip;
##     a hold boat steers to the heading of her last turn begun
##   - the sail scene started with GameSetup mode scenario: the scenario's boats, the player watching, paused at the
##     clip's end, and reset_boat running it again
##   godot --headless --path game -s res://tests/scenario_test.gd

const RULE_10 := 1
const RULE_11 := 2
const RULE_12 := 3
const RULE_18_2 := 10
const RULE_18_3 := 11
## the quiz scenarios: id, the penalised boat, the other boat, the rule, the clip time of the penalty (s), and the
## later penalties of the clip (boat, other, rule, clip time)
const QUIZ := [
	["port_starboard", 1, 0, RULE_10, 18.45, []],
	["clear_astern", 1, 0, RULE_12, 18.75, []],
	["mark_room", 0, 1, RULE_18_2, 20.85, []],
	["tack_in_zone", 0, 1, RULE_18_3, 17.20, []],
]
const REV_PENALTY := 2
const REV_PENALTY_SERVED := 3
## the clip of port_starboard in ticks: lead 20 s + after 27 s at 50 ms
const PS_TICKS := 940
## port_starboard: the brush (clip time, s) and the largest closing speed it may have (m/s, under v_damage 1.5)
const PS_BRUSH_T := 20.15
const PS_BRUSH_MAX := 0.5

var t := TestLog.new()


func _init() -> void:
	if not t.ok(CoreSimSource.available(), "GDExtension loaded (game/native/build.sh)"):
		t.finish(self, "scenario test")
		return
	test_files()
	test_port_starboard()
	test_windward_leeward()
	test_turns()
	test_quiz()
	await test_scene()
	t.finish(self, "scenario test")


func test_files() -> void:
	t.begin("scenario files")
	for f in DirAccess.get_files_at(BoatClassData.repo_path("game/data/scenarios")):
		if not f.ends_with(".scenario.json"):
			continue
		var why := []
		var s := Scenario.load_file(f.trim_suffix(".scenario.json"), why)
		t.ok(s != null, "%s loads%s" % [f, "" if why.is_empty() else ": " + str(why[0])])
	var s := Scenario.load_file("port_starboard")
	t.ok(s.class_id == "wm7" and s.course == "practice_waters/example_wl" and s.venue == "practice_waters", "class, course")
	t.ok(s.boats.size() == 2 and s.boats[0].tack == 1 and s.boats[1].tack == -1, "starboard and port boats")
	t.ok(s.lead == 20.0 and s.after == 27.0 and s.shift_preset == 0 and not s.puffs, "lead, after, steady, no puffs")
	t.ok(s.boats[0].helm == "hold" and s.boats[0].speed < 0.0 and s.boats[0].front_sail == "", "defaults")
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Scenario.file_of("port_starboard")))
	var cases := [
		["schema", "windmark.scenario/2", "$.schema"],
		["wind", {"speed": 6.0}, "$.wind.from"],
		["boats", [], "$.boats"],
		["course", "practice_waters/nowhere", "$.course"],
	]
	for c in cases:
		var d := good.duplicate(true)
		d[c[0]] = c[1]
		var why := []
		t.ok(Scenario.parse(d, why) == null and str(why[0]).begins_with(c[2]), "refused at %s: %s" % [c[2], why])
	var d2 := good.duplicate(true)
	d2["boats"][1]["helm"] = "player"
	var why2 := []
	t.ok(Scenario.parse(d2, why2) == null and str(why2[0]).begins_with("$.boats[1].helm"), "player on boat 1 refused")
	var d3 := good.duplicate(true)
	d3["boats"][0]["tack"] = "upwind"
	var why3 := []
	t.ok(Scenario.parse(d3, why3) == null and str(why3[0]).begins_with("$.boats[0].tack"), "bad tack refused")
	test_units(good)


## The hand units of §9: the example (degrees, knots) and the same file in SI give the same scenario; both keys of
## one field, or an out-of-range hand value, are refused at the hand key.
func test_units(hand: Dictionary) -> void:
	t.begin("scenario units: degrees and knots")
	var s := Scenario.load_file("port_starboard")
	t.near(s.wind_speed, 12.0 * 1852.0 / 3600.0, 1e-6, "wind speed_kn 12 is 6.173 m/s")
	t.near(s.boats[0].twa, PI / 4.0, 1e-6, "twa_deg 45 is π/4")
	var si := hand.duplicate(true)
	si["wind"] = {"speed": 12.0 * 1852.0 / 3600.0, "from": PI / 2.0}
	for b in si["boats"]:
		b["at"] = {"bearing": PI / 6.0, "dist": 300}
		b.erase("twa_deg")
		b["twa"] = PI / 4.0
		b["speed"] = 3.0
	var dg := hand.duplicate(true)
	dg["wind"] = {"speed_kn": 12, "from_deg": 90}
	for b in dg["boats"]:
		b["at"] = {"bearing_deg": 30, "dist": 300}
		b["speed_kn"] = 3.0 * 3600.0 / 1852.0
	var w1 := []
	var w2 := []
	var sa := Scenario.parse(si, w1)
	var sb := Scenario.parse(dg, w2)
	if t.ok(sa != null and sb != null, "SI and hand keys both load: %s %s" % [w1, w2]):
		t.near(sb.wind_speed, sa.wind_speed, 1e-6, "wind speed")
		t.near(sb.wind_from, sa.wind_from, 1e-6, "wind from_deg 90")
		t.near(sb.boats[1].bearing, sa.boats[1].bearing, 1e-6, "at.bearing_deg 30")
		t.near(sb.boats[1].twa, sa.boats[1].twa, 1e-6, "twa_deg")
		t.near(sb.boats[1].speed, sa.boats[1].speed, 1e-6, "speed_kn")
	var both := [
		[func(d: Dictionary) -> void: d["wind"]["speed"] = 6.0, "$.wind.speed_kn"],
		[func(d: Dictionary) -> void: d["wind"]["from"] = 0.0, "$.wind.from_deg"],
		[func(d: Dictionary) -> void: d["boats"][1]["at"]["bearing"] = 0.0, "$.boats[1].at.bearing_deg"],
		[func(d: Dictionary) -> void: d["boats"][0]["twa"] = 0.7854, "$.boats[0].twa_deg"],
		[_both_speeds, "$.boats[1].speed_kn"],
	]
	for c in both:
		var d := hand.duplicate(true)
		(c[0] as Callable).call(d)
		var why := []
		t.ok(Scenario.parse(d, why) == null and str(why[0]).begins_with(c[1]) and str(why[0]).contains("not both"),
			"both keys refused at %s: %s" % [c[1], why])
	var bad := [
		["twa_deg", 181, "$.boats[0].twa_deg", "degrees"],
		["speed_kn", -1, "$.boats[0].speed_kn", "knots"],
		["twa_deg", "45", "$.boats[0].twa_deg", "degrees"],
	]
	for c in bad:
		var d := hand.duplicate(true)
		d["boats"][0][c[0]] = c[1]
		var why := []
		t.ok(Scenario.parse(d, why) == null and str(why[0]).begins_with(c[2]) and str(why[0]).contains(c[3]),
			"out of range refused at %s in %s: %s" % [c[2], c[3], why])
	var d4 := hand.duplicate(true)
	d4["wind"]["from_deg"] = 360
	var why4 := []
	t.ok(Scenario.parse(d4, why4) == null and str(why4[0]).begins_with("$.wind.from_deg"), "from_deg 360 refused")


func _both_speeds(d: Dictionary) -> void:
	d["boats"][1]["speed"] = 3.0
	d["boats"][1]["speed_kn"] = 6.0


## Runs a scenario to the end of its clip: per tick checksums, the pairs' keep-clear rules seen and the penalties.
func _run(run: ScenarioRun, cs: CoreSimSource) -> Dictionary:
	var out := {"sums": PackedInt64Array(), "kc": {}, "penalties": [], "served": [], "first_kc_tick": -1,
		"boat_contacts": []}
	while not run.finished(cs):
		cs.step()
		out["sums"].append(cs.checksum())
		for c in cs.contact_events():
			if c["other_kind"] == 0:
				out["boat_contacts"].append({"t": run.clip_time(cs), "closing": c["closing_speed"]})
		for p in cs.pairs():
			if p["kc_rule"] != 0:
				var k := "%d>%d:%d" % [p["kc_giver"], p["kc_holder"], p["kc_rule"]]
				out["kc"][k] = true
		for e in cs.rules_events():
			if e["kind"] == REV_PENALTY:
				out["penalties"].append({"boat": e["boat"], "other": e["other"], "rule": e["rule"],
					"t": run.clip_time(cs)})
			elif e["kind"] == REV_PENALTY_SERVED:
				out["served"].append({"boat": e["boat"], "t": run.clip_time(cs)})
	return out


func test_port_starboard() -> void:
	t.begin("port/starboard: rule 10 every run")
	var s := Scenario.load_file("port_starboard")
	var runs := []
	for k in 2:
		var run := ScenarioRun.new(s)
		var cs := run.make_core()
		if not t.ok(cs != null, "starts: " + run.error):
			return
		if k == 0:
			_check_setup(run, cs)
		runs.append(_run(run, cs))
	for k in runs.size():
		var r: Dictionary = runs[k]
		t.ok(r["kc"].has("1>0:%d" % RULE_10), "run %d: the port boat keeps clear of the starboard boat under rule 10 (%s)"
			% [k + 1, r["kc"].keys()])
		var pen: Array = r["penalties"]
		t.ok(pen.size() == 1 and pen[0]["boat"] == 1 and pen[0]["rule"] == RULE_10,
			"run %d: the port boat's rule 10 and nothing else (no rule 14 for the starboard boat): %s" % [k + 1, pen])
		var bc: Array = r["boat_contacts"]
		t.ok(bc.size() > 0 and absf(bc[0]["t"] - PS_BRUSH_T) < 0.026 and bc.all(func(c: Dictionary) -> bool:
				return c["closing"] < PS_BRUSH_MAX),
			"run %d: the boats brush at %.2f s, never closing at %.1f m/s or more: %d contacts, first %s" % [k + 1,
				PS_BRUSH_T, PS_BRUSH_MAX, bc.size(), bc[0] if bc.size() > 0 else {}])
		if pen.size() > 0:
			print("port/starboard run %d: penalty boat %d rule %d at clip time %.2f s" % [k + 1, pen[0]["boat"],
				pen[0]["rule"], pen[0]["t"]])
		var sv: Array = r["served"]
		t.ok(sv.size() == 1 and sv[0]["boat"] == 1 and pen.size() > 0 and sv[0]["t"] - pen[0]["t"] < 120.0,
			"run %d: her turns script serves the penalty in the clip (rules.md §9.3, §9.4): %s" % [k + 1, sv])
		if sv.size() > 0 and pen.size() > 0:
			print("port/starboard run %d: penalty served at clip time %.2f s, %.2f s after the penalty" % [k + 1,
				sv[0]["t"], sv[0]["t"] - pen[0]["t"]])
	t.ok(runs[0]["sums"] == runs[1]["sums"] and runs[0]["sums"].size() == PS_TICKS,
		"two runs: the same checksum every tick (%d ticks)" % runs[0]["sums"].size())


func _check_setup(run: ScenarioRun, cs: CoreSimSource) -> void:
	t.ok(run.clip_time(cs) == 0.0, "clip time 0 at the set-up")
	var race: Dictionary = cs.race()
	t.ok(race["state"] == 3 and race["rules_live"], "racing, rules live")
	for i in 2:
		t.ok(cs.race_boat(i)["started"] and not cs.race_boat(i)["ocs"], "boat %d started" % i)
		var st := cs.state(i)
		t.near(Frames.wrap_pi(st.psi - run.psi[i]), 0.0, 1e-5, "boat %d on her set-up heading" % i)
		t.near(st.v, run.speed[i], 1e-4, "boat %d at her set-up speed" % i)
		t.ok(run.speed[i] > 2.0, "boat %d speed is the polar speed: %.2f m/s" % [i, run.speed[i]])
		t.near(st.pos_x, run.setup_pos[i].x, 1e-2, "boat %d at her set-up x" % i)
		t.near(st.pos_y, run.setup_pos[i].y, 1e-2, "boat %d at her set-up y" % i)
		t.ok(cs.sails(i).front == cs.class_info(i).sails.map(func(x: SimSource.SailInfo) -> String: return x.name).find("jib"),
			"boat %d has the class start sail up" % i)
		t.ok(int(cs.boat_rules(i)["tack"]) == (1 if i == 0 else -1), "boat %d on her tack for the rules" % i)
	# in `lead` seconds the starboard boat would reach the incident point 300 m up the beat and the port boat a point
	# 2 m further along her course (she is 2 m ahead of a dead-centre collision, so her late bear-away only brushes)
	var meet := run.setup_pos[0] + Vector2(sin(run.psi[0]), cos(run.psi[0])) * run.speed[0] * 20.0
	var meet1 := run.setup_pos[1] + Vector2(sin(run.psi[1]), cos(run.psi[1])) * run.speed[1] * 20.0
	var ahead := (meet1 - meet).dot(Vector2(sin(run.psi[1]), cos(run.psi[1])))
	t.ok(absf(ahead - 2.0) < 0.01 and absf((meet1 - meet).length() - 2.0) < 0.01,
		"the port boat set up 2 m along her course from the meeting point: %.3f m" % ahead)


func test_windward_leeward() -> void:
	t.begin("windward/leeward: rule 11")
	var s := Scenario.load_file("windward_leeward")
	var run := ScenarioRun.new(s)
	var cs := run.make_core()
	if not t.ok(cs != null, "starts: " + run.error):
		return
	var r := _run(run, cs)
	t.ok(r["kc"].has("0>1:%d" % RULE_11), "boat 0 (windward) keeps clear under rule 11 (%s)" % [r["kc"].keys()])
	var pen: Array = r["penalties"]
	t.ok(pen.size() == 1 and pen[0]["boat"] == 0 and pen[0]["rule"] == RULE_11, "one penalty, boat 0, rule 11: %s" % [pen])


## `turns` of data_format.md §9.2: validation, and the held heading switching at each turn's clip time.
func test_turns() -> void:
	t.begin("scenario turns")
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Scenario.file_of("tack_in_zone")))
	var s := Scenario.parse(good, [])
	if not t.ok(s != null and s.boats[0].turns.size() == 1, "tack_in_zone loads with a turn"):
		return
	var tn: Dictionary = s.boats[0].turns[0]
	t.ok(is_equal_approx(tn["t"], 13.15) and tn["tack"] == 1, "turn at 13.15 s onto starboard")
	t.near(tn["twa"], deg_to_rad(38.0), 1e-6, "turn twa_deg 38")
	var bad := [
		[func(d: Dictionary) -> void: d["boats"][0]["helm"] = "ai", "$.boats[0].turns"],
		[func(d: Dictionary) -> void: d["boats"][0]["turns"] = {"t": 1}, "$.boats[0].turns"],
		[func(d: Dictionary) -> void: d["boats"][0]["turns"].append({"t": 12, "tack": "port", "twa_deg": 42}),
			"$.boats[0].turns[1].t"],
		[func(d: Dictionary) -> void: d["boats"][0]["turns"][0]["tack"] = "up", "$.boats[0].turns[0].tack"],
		[func(d: Dictionary) -> void: d["boats"][0]["turns"][0]["twa_deg"] = 200, "$.boats[0].turns[0].twa_deg"],
		[func(d: Dictionary) -> void: d["boats"][0]["turns"][0]["twa"] = 0.7, "$.boats[0].turns[0].twa_deg"],
		[func(d: Dictionary) -> void: d["boats"][0]["turns"][0]["t"] = 26, "$.boats[0].turns[0].t"],
	]
	for c in bad:
		var d := good.duplicate(true)
		(c[0] as Callable).call(d)
		var why := []
		t.ok(Scenario.parse(d, why) == null and str(why[0]).begins_with(c[1]), "refused at %s: %s" % [c[1], why])
	var run := ScenarioRun.new(s)
	var cs := run.make_core()
	if not t.ok(cs != null, "starts: " + run.error):
		return
	t.near(Frames.wrap_pi(run.held_psi(0, 12.9) - run.psi[0]), 0.0, 1e-6, "before the turn: the set-up heading")
	t.near(Frames.wrap_pi(run.held_psi(0, 13.15) - run.turn_psi[0][0]), 0.0, 1e-6, "from the turn: its heading")
	t.near(Frames.wrap_pi(run.turn_psi[0][0] - run.psi[0]), -deg_to_rad(80.0), 1e-4, "port to starboard: 80° to port")


## The "Who's wrong?" quiz (docs/marketing/quiz_scenarios.md): one penalty each, the right boat and rule.
func test_quiz() -> void:
	for q in QUIZ:
		t.begin("quiz %s: rule %s" % [q[0], RaceText.code(q[3])])
		var run := ScenarioRun.new(Scenario.load_file(q[0]))
		var cs := run.make_core()
		if not t.ok(cs != null, "starts: " + run.error):
			continue
		var r := _run(run, cs)
		var pen: Array = r["penalties"]
		var later: Array = q[5]
		t.ok(pen.size() == 1 + later.size(), "%d penalties: %s" % [1 + later.size(), pen])
		if pen.is_empty():
			continue
		for i in range(mini(later.size(), pen.size() - 1)):
			var l: Array = later[i]
			var p: Dictionary = pen[i + 1]
			t.ok(p["boat"] == l[0] and p["other"] == l[1] and p["rule"] == l[2],
				"then boat %d penalised towards boat %d, rule %s: %s" % [l[0], l[1], RaceText.code(l[2]), p])
			t.near(p["t"], l[3], 0.026, "at clip time %.2f s" % l[3])
		t.ok(pen[0]["boat"] == q[1] and pen[0]["other"] == q[2], "boat %d penalised towards boat %d" % [q[1], q[2]])
		t.ok(pen[0]["rule"] == q[3], "rule %s: %s" % [RaceText.code(q[3]), RaceText.rule_text(pen[0]["rule"])])
		t.near(pen[0]["t"], q[4], 0.026, "at clip time %.2f s" % q[4])
		print("quiz %s: penalty boat %d rule %s \"%s\" at clip time %.2f s" % [q[0], pen[0]["boat"],
			RaceText.code(pen[0]["rule"]), RaceText.rule_text(pen[0]["rule"]), pen[0]["t"]])


func test_scene() -> void:
	t.begin("sail scene: GameSetup mode scenario")
	var gs := GameSetup.new()
	gs.mode = "scenario"
	gs.scenario = "port_starboard"
	var sc := (load("res://scenes/sail_test.tscn") as PackedScene).instantiate()
	sc.auto_process = false
	sc.setup = gs
	root.add_child(sc)
	sc.scripted_input = RawInput.new()
	await process_frame
	var sim: CoreSimSource = sc.sim
	t.ok(sc.scenario_run != null and sc.on_core and sc.race_mode and sim.boat_count() == 2, "the scenario's two boats")
	t.ok(not sc.racing and sc.can_spectate() and sc.viewed == 0, "the player watches boat 0")
	t.ok(sc.scenario_run.clip_time(sim) == 0.0, "the scene starts at clip time 0")
	var tick0 := sim.tick()
	for k in PS_TICKS + 100:
		sc.step_frame(SimSource.DT)
	t.ok(sc.runner.paused and sim.tick() - tick0 == PS_TICKS, "paused at the clip's end: %d ticks" % (sim.tick() - tick0))
	t.ok(int(sim.boat_rules(1)["received"]) == 1 and int(sim.boat_rules(1)["served"]) == 1,
		"the port boat was penalised in the scene and served her turn")
	sc.reset_boat()
	var sim2: CoreSimSource = sc.sim
	t.ok(sim2 != sim and not sc.runner.paused and sc.scenario_run.clip_time(sim2) == 0.0, "reset runs it again")
	sc.queue_free()
	await process_frame
