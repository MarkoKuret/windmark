extends SceneTree
## Minimal HUD tests (hud.md §1, §2, §3.1, §5, §14 for these elements) and the sail test scene run headless:
## the HUD shows the sim's live values, read back from the node text.
##   godot --headless --path game -s res://tests/hud_test.gd

var t := TestLog.new()


## A scripted boat state behind the SimSource interface.
class StubSim:
	extends SimSource
	var info := ClassInfo.new()
	var s := BoatState.new()
	var c := BoatControls.new()
	var o := BoatOutputs.new()
	var sv := SailsView.new()
	var env := {}
	var trim_table := true

	func _init() -> void:
		info.id = "stub"
		for n in ["main", "jib", "kite"]:
			var si := SailInfo.new()
			si.name = n
			si.type = {"main": "main", "jib": "jib", "kite": "spinnaker_asym"}[n]
			si.sheet_min = 0.1
			si.sheet_max = 1.2
			info.sails.append(si)
			var st := SailState.new()
			st.phase = Phase.UP if n != "kite" else Phase.DOWN
			sv.sails.append(st)
			sv.out.append(SailOutput.new())
		info.main_sail = 0
		info.front_sails = PackedInt32Array([1, 2])
		sv.front = 1

	func class_info(_b: int) -> ClassInfo:
		return info

	func state(_b: int) -> BoatState:
		return s

	func controls(_b: int) -> BoatControls:
		return c

	func outputs(_b: int) -> BoatOutputs:
		return o

	func sails(_b: int) -> SailsView:
		return sv

	func boat_env(_b: int) -> Dictionary:
		return env

	## a parabola: 1 at eps = 0, 0.98 at +-4 deg
	func trim_speed_at(_b: int, _tws: float, _awa: float, eps: float) -> float:
		if not trim_table:
			return NAN
		var k := 0.02 / pow(deg_to_rad(4.0), 2)
		return 1.0 - k * eps * eps


func _init() -> void:
	test_formats()
	test_values()
	test_twa_tack()
	test_trim_gauge()
	test_hud_text()
	test_sail_feedback()
	await test_scene()
	await test_core_scene()
	await test_core_scene_wm12()
	t.finish(self, "hud_test")


func test_formats() -> void:
	t.begin("formats")
	var K := HudFormat.KNOT
	# hud.md §1 sail name (WM-253): one name per sail type on every class, never the file's id (A 2, Spin, Code 0)
	var shown := {}
	for f in DirAccess.get_files_at(BoatClassData.repo_path("data/classes")):
		if not f.ends_with(".boat.json"):
			continue
		var d: Dictionary = BoatClassData._read_json(BoatClassData.repo_path("data/classes").path_join(f))
		for sl in d.get("sails", []):
			shown[HudFormat.sail_name(str(sl["type"]), str(sl["id"]))] = true
	t.ok(shown.keys().all(func(n: String) -> bool: return n in ["Main", "Jib", "Genoa", "Code zero", "Kite"])
		and shown.has("Kite") and shown.has("Code zero"), "every class's sails by type: %s" % [shown.keys()])
	t.ok(HudFormat.projected_time(1500.4) == "about 0:25:00", "a projected finish: about 0:25:00")
	# WM-257 wording: one colon in the OVER banner, OCS spelled out once at the gun, the gap after the finish
	t.ok(RaceText.over_banner(RaceText.Flag.I) == "OVER (I flag): round an end", RaceText.over_banner(RaceText.Flag.I))
	t.ok(RaceText.ocs_instruction(false, true) == "OCS (over early): return behind the line"
		and RaceText.ocs_instruction(true) == "OCS: return round an end", "the OCS lines")
	t.ok(HudText.gap_line("Leader", "Nora", "+0 m", 105.0, false, "Finish") == "Leader  Nora  +1:45 at the finish"
		and HudText.gap_line("Leader", "Nora", "+120 m", 25.0, true, "") == "Leader  Nora  +120 m  about +0:25",
		"the gap lines in words")
	t.ok(HudFormat.speed_kn(7.4 * K) == "7.4", "7.4 kn")
	t.ok(HudFormat.speed_kn(7.45 * K + 1e-6) == "7.5", "half away from zero")
	t.ok(HudFormat.speed_kn(0.04 * K) == "0.0", "below 0.05 shows 0.0")
	t.ok(HudFormat.speed_kn(-0.04 * K) == "0.0", "small sternway shows 0.0")
	t.ok(HudFormat.compass_deg(deg_to_rad(5.0)) == "005°", "3 digits and the degree sign")
	t.ok(HudFormat.compass_deg(deg_to_rad(359.6)) == "000°", "359.6 rounds to 000°")
	t.ok(HudFormat.compass_deg(deg_to_rad(-90.0)) == "270°", "wrapped")
	# one side convention (hud.md §1): P and S on the relative bearing as on TWA and heel, never L and R
	t.ok(HudFormat.relative_bearing(deg_to_rad(-35.0)) == "35° P", "relative bearing to port: 35° P")
	t.ok(HudFormat.relative_bearing(deg_to_rad(12.4)) == "12° S", "relative bearing to starboard: 12° S")
	t.ok(HudFormat.relative_bearing(0.001) == "0°", "dead ahead: 0°")
	t.ok(HudFormat.side_angle(deg_to_rad(42.4), "S", "P") == "42° S", "42° S")
	t.ok(HudFormat.side_angle(deg_to_rad(-38.5), "S", "P") == "39° P", "39° P")
	t.ok(HudFormat.percent(97.5) == "98", "percent")


func _ticks(v: HudValues, sim: SimSource, n: int) -> void:
	for i in n:
		v.tick(sim, 0)


func test_values() -> void:
	t.begin("values")
	var sim := StubSim.new()
	var s := sim.s
	s.v = 3.0
	s.v_filt = 3.0
	s.sog_filt_x = 3.0 * sin(deg_to_rad(45.0))
	s.sog_filt_y = 3.0 * cos(deg_to_rad(45.0))
	s.psi = deg_to_rad(45.0)
	s.phi = deg_to_rad(-11.0)
	s.h = 0.2
	sim.c.h_cmd = 0.5
	s.tws = 6.0
	s.twa = deg_to_rad(-42.0)
	s.twd_from = deg_to_rad(3.0)
	s.aws = 8.5
	s.awa = deg_to_rad(-28.0)
	sim.o.polar_speed = 3.2
	sim.o.cog = deg_to_rad(45.0)
	var v := HudValues.new()
	_ticks(v, sim, 1)
	t.near(v.bsp, 3.0, 1e-9, "BSP is v_filt")
	t.near(v.sog, 3.0, 1e-6, "SOG from the filtered ground velocity")
	t.near(rad_to_deg(v.hdg), 45.0, 1e-4, "HDG")
	t.near(v.h, 0.2, 1e-9, "rudder h")
	t.near(v.h_cmd, 0.5, 1e-9, "rudder mark h_cmd")
	t.near(rad_to_deg(v.heel), -11.0, 1e-4, "heel is phi")
	t.near(v.tws, 6.0, 1e-9, "TWS")
	t.near(rad_to_deg(v.twa), -42.0, 1e-4, "TWA")
	t.near(rad_to_deg(v.twd), 3.0, 1e-4, "TWD")
	t.near(v.aws, 8.5, 1e-9, "AWS")
	t.near(rad_to_deg(v.awa), -28.0, 1e-4, "AWA")
	t.near(v.polar_speed, 3.2, 1e-9, "polar speed: V_pol at the present TWA")
	# no display smoothing (hud.md §1): a step shows on the next tick
	s.tws = 10.0
	s.aws = 12.5
	s.phi = deg_to_rad(8.0)
	s.psi = deg_to_rad(355.0)
	_ticks(v, sim, 1)
	t.ok(v.tws == 10.0 and v.aws == 12.5 and v.heel == s.phi and v.hdg == s.psi, "steps show at once")
	sim.o.polar_speed = 0.1
	_ticks(v, sim, 1)
	t.ok(is_nan(v.polar_speed), "no polar target head to wind")


## hud.md §15: through a scripted tack the shown TWA is the core's twa every tick, with the tack letter from its sign
func test_twa_tack() -> void:
	t.begin("TWA through a tack")
	var sim := StubSim.new()
	var s := sim.s
	s.v = 3.0
	s.v_filt = 3.0
	s.twd_from = deg_to_rad(10.0)
	sim.o.polar_speed = 3.2
	var h := _hud()
	var v := h.values
	# starboard 42 deg, a 4 s turn through the wind to port, overshooting to 48 deg, back up to 42
	var worst := 0.0
	var letters_ok := true
	var peak := 0.0
	for i in 200:
		var tt := i * SimSource.DT
		var twa_deg := 42.0
		if tt >= 1.0 and tt < 5.0:
			twa_deg = 42.0 - 90.0 * (tt - 1.0) / 4.0
		elif tt >= 5.0 and tt < 6.0:
			twa_deg = -48.0 + 6.0 * (tt - 5.0)
		elif tt >= 6.0:
			twa_deg = -42.0
		s.twa = deg_to_rad(twa_deg)
		s.psi = Frames.wrap_2pi(s.twd_from - s.twa)
		h.tick(sim, 0)
		h.refresh_text()
		worst = maxf(worst, absf(Frames.angle_diff(v.twa, s.twa)))
		peak = maxf(peak, absf(rad_to_deg(v.twa)))
		var want := "TWA  %s" % HudFormat.side_angle(s.twa, "S", "P")
		if h.text_of("twa") != want:
			letters_ok = false
	t.ok(worst < 1e-6, "shown TWA = core twa every tick (worst %s rad)" % str(worst))
	t.ok(peak <= 48.0 + 1e-3, "no overshoot beyond the core's (peak %.1f deg)" % peak)
	t.ok(letters_ok, "text and tack letter follow the core's twa on the same tick")
	t.ok(h.text_of("twa") == "TWA  42° P", h.text_of("twa"))
	h.queue_free()


func test_trim_gauge() -> void:
	t.begin("trim gauge")
	var sim := StubSim.new()
	var v := HudValues.new()
	sim.c.auto_trim = true
	sim.sv.out[1].trim_error = deg_to_rad(10.0)
	_ticks(v, sim, 1)
	t.ok(v.gauges.size() == 2 and v.gauges[0].name == "main" and v.gauges[1].name == "jib", "main and the front sail")
	var g: HudValues.Gauge = v.gauges[1]
	t.ok(g.auto and g.needle == 0.0 and g.colour == HudValues.Colour.NONE, "auto: neutral needle, no colour")
	var tol := v.trim_tolerance(sim, 0, sim.s.tws, 0.0)
	t.near(rad_to_deg(tol.x), 4.0, 0.11, "tolerance from the trim_speed table (+)")
	t.near(rad_to_deg(tol.y), 4.0, 0.11, "tolerance from the trim_speed table (-)")
	sim.c.auto_trim = false
	var cases := [[1.0, HudValues.Colour.GREEN, "Flowing"], [3.0, HudValues.Colour.YELLOW, "Flowing"],
		[6.0, HudValues.Colour.RED, "Luffing: sheet in"], [-6.0, HudValues.Colour.RED, "Stalled: ease"]]
	for cs in cases:
		v = HudValues.new()
		sim.sv.out[1].trim_error = deg_to_rad(cs[0])
		_ticks(v, sim, 1)
		g = v.gauges[1]
		t.ok(g.colour == cs[1] and g.telltale == cs[2], "eps %.0f deg: colour %d, %s" % [cs[0], g.colour, g.telltale])
		t.near(g.e, clampf(cs[0] / 4.0, -2.0, 2.0), 0.03, "normalised error at %.0f deg" % cs[0])
	sim.sv.out[1].trim_error = 0.0
	sim.sv.out[1].luff_shiver = 0.8
	_ticks(v, sim, 1)
	t.ok(v.gauges[1].telltale == "Luffing: sheet in", "luff shiver > 0.5: luffing")
	sim.sv.out[1].luff_shiver = 0.0
	sim.sv.out[1].backed = true
	_ticks(v, sim, 1)
	t.ok(v.gauges[1].telltale == "Aback", "backed: aback")
	sim.sv.out[1].backed = false
	# the needle is e, unsmoothed
	v = HudValues.new()
	sim.sv.out[1].trim_error = 0.0
	_ticks(v, sim, 1)
	sim.sv.out[1].trim_error = deg_to_rad(4.0)
	_ticks(v, sim, 1)
	t.near(v.gauges[1].needle, 1.0, 0.03, "needle at e on the next tick")
	# without a table: +-2 deg
	sim.trim_table = false
	var v2 := HudValues.new()
	t.near(rad_to_deg(v2.trim_tolerance(sim, 0, 5.0, 0.5).x), 2.0, 1e-6, "no table: 2 deg")
	sim.trim_table = true
	# greyed while a sail is being hoisted
	sim.sv.sails[1].phase = SimSource.Phase.PREPARE_DROP
	_ticks(v, sim, 1)
	t.ok(v.gauges[1].greyed, "greyed during a change")
	sim.sv.sails[1].phase = SimSource.Phase.UP
	# a real class table (wm7 through FakeSim)
	var fs := FakeSim.new()
	fs.add_boat("wm7", 0, 0, deg_to_rad(320))
	var tl := v.trim_tolerance(fs, 0, fs.state(0).tws, absf(fs.state(0).awa))
	t.ok(tl.x > 0.0 and tl.x <= deg_to_rad(30.0) and tl.y > 0.0, "wm7 tolerance found (%.1f, %.1f deg)"
		% [rad_to_deg(tl.x), rad_to_deg(tl.y)])


## the texts a block paints now
static func _texts(b: HudCanvas) -> Array[String]:
	var out: Array[String] = []
	for q in b.primitives():
		if q["k"] == "text":
			out.append(q["text"])
	return out


func _hud() -> Hud:
	var h := Hud.new()
	root.add_child(h)
	return h


func test_hud_text() -> void:
	t.begin("HUD text and assist presets")
	var sim := StubSim.new()
	var s := sim.s
	s.v_filt = 3.8
	s.psi = deg_to_rad(92.0)
	s.phi = deg_to_rad(12.0)
	s.tws = 6.2
	s.twa = deg_to_rad(-44.0)
	s.twd_from = deg_to_rad(48.0)
	s.aws = 8.9
	s.awa = deg_to_rad(-29.0)
	s.h = -0.3
	sim.c.h_cmd = -0.3
	var h := _hud()
	h.tick(sim, 0)
	h.frame(0.016)
	t.ok(h.text_of("bsp") == "BSP  7.4 kn", h.text_of("bsp"))
	t.ok(h.text_of("hdg") == "HDG  092°", h.text_of("hdg"))
	t.ok(h.text_of("heel") == "Heel  12° S", h.text_of("heel"))
	t.ok(h.text_of("tws") == "TWS  12.1 kn", h.text_of("tws"))
	t.ok(h.text_of("twa") == "TWA  44° P", h.text_of("twa"))
	t.ok(h.text_of("twd") == "TWD  048°", h.text_of("twd"))
	t.ok(h.text_of("aws") == "AWS  17.3 kn", h.text_of("aws"))
	t.ok(h.text_of("awa") == "AWA  29° P", h.text_of("awa"))
	t.ok(h.text_of("sail") == "Sail  Jib", h.text_of("sail"))
	t.ok(h.text_of("rudder") == "Helm  30 % P" and h.value_of("rudder") == "30 % P", "the helm in percent: "
		+ h.text_of("rudder"))
	t.ok(h.value_of("cog") == "--" and h.text_of("cog") == "COG  ---", "no COG below 0.3 kn: " + h.text_of("cog"))
	t.ok(h.text_of("sheet") == "Sheet  AUTO", h.text_of("sheet"))
	t.ok(not h.sheet_bar.visible, "manual sheet bar hidden with auto-trim")
	t.ok(h.rudder_bar.value == -0.3 and h.rudder_bar.mark == -0.3, "rudder bar h and h_cmd mark")
	# 4 Hz refresh: a change shows up only at the next refresh
	s.v_filt = 5.0
	h.tick(sim, 0)
	h.frame(0.1)
	t.ok(h.text_of("bsp") == "BSP  7.4 kn", "text holds between refreshes")
	h.frame(0.16)
	t.ok(h.text_of("bsp") == "BSP  9.7 kn", "text refreshed after 0.25 s: " + h.text_of("bsp"))
	# manual sheet, let fly
	sim.c.auto_trim = false
	sim.c.sheet_cmd = 0.42
	sim.c.let_fly = true
	sim.sv.out[1].trim_error = deg_to_rad(6.0)
	h.tick(sim, 0)
	h.refresh_text()
	h.frame(0.016)
	t.ok(h.text_of("sheet") == "Sheet  42 %   LET FLY", h.text_of("sheet"))
	t.ok(h.sheet_bar.visible and absf(h.sheet_bar.value - 0.42) < 1e-9, "sheet bar shows u")
	var gv := h.gauge_views[1]
	t.ok(gv.show_needle and gv.colour == Hud.colours()[HudValues.Colour.RED], "standard: needle and colour")
	t.ok(gv.telltale == "Luffing: sheet in", "tell-tale")
	h.assist = Hud.Assist.MINIMAL
	h.frame(0.016)
	t.ok(not gv.show_needle and gv.colour == Hud.colours()[HudValues.Colour.NONE] and gv.telltale != "",
		"minimal: tell-tales only")
	h.assist = Hud.Assist.FULL
	h.frame(0.016)
	t.ok(gv.show_needle, "full: needle")
	# sail change and the busy flash
	sim.sv.queue = [SimSource.SailStep.new(2, SimSource.Phase.HOISTING), SimSource.SailStep.new(2, SimSource.Phase.UP)]
	sim.sv.queue_len = 2
	sim.sv.queue_pos = 0
	sim.sv.sails[2].progress = 0.4
	h.tick(sim, 0)
	h.refresh_text()
	t.ok(h.text_of("sail") == "Sail  Jib" and h.text_of("hoist") == "HOISTING KITE",
		"hud.md §5.1: the sail up in the strip, the hoist in its one cue: %s, %s" % [h.text_of("sail"), h.text_of("hoist")])
	var pc := PlayerControls.new()
	pc.busy_flash = true
	pc.messages.append(PlayerControls.MSG_AUTO_TRIM_REFUSED)
	h.frame(0.1, pc)
	t.ok(h.text_of("message") == PlayerControls.MSG_AUTO_TRIM_REFUSED and not pc.busy_flash, "controls feedback shown")
	# no em dash anywhere in the player text
	var dash := false
	for k in h.texts:
		dash = dash or h.text_of(k).contains("—") or h.value_of(k).contains("—")
	for b in h.blocks():
		for q in b.primitives():
			if q["k"] == "text":
				dash = dash or (q["text"] as String).contains("—")
	t.ok(not dash, "no em dash in HUD text")
	# the instrument page shows the values (painted in the HUD font, tabular figures)
	var page := _texts(h.inst_page)
	t.ok(page.has("BOAT SPEED") and page.has("TWA"), "instrument page captions: %s" % str(page))
	var f := HudStyle.font(600, 0.0, 40)
	t.ok(f is FontVariation and (f as FontVariation).base_font.get_font_name().begins_with("Barlow Semi Condensed")
		and (f as FontVariation).opentype_features.size() == 1, "Barlow Semi Condensed with tabular figures")
	t.ok(absf(f.get_string_size("1111", HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		- f.get_string_size("8888", HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x) < 0.5, "tabular: 1111 as wide as 8888")
	# units (hud.md §1, §16.3): the heading and TWD with the degree sign, AWS with KN in its cell's unit corner, the
	# helm in percent at Data
	h.set_density(Hud.Density.DATA)
	h.refresh_text()
	h.frame(0.016)
	page = _texts(h.inst_page)
	t.ok(page.has("092°") and page.has("048°") and page.count("KN") >= 5,
		"Data page: degree signs and the AWS unit: %s" % str(page))
	t.ok(_texts(h.helm_block).has("HELM  30 % P"), "Data helm strip: the helm in percent: %s" % str(_texts(h.helm_block)))
	h.toggle_hidden()
	t.ok(not h.visible, "hud_hide")
	h.queue_free()


## hud.md §5.2 the sail state word, §3.1 the bad air line, §5.3 the sail strip and the busy flash, at the defaults
## (auto trim, Standard, Race) and the other densities
func test_sail_feedback() -> void:
	t.begin("sail state, bad air, sail strip and busy flash (hud.md §5.2, §5.3, §3.1)")
	var sim := StubSim.new()
	sim.c.auto_trim = true
	sim.s.v_filt = 3.0
	sim.s.tws = 6.0
	sim.o.polar_speed = 3.2
	var h := _hud()
	h.screen_size = Vector2(1920, 1080)
	h.density_auto = false
	h.density = Hud.Density.RACE
	var pc := PlayerControls.new()
	pc.bind(sim, 0)
	var show := func() -> void:
		h.tick(sim, 0)
		h.refresh_text()
		h.frame(0.016, pc)
	show.call()
	t.ok(h.assist == Hud.Assist.STANDARD and pc.auto_trim, "the defaults: Standard, auto trim")
	pc.messages.append("Name tags: off")
	h.frame(0.016, pc)
	t.ok(h.text_of("message") == "Name tags: off" and pc.messages.is_empty(), "a note shows without a busy flash")
	t.ok(h.text_of("sail_state") == "" and not _texts(h.helm_block).has("LUFFING"), "sailing well: no word")
	t.ok(not h.gauge_views.any(func(g: TrimGaugeView) -> bool: return g.visible), "auto trim hides the gauges")
	# luffing (the driving sail, the jib, on the wind line) and stalled, with auto trim on, at Race
	sim.sv.out[1].luff_shiver = 0.8
	show.call()
	t.ok(h.text_of("sail_state") == "LUFFING" and _texts(h.helm_block).has("LUFFING"),
		"luffing with auto trim at Race: %s" % str(_texts(h.helm_block)))
	sim.sv.out[1].luff_shiver = 0.0
	sim.sv.out[0].luff_shiver = 0.9
	show.call()
	t.ok(h.text_of("sail_state") == "", "the main alone luffing with the jib up (it flows): no word")
	sim.sv.out[0].luff_shiver = 0.0
	sim.sv.out[1].trim_error = deg_to_rad(-6.0)
	show.call()
	t.ok(h.text_of("sail_state") == "STALLED" and _texts(h.helm_block).has("STALLED"), "stalled")
	sim.sv.out[1].trim_error = 0.0
	# in irons: inside the no-go zone (polar <= 0) and slow for 1 s
	sim.o.polar_speed = -0.4
	sim.s.v_filt = 0.2
	for i in 19:
		h.tick(sim, 0)
	h.refresh_text()
	t.ok(h.text_of("sail_state") == "", "not yet in irons after 0.95 s")
	show.call()
	t.ok(h.text_of("sail_state") == "IN IRONS" and h.colour_of("sail_state") == HudStyle.PORT, "in irons after 1 s")
	sim.s.v_filt = 2.0
	show.call()
	t.ok(h.text_of("sail_state") == "", "a tack through the wind with way on is not in irons")
	sim.o.polar_speed = 3.2
	sim.s.v_filt = 3.0
	# let fly: the player's own command answers at once and wins
	sim.sv.out[1].luff_shiver = 0.8
	pc.update(RawInput.new().press(&"let_fly"), 0.016)
	h.frame(0.016, pc)
	t.ok(h.text_of("sail_state") == "LET FLY" and _texts(h.helm_block).has("LET FLY"), "let fly: LET FLY")
	pc.update(RawInput.new(), 0.016)
	sim.sv.out[1].luff_shiver = 0.0
	show.call()
	t.ok(h.text_of("sail_state") == "", "released: gone")
	# at Glance (no labels) the word still shows: a contextual item (hud.md §16.1)
	h.density = Hud.Density.GLANCE
	sim.sv.out[1].luff_shiver = 0.8
	show.call()
	t.ok(_texts(h.helm_block).has("LUFFING"), "Glance: LUFFING")
	# manual trim: the gauges are back, the word takes the sheet value's place
	h.density = Hud.Density.RACE
	pc.auto_trim = false
	show.call()
	var tx := _texts(h.helm_block)
	t.ok(tx.has("LUFFING") and not tx.any(func(x: String) -> bool: return x.begins_with("SHEET ")),
		"manual: LUFFING in the sheet value's place: %s" % str(tx))
	pc.auto_trim = true
	sim.sv.out[1].luff_shiver = 0.0
	# bad air (hud.md §3.1): from 3 % of the wind lost to another boat's shadow, in the helm notes
	sim.env = {"wind_speed": 5.88, "wind_speed_clean": 6.0}
	show.call()
	t.ok(h.text_of("bad_air") == "", "2 %: nothing")
	sim.env = {"wind_speed": 5.52, "wind_speed_clean": 6.0}
	show.call()
	t.ok(h.text_of("bad_air") == "Bad air −8 %" and _texts(h.helm_notes).has("Bad air −8 %"),
		"8 percent: %s" % h.text_of("bad_air"))
	sim.env = {}
	show.call()
	t.ok(h.text_of("bad_air") == "", "clear air")
	# the sail strip (hud.md §5.3): each slot's key and name, the one up underlined
	show.call()
	tx = _texts(h.helm_block)
	t.ok(tx.has("1 JIB") and tx.has("2 KITE"), "Race: the sail strip %s" % str(tx))
	t.ok(not tx.has("JIB"), "the strip names the sail up, no separate sail value")
	var under := h.helm_block.primitives().filter(func(q: Dictionary) -> bool: return q["k"] == "rect" \
		and (q["col"] as Color).is_equal_approx(HudStyle.PAPER))
	t.ok(under.size() == 1, "the sail up underlined (%d)" % under.size())
	h.density = Hud.Density.GLANCE
	show.call()
	t.ok(not _texts(h.helm_block).has("1 JIB"), "Glance: no strip")
	pc.update(RawInput.new().press(&"sail_2"), 0.016)
	h.frame(0.016, pc)
	t.ok(_texts(h.helm_block).has("1 JIB"), "Glance: a sail key shows it")
	pc.stamp(0)
	for i in 200:
		h.frame(0.016, pc)
	t.ok(not _texts(h.helm_block).has("1 JIB"), "and it goes after 3 s")
	# the busy flash: a press that maps to nothing flashes the running change (the kite going up), at Glance too
	sim.sv.queue = [SimSource.SailStep.new(2, SimSource.Phase.HOISTING), SimSource.SailStep.new(2, SimSource.Phase.UP)]
	sim.sv.queue_len = 2
	sim.sv.queue_pos = 0
	sim.sv.sails[2].phase = SimSource.Phase.HOISTING
	h.tick(sim, 0)
	pc.busy_flash = true
	h.frame(0.016, pc)
	var kite_col := func() -> Color:
		for q in h.helm_block.primitives():
			if q["k"] == "text" and q["text"] == "2 KITE":
				return q["col"]
		return Color(0, 0, 0, 0)
	t.ok(_texts(h.helm_block).has("2 KITE") and (kite_col.call() as Color).is_equal_approx(HudStyle.MARK),
		"busy flash: the strip shows, the change in mark")
	h.frame(0.13, pc)
	t.ok((kite_col.call() as Color).is_equal_approx(HudStyle.PAPER), "and blinks")
	for i in 30:
		h.frame(0.05, pc)
	t.ok(not (kite_col.call() as Color).is_equal_approx(HudStyle.MARK), "the flash ends after 1.2 s")
	sim.sv.queue = []
	sim.sv.queue_len = 0
	sim.sv.sails[2].phase = SimSource.Phase.DOWN
	# on the gamepad: no keys, the highlighted slot with the set button and a mark underline
	h.density = Hud.Density.RACE
	Bindings.pad_last = true
	pc.update(RawInput.new().press(&"sail_next"), 0.016)
	show.call()
	tx = _texts(h.helm_block)
	t.ok(tx.has("JIB") and tx.has("X KITE"), "pad: names, the first step shows the highlight on the next sail, with X: %s"
		% str(tx))
	pc.update(RawInput.new().press(&"sail_next"), 0.016)
	show.call()
	tx = _texts(h.helm_block)
	t.ok(tx.has("X JIB") and tx.has("KITE"), "the next step moves it: %s" % str(tx))
	Bindings.pad_last = false
	h.free()


func test_scene() -> void:
	t.begin("sail test scene on FakeSim, live values")
	var packed := load("res://scenes/sail_test.tscn") as PackedScene
	t.ok(packed != null, "scene loads")
	var sc := packed.instantiate()
	sc.auto_process = false
	sc.sim_kind = sc.SimKind.FAKE
	root.add_child(sc)
	await process_frame  # _ready runs once the tree is up
	t.ok(sc.boat_view.model != null, "generated boat loaded (run tests/run_boat_import_test.sh first)")
	sc.light_time = 14.5
	sc.light_conditions = "hazy"
	var again: GameSetup = sc.session_setup()
	t.ok(is_equal_approx(again.light_time, 14.5) and again.light_conditions == "hazy",
		"session_setup keeps the Time and Sky picks (Race again)")
	var sea: Sea = sc.sea
	t.ok(sea != null and sc.get_node_or_null("SeaPlaceholder") == null, "Sea node in place of the placeholder plane")
	t.ok(sc.get_node_or_null("SkyDay") is SkyRig and sea.sky == sc.sky, "SkyRig present and lighting the sea")
	t.ok(sea.model.components.size() > 0, "sea has wave components (%d)" % sea.model.components.size())
	var core := FileAccess.file_exists(sc.env_source.samples_path)
	t.ok(sc.env_source.mode == (SeaEnvSource.Mode.CORE_SAMPLES if core else SeaEnvSource.Mode.PLACEHOLDER),
		"sea source: %s" % ("core Practice Waters samples" if core else "placeholder (no core samples)"))
	print("  sea: %s, %d components, Hs %.2f m" % [sc.env_source.scenario if core else "placeholder",
		sea.model.components.size(), sea.model.hs_eff])
	t.ok(sc.sim.sea_model == sea.model, "fake sim runs on the drawn sea's model")
	var r := RawInput.new()
	sc.scripted_input = r
	var dt := 1.0 / 60.0
	var sim: FakeSim = sc.sim
	var v0 := sim.state(0).v
	var st0 := Vector2(sim.state(0).pos_x, sim.state(0).pos_y)
	var clear_min := INF
	var sea_diff := 0.0
	var heave_err := 0.0
	var z_min := INF
	var z_max := -INF
	# sail 20 s, bear away (helm to port on starboard tack) for a second at 5 s, auto-trim off at 10 s and ease, camera cycle at 15 s
	for i in 1200:
		r.pressed = []
		if i == 300:
			r.press(&"helm_left")
		if i == 360:
			r.held.erase(&"helm_left")
			r.press(&"helm_centre")
		if i == 361:
			r.held.erase(&"helm_centre")
		if i == 600:
			r.press(&"auto_trim")
		if i == 601:
			r.held.erase(&"auto_trim")
			r.press(&"sheet_out")
		if i == 640:
			r.held.erase(&"sheet_out")
		if i == 900:
			r.press(&"camera_next")
		if i == 901:
			r.held.erase(&"camera_next")
		if i == 905:
			t.ok(sc.hud.text_of("message") == "Camera: onboard", "the new camera named in the helm notes: %s" % sc.hud.text_of("message"))
		sc.step_frame(dt)
		# the camera after the rig's clearance, against the drawn surface at the frame's render time
		var eye: Vector3 = sc.rig.camera.global_position
		var floor_y := sea.height_at(eye.x, -eye.z) + 0.99
		if sc.rig.mode != CameraRig.Mode.ONBOARD:
			clear_min = minf(clear_min, eye.y - floor_y)
		# the hull on the sim's sea at its tick time, the drawn sea at the same time
		var st := sim.state(0)
		var tk := float(sim.tick())
		sea_diff = maxf(sea_diff, absf(sim.sea_height(st.pos_x, st.pos_y)
			- sea.height_at(st.pos_x, st.pos_y, sim.sea_time_ms(tk))))
		heave_err = maxf(heave_err, absf(st.z - sim.boats[0].wave_hm))
		z_min = minf(z_min, st.z)
		z_max = maxf(z_max, st.z)
		await process_frame  # Sea and SeaWakes draw the frame
	t.ok(clear_min >= 0.0, "camera eye never below Sea.height_at + 0.99 (margin %.3f m)" % clear_min)
	t.ok(sea_diff < 1e-9, "sim.sea_height matches Sea.height_at at the tick time (%s m)" % str(sea_diff))
	t.ok(z_max - z_min > 0.02, "the hull heaves on the sea (z %.3f to %.3f m)" % [z_min, z_max])
	t.ok(heave_err < 0.3, "heave follows the mean sea height under the hull (%.3f m)" % heave_err)
	var hq := sc.target.sea_height as Callable
	var same := true
	var any_wave := false
	for k in 8:
		var px := st0.x + 37.0 * k - 120.0
		var py := st0.y - 23.0 * k + 90.0
		same = same and absf(hq.call(px, py) - sea.height_at(px, py)) < 1e-12
		any_wave = any_wave or absf(sea.height_at(px, py)) > 1e-3
	t.ok(same and any_wave, "camera target sea_height is Sea.height_at")
	var low := Frames.enu_to_scene(st0.x + 5.0, st0.y + 5.0, -3.0)
	var lifted := CamTypes.Clearance.new().apply(low, sc.target, dt)
	t.near(lifted.y, sea.height_at(low.x, -low.z) + 1.0, 1e-5, "a low eye is lifted to Sea.height_at + 1 m")
	var ribs: Array = sc.wakes.boat_ribbons(0)
	t.ok(ribs.size() == 2 and ribs[0].row_count() > 10 and ribs[1].row_count() > 10,
		"SeaWakes has the boat's bow and stern wakes (%s rows)" % [ribs.map(func(w): return w.row_count())])
	print("  sea checks: camera margin %.2f m, hull z %.3f to %.3f m, heave lag %.3f m, wake rows %s" % [clear_min,
		z_min, z_max, heave_err, ribs.map(func(w): return w.row_count())])
	var s := sim.state(0)
	t.ok(sim.tick() >= 399 and sim.tick() <= 401, "20 s at 60 fps is 400 ticks (%d)" % sim.tick())
	t.ok(s.v > 1.0 and s.v != v0, "the boat sails (%.2f m/s)" % s.v)
	t.ok(not sim.controls(0).auto_trim, "auto-trim switched off through the frame")
	t.ok(sim.controls(0).sheet_cmd > 0.0, "sheet eased (%.3f)" % sim.controls(0).sheet_cmd)
	t.ok(sc.rig.mode == CameraRig.Mode.ONBOARD, "camera_next went to onboard")
	var hud: Hud = sc.hud
	hud.refresh_text()
	var hv := hud.values
	t.ok(hud.text_of("bsp") == "BSP  %s kn" % HudFormat.speed_kn(s.v_filt), "BSP shows v_filt: " + hud.text_of("bsp"))
	t.ok(absf(Frames.angle_diff(hv.hdg, s.psi)) < 1e-6, "HDG is psi")
	t.ok(hud.text_of("hdg") == "HDG  %s" % HudFormat.compass_deg(hv.hdg), hud.text_of("hdg"))
	t.ok(absf(hv.tws - s.tws) < 1e-6, "TWS is tws")
	t.ok(hud.text_of("twa") == "TWA  %s" % HudFormat.side_angle(hv.twa, "S", "P"), hud.text_of("twa"))
	t.ok(hud.text_of("sheet") == "Sheet  %s %%" % HudFormat.percent(100.0 * sc.controls.sheet_cmd),
		hud.text_of("sheet"))
	t.ok(hud.rudder_bar.value == hv.h, "rudder bar live")
	var shown := ""
	for k in ["bsp", "hdg", "heel", "tws", "twa", "twd", "aws", "awa", "sail", "rudder", "sheet"]:
		shown += hud.text_of(k) + " | "
	print("  HUD: " + shown)
	sc.queue_free()
	await process_frame

	t.begin("sail test scene on FakeSim, placeholder sea")
	var ph := packed.instantiate()
	ph.auto_process = false
	ph.sim_kind = ph.SimKind.FAKE
	ph.sea_source = ph.SeaSource.PLACEHOLDER
	root.add_child(ph)
	await process_frame
	t.ok(ph.env_source.mode == SeaEnvSource.Mode.PLACEHOLDER, "placeholder source")
	t.ok(ph.sea.model.components.size() > 0 and ph.sim.sea_model == ph.sea.model, "placeholder sea shared with the sim")
	t.near(ph.sim.wind_speed, ph.wind_speed_kn * HudFormat.KNOT, 1e-9, "the scene's wind")
	for i in 120:
		ph.step_frame(dt)
		await process_frame
	t.ok(absf(ph.sim.state(0).z) > 1e-4, "the hull rides the placeholder sea")
	t.ok(ph.wakes.boat_ribbons(0)[0].row_count() > 0, "wakes on the placeholder sea")
	ph.queue_free()


## The sail test scene on the core (CoreSimSource, free sailing on practice_waters): 40 s at 60 fps with a set-and-hold
## tack, a bear-away with the kite hoisted and auto-trim off. Every frame the boat node is where the core's render pose puts it, the
## boom and the main follow the interpolated sail angle, the sails show their phases, the Sea's clock is the
## core's render time; the Sea's source is the core; the HUD shows the core's values and the local commands.
func test_core_scene() -> void:
	t.begin("sail test scene on the core")
	if not t.ok(CoreSimSource.available(), "GDExtension loaded (game/native/build.sh)"):
		return
	var packed := load("res://scenes/sail_test.tscn") as PackedScene
	var sc := packed.instantiate()
	sc.auto_process = false
	sc.sim_kind = sc.SimKind.CORE
	sc.course = ""  # empty water: the scripted tack starts on starboard (a laid course spawns on port, race.md §3.5)
	root.add_child(sc)
	await process_frame
	t.ok(sc.on_core and sc.sim is CoreSimSource, "the scene runs on CoreSimSource")
	var sim: CoreSimSource = sc.sim
	var sea: Sea = sc.sea
	var bv: BoatView = sc.boat_view
	t.ok(bv.model != null, "generated wm7 loaded")
	t.ok(sim.class_info(0).id == "wm7" and sim.boat_count() == 1, "one wm7")
	t.ok(not sim.core.has_race(), "free sailing, no race")
	t.ok(sea.source == sc.core_env and sc.core_env.sim == sim, "the Sea's source is the core (CoreEnvSource)")
	var comps := sim.sea_components()
	var same_sea := comps.size() == sea.model.components.size() and comps.size() > 0
	for i in mini(comps.size(), sea.model.components.size()):
		for k in 4:
			same_sea = same_sea and absf(float(comps[i][k]) - float(sea.model.components[i][k])) < 1e-9
	t.ok(same_sea, "drawn sea on the core's wave components (%d)" % comps.size())
	var r := RawInput.new()
	sc.scripted_input = r
	var dt := 1.0 / 60.0
	var info := sim.class_info(0)
	var main_i := info.main_sail
	var twa0 := sim.state(0).twa
	var err_pos := 0.0
	var err_ang := 0.0
	var err_clock := 0.0
	var err_boom := 0.0
	var err_main := 0.0
	var main_bent := 0
	var stop_frames := 0
	var stop_bad := 0
	var stop_max := 0.0
	var err_rudder := 0.0
	var rudder_side_bad := 0
	var err_mark := 0.0
	var vis_ok := true
	var side_ok := true
	var side_n := 0
	var lag_frames := 0
	var tacked_at := -1
	var centred := false
	var bear_at := -1
	var reaching := false
	var hoist_seen := false
	var hoist_scale_ok := true
	var puff_ok := true
	var sheet_instant := false
	var beta_prev := sim.sails(0).sails[main_i].beta
	var beta_cur := beta_prev
	var last_tick := sim.tick()
	var boom: Node3D = bv.model.find_child("boom", true, false)
	var rudder: Node3D = bv.model.find_child("rudder", true, false)
	var main_part: BoatView.SailPart = null
	for sp in bv.sail_parts:
		if sp.index == main_i:
			main_part = sp
	var pivot := Frames.body_to_model(BoatView._vec(info.physics["rig"]["boom_pivot"]))
	var main_clew0 := Frames.body_to_model(BoatView._vec(
		info.physics["sails"][main_part.id]["corners"]["clew"]["position"]))
	var axis := Frames.body_to_model(Vector3(0, 0, 1))
	for i in 2400:
		r.pressed = []
		if i == 180:
			r.hold(&"helm_right")  # set and hold: the command moves while held and stays
		if i == 200:
			r.held.erase(&"helm_right")
		if not centred and tacked_at >= 0 and sim.state(0).twa < deg_to_rad(-38.0):
			r.press(&"helm_centre")
			centred = true
		# bear away for the kite (set and hold), helm centred on a broad reach: hoisted close-hauled, a kite is
		# inside its no-go zone or overpowered and the boat stalls (sails.md §6, boat.md §7.4)
		if centred and bear_at < 0 and i >= 960:
			r.hold(&"helm_right")
			bear_at = i
		if i == bear_at + 20:
			r.held.erase(&"helm_right")
		if bear_at >= 0 and not reaching and sim.state(0).twa < deg_to_rad(-100.0):
			r.press(&"helm_centre")
			reaching = true
		if i == 1080:
			r.press(&"sail_2")  # the kite: the jib comes down, the kite goes up while the boat bears away
		if i == 1800:
			r.press(&"auto_trim")
		if i == 1801:
			r.press(&"sheet_out")
		if i == 1830:
			r.held.erase(&"sheet_out")
		sc.step_frame(dt)
		if sim.tick() != last_tick:
			beta_prev = beta_cur if sim.tick() == last_tick + 1 else sim.sails(0).sails[main_i].beta
			beta_cur = sim.sails(0).sails[main_i].beta
			last_tick = sim.tick()
		var alpha: float = sc.runner.alpha()
		# the boat node against the core's own render pose record
		var a: PackedFloat32Array = sim.core.render_pose(0, alpha)
		var tr: Transform3D = bv.transform
		err_pos = maxf(err_pos, tr.origin.distance_to(Vector3(a[0], a[2], -a[1])))
		var bow := tr.basis.z
		var port := tr.basis.x
		err_ang = maxf(err_ang, absf(Frames.angle_diff(atan2(bow.x, -bow.z), a[3])))
		err_ang = maxf(err_ang, absf(asin(clampf(bow.y, -1.0, 1.0)) - a[4]))
		err_ang = maxf(err_ang, absf(port.y - cos(a[4]) * sin(a[5])))
		# the moving parts of the level of detail shown (sail_visuals.md §11.4)
		boom = bv.levels[bv.lod]["boom"]
		rudder = bv.levels[bv.lod]["rudder"]
		err_rudder = maxf(err_rudder, (rudder.transform.basis * Vector3.BACK).distance_to(
			Basis(axis, a[6] * info.rudder_max) * Vector3.BACK))
		# bow to starboard (h > 0): the blade's trailing edge (model -Z, aft) points to starboard (model -X)
		if absf(a[6]) > 0.05:
			var trail: Vector3 = rudder.transform.basis * Vector3.FORWARD
			if signf(-trail.x) != signf(a[6]):
				rudder_side_bad += 1
		if sim.tick() > 0:
			err_clock = maxf(err_clock, absf(sea.render_time_ms - 50.0 * (sim.tick() - 1 + alpha)))
			err_clock = maxf(err_clock, absf(sea.render_time_ms - sim.render_time_ms(alpha)))
		# boom and main at the sail angle interpolated between the last two ticks, less the stop on a flying sail's
		# sheet (sail_visuals.md §7.6): only with a flying sail shown, and it only holds the main in
		var beta := Frames.wrap_pi(beta_prev + Frames.angle_diff(beta_cur, beta_prev) * alpha)
		var drawn := beta + bv.main_stop
		var flying := false
		for sp in bv.sail_parts:
			flying = flying or (sp.node.visible and BoatView.is_flying(sp.type))
		if absf(bv.main_stop) > 1e-6:
			stop_frames += 1
			stop_max = maxf(stop_max, absf(bv.main_stop))
			if not flying or absf(drawn) > absf(beta) + 1e-6 or drawn * beta < 0.0:
				stop_bad += 1
		err_boom = maxf(err_boom, absf(Frames.angle_diff(bv.boom_angle, drawn)))
		err_boom = maxf(err_boom, (boom.transform.basis * Vector3.BACK).distance_to(Basis(axis, drawn) * Vector3.BACK))
		# the main's foot turns with the boom: its placed clew at the boom's angle about the boom axis
		var mc: Vector3 = main_part.clew() - pivot
		var mr: Vector3 = Basis(axis, drawn) * (main_clew0 - pivot)
		if main_part.since == 0.0:  # bent this frame (not skipped as out of view, sail_visuals.md §11)
			err_main = maxf(err_main, absf(Frames.angle_diff(atan2(mc.x, mc.z), atan2(mr.x, mr.z))))
			main_bent += 1
		var sv := sim.sails(0)
		for sp in bv.sail_parts:
			var ph: int = sv.sails[sp.index].phase
			vis_ok = vis_ok and sp.node.visible == (ph != SimSource.Phase.DOWN or sp.index == main_i)
			if ph == SimSource.Phase.HOISTING and sp.index != main_i:
				hoist_seen = true
				hoist_scale_ok = hoist_scale_ok and sp.node.visible \
					and (sp.luff_scale < 1.0 or sp.chord_scale < 1.0)
			# sail angle sense (conventions.md §3): beta > 0 puts the clew on the starboard side (model -X)
			var clew_c: Dictionary = info.physics["sails"][sp.id]["corners"]["clew"]
			var clew := sp.clew() if sp.shape != null else sp.node.transform * Frames.body_to_model(
				BoatView._vec(clew_c["position"]))
			if sp.node.visible and absf(sp.beta) > 0.1 and ph == SimSource.Phase.UP and sp.since == 0.0:
				side_ok = side_ok and signf(clew.x) == -signf(sp.beta)
				side_n += 1
		# HUD: the helm mark and sheet are the local commands at once; the core's controls lag a step
		var hv: HudValues = sc.hud.values
		err_mark = maxf(err_mark, absf(sc.hud.rudder_bar.mark - clampf(sc.controls.h_cmd, -1.0, 1.0)))
		err_mark = maxf(err_mark, absf(hv.sheet_cmd - clampf(sc.controls.sheet_cmd, 0.0, 1.0)))
		if absf(sim.controls(0).h_cmd - sc.controls.h_cmd) > 0.01:
			lag_frames += 1
		if i == 1800:
			sheet_instant = not sc.hud.values.auto_trim and sc.hud.text_of("sheet") != "Sheet  AUTO"
		if tacked_at < 0 and twa0 > 0.0 and sim.state(0).twa < 0.0:
			tacked_at = i
		await process_frame  # the Sea draws the frame: its wind state from the core at the render time
		if i % 300 == 0:
			var w := sim.wind_state(sea.render_time_ms)
			puff_ok = puff_ok and sea.wind.get("patches", []) == w.get("patches", []) \
				and is_equal_approx(float(sea.wind.get("base_speed", 0.0)), float(w["base_speed"]))
	var tol := 1e-4
	t.ok(err_pos < tol, "boat node origin = core render pose every frame (%.7f m)" % err_pos)
	t.ok(err_ang < tol, "boat node heading, pitch and heel = core render pose (%.7f)" % err_ang)
	t.ok(err_rudder < tol, "rudder at +h * rudder_max of the render pose (%.7f)" % err_rudder)
	t.ok(rudder_side_bad == 0, "rudder trailing edge to starboard when the bow turns to starboard (%d bad frames)" % rudder_side_bad)
	t.ok(err_clock < 1e-3, "Sea clock = core render_time_ms (%.7f ms)" % err_clock)
	t.ok(err_boom < tol, "boom at the interpolated main beta less its stop on the kite sheet (%.7f)" % err_boom)
	t.ok(stop_bad == 0, "the main stops only with the kite shown, and only held in (%d frames stopped, up to %.1f deg)"
		% [stop_frames, rad_to_deg(stop_max)])
	t.ok(err_main < 0.03 and main_bent > 1200, "main foot turns with the boom (%.4f rad, %d frames bent)" % [err_main, main_bent])
	t.ok(vis_ok, "sails shown unless down")
	t.ok(side_ok and side_n > 0, "placed clews on the side of the sail angle (%d samples)" % side_n)
	t.ok(hoist_seen and hoist_scale_ok, "kite hoist drawn growing up its luff")
	t.ok(puff_ok, "the Sea's wind state (puffs) is the core's at the render time")
	t.ok(err_mark < 1e-6, "HUD helm mark and sheet are the local commands every frame (%.7f)" % err_mark)
	t.ok(lag_frames > 0, "the core's controls lag the local command (%d frames), the HUD does not" % lag_frames)
	t.ok(sheet_instant, "auto-trim off shows on the HUD in the same frame")
	t.ok(tacked_at > 0 and centred, "tacked on set-and-hold helm (frame %d)" % tacked_at)
	var s := sim.state(0)
	t.ok(s.twa < 0.0 and twa0 > 0.0, "starboard to port tack (twa %.0f to %.0f deg)" % [rad_to_deg(twa0),
		rad_to_deg(s.twa)])
	t.ok(sim.tick() >= 799 and sim.tick() <= 801, "40 s at 60 fps is 800 ticks (%d)" % sim.tick())
	t.ok(reaching and s.twa < deg_to_rad(-90.0), "bore away for the kite (twa %.0f deg)" % rad_to_deg(s.twa))
	t.ok(s.v > 1.0, "the boat sails (%.2f m/s)" % s.v)
	var ribs: Array = sc.wakes.boat_ribbons(0)
	t.ok(ribs.size() == 2 and ribs[0].row_count() > 10, "wakes from CoreSimSource.wake_state")
	var hud: Hud = sc.hud
	hud.refresh_text()
	var hv := hud.values
	t.ok(hud.text_of("bsp") == "BSP  %s kn" % HudFormat.speed_kn(s.v_filt), "BSP shows the core's v_filt: "
		+ hud.text_of("bsp"))
	t.ok(absf(Frames.angle_diff(hv.hdg, s.psi)) < 1e-6, "HDG is the core's psi")
	t.ok(absf(hv.tws - s.tws) < 1e-6, "TWS is the core's tws (%.2f vs %.2f)" % [hv.tws, s.tws])
	t.ok(absf(Frames.angle_diff(hv.twd, s.twd_from)) < 1e-6, "TWD is the core's twd_from")
	t.ok(absf(Frames.angle_diff(hv.twa, s.twa)) < 1e-6, "TWA is the core's twa")
	t.ok(hv.h == s.h and hud.rudder_bar.value == s.h, "rudder bar is the core's h")
	t.ok(hud.text_of("sheet") == "Sheet  %s %%" % HudFormat.percent(100.0 * sc.controls.sheet_cmd),
		hud.text_of("sheet"))
	t.ok(hv.sail_up == info.sails[sim.sails(0).front].name if sim.sails(0).front >= 0 else hv.sail_up == "",
		"sail shown is the core's front sail (%s)" % hv.sail_up)
	var shown := ""
	for k in ["bsp", "hdg", "heel", "tws", "twa", "twd", "aws", "awa", "sail", "rudder", "sheet"]:
		shown += hud.text_of(k) + " | "
	print("  core pose errors: %.7f m, %.7f rad; boom %.7f; main stopped %d frames, up to %.1f deg; tack at frame %d; HUD: %s"
		% [err_pos, err_ang, err_boom, stop_frames, rad_to_deg(stop_max), tacked_at, shown])
	sc.queue_free()
	await process_frame


func test_core_scene_wm12() -> void:
	t.begin("sail test scene on the core, wm12")
	if not CoreSimSource.available():
		return
	var sc := (load("res://scenes/sail_test.tscn") as PackedScene).instantiate()
	sc.auto_process = false
	sc.sim_kind = sc.SimKind.CORE
	sc.class_id = "wm12"
	root.add_child(sc)
	await process_frame
	var sim: CoreSimSource = sc.sim
	t.ok(sc.on_core and sim.class_info(0).id == "wm12", "one wm12 on the core")
	t.ok(sc.boat_view.model != null and sc.boat_view.model.find_child("wheel", true, false) != null,
		"generated wm12 with its wheel")
	var err := 0.0
	for i in 300:
		sc.step_frame(1.0 / 60.0)
		var a: PackedFloat32Array = sim.core.render_pose(0, sc.runner.alpha())
		err = maxf(err, sc.boat_view.transform.origin.distance_to(Vector3(a[0], a[2], -a[1])))
		await process_frame
	t.ok(err < 1e-4, "boat node origin = core render pose (%.7f m)" % err)
	t.ok(sim.state(0).v > 1.0, "the wm12 sails (%.2f m/s)" % sim.state(0).v)
	sc.queue_free()
	await process_frame
