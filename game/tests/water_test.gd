extends SceneTree
## Headless checks of the water renderer (water_render.md §9) against the core's samples written by
## core/tools/gen_sea_render_samples.cpp (run through tests/run_water_test.sh):
##   shaders parse; height parity (double mirror and a float32 emulation of the shader path) within 1 mm;
##   slope parity; far-field fade; puff parity within 1e-3; exposure parity within 1e-3; the venue land factor
##   (wind.md §8) against the core's wind within 1e-3 (when the GDExtension is built) and the shader's texture path
##   against the mirror; the wavelength-sorted components and the per-pixel band loop (§3.2); wake geometry; the
##   whitecaps (§4.4: none under 8 kn, cover rising with the wind and the puffs, caps riding their crests without
##   popping over 60 s); the test scene runs on every tier.
## Exit code 0 when every check passes.

const SAMPLES := "res://generated/sea/sea_render_samples.json"
const SHADERS := {
	"res://shaders/water_l.gdshader": ["comp", "puff", "expo_tex", "detail_layer"],
	"res://shaders/water_m.gdshader": ["comp", "puff", "expo_tex", "wake_tex"],
	"res://shaders/water_h.gdshader": ["comp", "puff", "expo_tex", "wake_tex"],
	"res://shaders/sky.gdshader": ["sky_horizon", "sky_zenith", "sun_dir"],
	"res://shaders/sky_l.gdshader": ["sky_horizon", "sky_zenith", "sun_dir", "cloud_cover"],
	"res://shaders/wake.gdshader": ["comp", "grid_q"],
	"res://shaders/wake_normal.gdshader": [],
}

var failures := 0
var _f := PackedFloat32Array([0.0])
var _scene_frames := 0
var _scene: Node
var _tiers_left: Array = []


var _last_glow := 0.0   # the bubble glow of the last _caps_drawn

func f32(x: float) -> float:
	_f[0] = x
	return _f[0]


func sci(x: float) -> String:
	return String.num_scientific(x) if x != 0.0 else "0"


func check(ok: bool, what: String) -> void:
	if ok:
		print("  ok  ", what)
	else:
		failures += 1
		print("FAIL  ", what)


func _init() -> void:
	print("water renderer checks")
	check_shaders()
	check_bake_cache()
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAMPLES)) if FileAccess.file_exists(SAMPLES) else null
	check(data is Dictionary, "core samples at %s (run tests/run_water_test.sh)" % SAMPLES)
	if data is Dictionary:
		for sc in data["scenarios"]:
			check_heights(sc)
			if sc.has("puffs"):
				check_puffs(sc)
				check_exposure(sc)
	check_fade()
	check_band_slope(data["scenarios"] if data is Dictionary else [])
	check_land_core()
	check_wake_ribbon()
	check_whitecaps()
	check_wind_roughness()
	_tiers_left = [SeaQuality.Tier.L, SeaQuality.Tier.M, SeaQuality.Tier.H]
	_start_scene()


## PERFORMANCE.md A6: the whitecap texture and the grade LUT read back from the disk cache are the bytes that were
## built; with the cache off they are built every time.
func check_bake_cache() -> void:
	BakeCache.clear()
	BakeCache.enabled = false
	var built := SeaTextures.caps_image().get_data()
	var g: Dictionary = Daylight.light(Daylight.DEFAULT_SITE, 14.0, "fair")["grade"]
	var lut_built := LookFx.lut_images(g)
	BakeCache.enabled = true
	BakeCache.hits = 0
	BakeCache.misses = 0
	SeaTextures._caps_image = null
	var t0 := Time.get_ticks_usec()
	var first := SeaTextures.caps_image().get_data()
	var t1 := Time.get_ticks_usec()
	SeaTextures._caps_image = null
	var second := SeaTextures.caps_image().get_data()
	var t2 := Time.get_ticks_usec()
	check(BakeCache.misses == 1 and BakeCache.hits == 1, "caps texture: built once, read back once")
	check(first == built and second == built, "caps texture from the cache: the same bytes (%d)" % built.size())
	check(SeaTextures.caps_image().has_mipmaps(), "caps texture from the cache has mipmaps")
	print("  caps texture: built in %d ms, from the cache in %d ms" % [(t1 - t0) / 1000, (t2 - t1) / 1000])
	var lut_first := LookFx.lut_images(g)
	var lut_second := LookFx.lut_images(g)
	var same := lut_second.size() == lut_built.size()
	for i in mini(lut_second.size(), lut_built.size()):
		same = same and lut_second[i].get_data() == lut_built[i].get_data() and lut_first[i].get_data() == lut_built[i].get_data()
	check(same and BakeCache.hits == 2 and BakeCache.misses == 2, "grade LUT from the cache: the same %d slices" % lut_built.size())
	var other: Dictionary = Daylight.light(Daylight.DEFAULT_SITE, 14.0, "overcast")["grade"]
	var lut_other := LookFx.lut_images(other)
	check(lut_other[16].get_data() != lut_built[16].get_data(), "another grade is another bake")
	BakeCache.clear()


func check_shaders() -> void:
	for path in SHADERS:
		var s := load(path) as Shader
		var names := []
		for u in s.get_shader_uniform_list():
			names.append(u["name"])
		var ok: bool = s != null and (names.size() > 0 or SHADERS[path].is_empty())
		for n in SHADERS[path]:
			ok = ok and names.has(n)
		check(ok, "shader %s parses (%d uniforms)" % [path.get_file(), names.size()])


## §9.1 height parity at tick times, points up to 8 km, times up to 4 h.
func check_heights(sc: Dictionary) -> void:
	var m := SeaModel.new()
	m.set_components(sc["components"])
	m.set_exposure(sc["exposure"] if sc["exposure"] is Dictionary else {})
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var worst_d := 0.0
	var worst_s := 0.0
	var worst_slope := 0.0
	for h in sc["heights"]:
		var x: float = h[0]
		var y: float = h[1]
		var t: float = h[2]
		var core: float = h[3]
		worst_d = maxf(worst_d, absf(m.height(x, y, t) - core))
		# shader path: camera within 25 m of the point, phases in double then float, float arithmetic
		var ox := float(f32(x + rng.randf_range(-25.0, 25.0)))
		var oy := float(f32(y + rng.randf_range(-25.0, 25.0)))
		var ph := m.phases(t, ox, oy)
		var xl := f32(x - ox)
		var yl := f32(y - oy)
		var eta := 0.0
		for i in m.components.size():
			var c: Array = m.components[i]
			var arg := f32(f32(f32(f32(c[1]) * xl) + f32(f32(c[2]) * yl)) + f32(ph[i]))
			var fr := f32(arg - floor(arg))
			eta = f32(eta + f32(f32(c[0]) * f32(cos(f32(f32(TAU) * fr)))))
		var e := f32(m.exposure_at(float(f32(ox + xl)), float(f32(oy + yl))))
		worst_s = maxf(worst_s, absf(f32(eta * e) - core))
		var sl := m.slope(x, y, t)
		worst_slope = maxf(worst_slope, maxf(absf(sl.x - h[4]), absf(sl.y - h[5])))
	check(worst_d <= 0.001, "%s: double mirror height within 1 mm of the core (worst %s m, %d points)" % [
			sc["name"], sci(worst_d), sc["heights"].size()])
	check(worst_s <= 0.001, "%s: float shader path within 1 mm of the core (worst %s m)" % [sc["name"], sci(worst_s)])
	check(worst_slope <= 1e-3, "%s: slope within 1e-3 of the core (worst %s)" % [sc["name"], sci(worst_slope)])


## §9.3 puff parity: the shader's m (mirror, camera-relative uniforms) equals the core's puff_factor.
func check_puffs(sc: Dictionary) -> void:
	var w: Dictionary = sc["wind"]
	var tile: float = w["puff_tile"]
	var lo: float = 1.0 - w["cap_down"]
	var hi: float = 1.0 + w["cap_up"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var worst := 0.0
	var n := 0
	var inside := 0
	for p in sc["puffs"]:
		# a camera somewhere over the area, so the camera-relative packing and the tile wrap are exercised
		var ox := rng.randf_range(-1500.0, 1500.0)
		var oy := rng.randf_range(-1500.0, 1500.0)
		var packed := SeaModel.pack_puffs(p["patches"], ox, oy, tile)
		for s in p["samples"]:
			var mm := SeaModel.puff_factor_local(float(s[0]) - ox, float(s[1]) - oy, packed, tile, lo, hi)
			worst = maxf(worst, absf(mm - s[2]))
			n += 1
			if absf(s[2] - 1.0) > 1e-6:
				inside += 1
	check(worst <= 1e-3, "%s: puff factor within 1e-3 of the core (worst %s, %d points, %d in a patch)" % [
			sc["name"], sci(worst), n, inside])


## §9.4 exposure parity at random points.
func check_exposure(sc: Dictionary) -> void:
	var m := SeaModel.new()
	m.set_exposure(sc["exposure"])
	var worst := 0.0
	for s in sc["exposure_samples"]:
		worst = maxf(worst, absf(m.exposure_at(s[0], s[1]) - s[2]))
	check(worst <= 1e-3, "%s: exposure within 1e-3 of the core (worst %s, %d points)" % [
			sc["name"], sci(worst), sc["exposure_samples"].size()])


## §4.3 venue land factor: SeaModel.land_factor_at (the mirror of wind.md §8 on the venue file) against the
## core's clean wind over its base speed (puffs off) at random points and directions. Skipped without the core.
func check_land_core() -> void:
	if not CoreSimSource.available():
		print("  --  land factor against the core: skipped (no GDExtension, game/native/build.sh)")
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var worst := 0.0
	var n := 0
	var lo := 1.0
	for from_deg in [0.0, 10.0, 44.0, 100.0, 181.0, 225.0, 300.0, 359.0]:
		var cs := CoreSimSource.new()
		cs.settings = {"puffs": false, "wind_speed": 8.0, "wind_from": deg_to_rad(from_deg)}
		if not cs.create("practice_waters"):
			check(false, "land factor: core world on practice_waters (%s)" % cs.last_error())
			return
		var w := cs.wind_state(0)
		var m := SeaModel.new()
		m.set_wind_field(SeaEnvSource.read_wind_field(cs.venue_path))
		for i in 250:
			var x := rng.randf_range(-3200.0, 3200.0)
			var y := rng.randf_range(-3200.0, 3200.0)
			var f := m.land_factor_at(x, y, w["global_from"])
			worst = maxf(worst, absf(cs.wind_clean(x, y).x / w["base_speed"] - f))
			lo = minf(lo, f)
			n += 1
	check(lo < 0.9, "land factor: Practice Waters field slows the wind somewhere (lowest %.3f)" % lo)
	check(worst <= 1e-3, "land factor within 1e-3 of the core's wind (worst %s, %d points)" % [sci(worst), n])


## §4.3 the shader's land path on the uploaded texture (float32 emulation of wm_land) against the mirror, and
## the texture following the wind direction.
func check_land_scene(sea: Sea, tier: String) -> void:
	if sea.model.wind_field.is_empty():
		check(false, "scene tier %s: the venue wind field reached the Sea" % tier)
		return
	var from: float = sea.wind.get("global_from", 0.0)
	var up := sea.land_upload()
	var s := SeaModel.land_sectors(from)
	check(up.size() == 3 and up[0] == s[0], "scene tier %s: land texture holds sectors %s for the wind from %.1f deg" % [
			tier, str(s.slice(0, 2)), rad_to_deg(from)])
	var rg: PackedFloat32Array = (up[2] as PackedByteArray).to_float32_array()
	var g := sea.model.wind_field
	var tw := f32(sea.material.get_shader_parameter("land_tw"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var worst := 0.0
	for i in 2000:
		var x := rng.randf_range(-3200.0, 3200.0)
		var y := rng.randf_range(-3200.0, 3200.0)
		worst = maxf(worst, absf(_land_emulated(x, y, g, rg, tw) - sea.model.land_factor_at(x, y, from)))
	check(worst <= 1e-3, "scene tier %s: shader land factor within 1e-3 of the mirror (worst %s)" % [tier, sci(worst)])
	# a direction a sector on uploads the next pair on the following frame
	sea.use_internal_clock = false
	var k_next: int = (int(s[0]) + 1) & 7
	sea._update_land(float(k_next) * PI * 0.25 + 0.1)
	check(sea.land_upload()[0] == k_next, "scene tier %s: land texture follows the wind into the next sector" % tier)


## §4.6 the sun's shadows follow the tier: cascades, distance, blend, bias; the sea takes shadows on M and H only;
## the sea, the wakes and the spray cast none.
func check_shadows(sea: Sea, t: Dictionary) -> void:
	var sun: DirectionalLight3D = (_scene.get_node("SkyDay") as SkyRig).sun()
	var want_mode := SeaQuality.shadow_mode(t["shadow_splits"])
	var sp: Array = SeaQuality.shadow_splits(t)
	var ok: bool = sun != null and sun.shadow_enabled and sun.directional_shadow_mode == want_mode \
			and is_equal_approx(sun.directional_shadow_max_distance, t["shadow_distance"]) \
			and (t["shadow_splits"] < 2 or is_equal_approx(sun.directional_shadow_split_1, sp[0])) \
			and (t["shadow_splits"] < 4 or (is_equal_approx(sun.directional_shadow_split_2, sp[1])
				and is_equal_approx(sun.directional_shadow_split_3, sp[2]))) \
			and sun.directional_shadow_blend_splits == t["shadow_blend"]
	check(ok, "scene tier %s: sun shadows %d cascades to %.0f m, splits %s" % [t["name"], t["shadow_splits"],
			t["shadow_distance"], sp])
	# the chase camera (24.5 m) sees its boat inside one cascade: the boat spans about 15 to 35 m
	var edges := [0.0]
	for k in t["shadow_splits"] - 1:
		edges.append(float(sp[k]) * float(t["shadow_distance"]))
	edges.append(float(t["shadow_distance"]))
	var one := false
	for k in edges.size() - 1:
		one = one or (edges[k] <= 15.0 and edges[k + 1] >= 35.0)
	check(one, "scene tier %s: the chase distance (15 to 35 m) lies in one cascade (edges %s m)" % [t["name"], edges])
	# and before the fade (the last 20 %), so the chase boat's shadows are whole
	check(0.8 * float(t["shadow_distance"]) >= 35.0, "scene tier %s: the shadows fade from %.0f m, past the chase boat"
			% [t["name"], 0.8 * float(t["shadow_distance"])])
	var want_soft: int = t["shadow_soft"]
	check(want_soft == RenderingServer.SHADOW_QUALITY_HARD if t["name"] == "L" else want_soft > 0,
			"scene tier %s: shadow filter %d (hard on L only)" % [t["name"], want_soft])
	check(is_equal_approx(sun.shadow_bias, SeaQuality.SHADOW_BIAS) and is_equal_approx(sun.shadow_normal_bias,
			SeaQuality.SHADOW_NORMAL_BIAS) and sun.directional_shadow_pancake_size >= 30.0,
			"scene tier %s: shadow bias %.2f, normal bias %.1f, pancake %.0f m" % [t["name"], sun.shadow_bias,
			sun.shadow_normal_bias, sun.directional_shadow_pancake_size])
	var code: String = (sea.material.shader as Shader).code
	check(code.contains("WM_NO_SHADOWS") != bool(t["sea_shadows"]),
			"scene tier %s: the sea %s shadows" % [t["name"], "takes" if t["sea_shadows"] else "takes no"])
	check(code.contains("WM_FADED_SLOPE") == bool(t["faded_slope"]),
			"scene tier %s: %s per-pixel slope of faded waves" % [t["name"], "the" if t["faded_slope"] else "no"])
	var casts := 0
	for n in _scene.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and (g.get_parent() is Sea or g.get_parent() is SeaWakes or g.get_parent() is BoatShadows):
			casts += 1
	check(casts == 0, "scene tier %s: sea, wakes, spray and drawn shadows cast no shadows" % t["name"])


## §5 bow wave and mist: a boat sails straight on flat water at a set speed ratio for 3 s of render time on a
## tier; returns {wave: bow wave vertex count, mist: sprites alive, min_size, max_alpha, spray_nodes}.
func _sail_bow(tier: SeaQuality.Tier, ratio: float, heel := 0.0) -> Dictionary:
	var holder := Node3D.new()
	var sea := Sea.new()
	sea.quality = tier
	holder.add_child(sea)
	var wakes := SeaWakes.new()
	holder.add_child(wakes)
	wakes.sea = sea
	root.add_child(holder)
	# the mist pulse phase (global randf) and the sprites (the node's RNG) are random: fixed for a repeatable test
	seed(7)
	wakes._rng.seed = 7
	var lwl := 6.8
	var v := ratio * 1.34 * sqrt(lwl / 0.3048) * 0.51444447
	var out := {"mist": 0, "min_size": INF, "max_alpha": 0.0}
	for f in 180:
		var t := f / 60.0
		sea.render_time_ms = 1000.0 * t
		sea.update_frame(Vector3(0.0, 5.0, -v * t + 15.0))
		wakes.update_boat(1, {"x": 0.0, "y": v * t, "z": 0.0, "psi": 0.0, "heel": heel, "pitch": 0.0, "lwl": lwl,
			"bwl": 2.0, "transom_width": 1.6, "bow_x": 0.5 * lwl, "stern_x": -0.5 * lwl, "own": true})
		wakes._process(1.0 / 60.0)
	for m in wakes.mist_sprites():
		var look := BowWave.mist_look(m)
		out["min_size"] = minf(out["min_size"], look.x)
		out["max_alpha"] = maxf(out["max_alpha"], look.y)
	out["mist"] = wakes.mist_sprites().size()
	out["spray_nodes"] = wakes.get_node_or_null("Spray") != null
	# no bow wave sheet is drawn (removed 2026-10-16): only the two ribbons per boat and the mist
	var meshes := 0
	for c in wakes.get_children():
		if c is MeshInstance3D:
			meshes += 1
	out["meshes"] = meshes
	holder.free()
	return out


func check_bow_spray() -> void:
	var slow := _sail_bow(SeaQuality.Tier.H, 0.2)
	check(slow["mist"] == 0, "bow: no mist at speed ratio 0.2")
	var mid := _sail_bow(SeaQuality.Tier.H, 0.45)
	check(mid["mist"] == 0, "bow: no mist at speed ratio 0.45 on flat water")
	var fast := _sail_bow(SeaQuality.Tier.H, 1.0, 0.3)
	check(fast["meshes"] == 2, "bow: no bow wave sheet, the boat's two wake ribbons only (%d meshes)" % fast["meshes"])
	check(fast["mist"] > 5 and fast["min_size"] >= 0.5 and fast["max_alpha"] <= BowWave.MIST_ALPHA + 1e-6,
		"bow: mist at hull speed, %d soft sprites of at least 0.5 m (smallest %.2f m), alpha at most %.2f" % [
		fast["mist"], fast["min_size"], fast["max_alpha"]])
	check(not fast["spray_nodes"], "bow: no spray particles drawn (no dots)")
	# impact bursts (§5): a bow sinking into the sea at 1 m/s for 0.3 s, at speed and slowly
	var drv := BowWave.Drivers.new()
	var steady := BowWave.Drivers.new()
	var slow_drv := BowWave.Drivers.new()
	var rel := 0.5
	var n_burst := 0
	var n_steady := 0
	var top := 0.0
	for k in 40:
		var sink := 1.0 if k >= 10 and k < 16 else 0.0
		rel -= sink * 0.05
		drv.advance(0.05, 9.0, 2.5, rel)
		steady.advance(0.05, 9.0, 2.5, 0.5)
		slow_drv.advance(0.05, 0.8, 0.2, rel)
		top = maxf(top, BowWave.burst(drv))
		if k >= 10 and k < 22:
			n_burst += BowWave.mist_count(drv, 1.0, 0.05)
			n_steady += BowWave.mist_count(steady, 1.0, 0.05)
	check(top > 1.2 and BowWave.burst(drv) < 0.2, "bow: the impact bursts (I %.2f) and dies down within a second (%.2f)" % [
			top, BowWave.burst(drv)])
	check(n_burst > 2 * n_steady, "bow: an impact throws more spray (%d sprites in 0.6 s, %d riding steadily)" % [n_burst, n_steady])
	check(BowWave.burst(slow_drv) == 0.0, "bow: no burst at speed ratio 0.2")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	# at the peak of an impact: droplet sheets thrown flat and outboard, falling like water, short-lived
	var drv_peak := BowWave.Drivers.new()
	drv_peak.ratio = 2.5
	drv_peak.v = 9.0
	drv_peak.impact = 1.2
	var n_drop := 0
	var flat := true
	for k in 200:
		var spr := BowWave.mist_sprite({"lwl": 6.8, "bwl": 2.2}, drv_peak, 0.0, Vector2.ZERO, rng)
		if float(spr.get("k", 0.0)) < 0.5:
			continue
		n_drop += 1
		var vel: Vector3 = spr["vel"]
		flat = flat and Vector2(vel.x, vel.y).length() > 1.5 * vel.z and float(spr["life"]) <= 0.6 \
				and float(spr["g"]) > 9.0 and float(spr["s1"]) <= 0.9 and float(spr["a"]) <= 2.2
	check(n_drop > 100 and n_drop < 180 and flat,
			"bow: at impact %d of 200 sprites are droplet sheets: flat, fast-falling, short-lived, at most 0.9 m" % n_drop)
	var low_tier := _sail_bow(SeaQuality.Tier.L, 1.0)
	check(low_tier["mist"] == 0, "bow: tier L draws no mist")


## A Sea with SeaWakes but no boat has no wake buffer; the first boat makes it, removing it drops it, and a tier
## change drops it until wakes are drawn again.
## §5 "Per hull", §9 test 6: a catamaran sailing north at speed lays a bow and a transom ribbon from each hull, at the
## hull's y and none between the hulls; heeled with the windward hull clear of the water, only the leeward hull lays
## visible rows; on tier M it takes two of the seven places. A monohull's wake has one pair of ribbons.
func check_cat_wakes() -> void:
	var holder := Node3D.new()
	var sea := Sea.new()
	sea.quality = SeaQuality.Tier.H
	holder.add_child(sea)
	var wakes := SeaWakes.new()
	wakes.use_reference = true   # the rows read on the references (the native ribbons draw the same, wakes_native_test)
	holder.add_child(wakes)
	wakes.sea = sea
	root.add_child(holder)
	seed(7)
	wakes._rng.seed = 7
	var c := 1.1
	var v := 6.0
	var cat := {"z": 0.0, "psi": 0.0, "heel": 0.0, "pitch": 0.0, "lwl": 5.92, "bwl": 0.34, "transom_width": 0.3,
		"bow_x": 2.96, "stern_x": -2.96, "own": true, "hulls": PackedFloat32Array([c, -c]), "draft": 0.19}
	var mono := {"z": 0.0, "psi": 0.0, "heel": 0.0, "pitch": 0.0, "lwl": 6.8, "bwl": 2.2, "transom_width": 1.6,
		"bow_x": 3.4, "stern_x": -3.4, "own": false}
	for f in 120:
		var t := f / 60.0
		sea.render_time_ms = 1000.0 * t
		sea.update_frame(Vector3(0.0, 5.0, -v * t + 15.0))
		cat["x"] = 0.0
		cat["y"] = v * t
		wakes.update_boat(0, cat.duplicate())
		mono["x"] = 30.0
		mono["y"] = v * t
		wakes.update_boat(1, mono.duplicate())
		wakes._process(1.0 / 60.0)
	var ribs: Array = wakes.boat_ribbons(0)
	check(ribs.size() == 4 and wakes.boat_ribbons(1).size() == 2,
		"cat wakes: a bow and a transom ribbon per hull (%d), a monohull's pair (%d)" % [ribs.size(), wakes.boat_ribbons(1).size()])
	# heading north: port is west (-x); hull 0 is the port hull, its ribbons first
	var near_ok := true
	var between := 0
	for k in ribs.size():
		var want := -c if k < 2 else c
		var rib: WakeRibbonRef = ribs[k]
		for row in rib.rows:
			var px: float = (row["p"] as Vector2).x
			near_ok = near_ok and absf(px - want) < 0.05
			if absf(px) < 0.5 * c:
				between += 1
	check(near_ok and between == 0, "cat wakes: every row on its hull's line (x = -/+%.1f m), none between the hulls" % c)
	# heeled to starboard 0.3 rad with the port hull clear (the centreline risen by c sin(heel)): only the starboard
	# hull's new rows are visible
	cat["heel"] = 0.3
	cat["z"] = c * sin(0.3)
	var t0 := 2.0
	for f in 60:
		var t := t0 + f / 60.0
		sea.render_time_ms = 1000.0 * t
		sea.update_frame(Vector3(0.0, 5.0, -v * t + 15.0))
		cat["y"] = v * t
		wakes.update_boat(0, cat.duplicate())
		wakes._process(1.0 / 60.0)
	var vis := [0, 0, 0, 0]
	for k in ribs.size():
		for row in (ribs[k] as WakeRibbonRef).rows:
			if row["t"] > t0 + 0.2 and row["visible"]:
				vis[k] += 1
	check(vis[0] == 0 and vis[1] == 0 and vis[2] > 10 and vis[3] > 10,
		"cat wakes: the flying windward hull lays no foam, the leeward one does (visible rows %s)" % [vis])
	holder.free()
	# tier M: seven hulls' places, the own catamaran's two first; the others nearest first while places last
	var w := SeaWakes.new()
	var ids_cat := [10, 12]
	for id in [10, 11, 12, 13, 14, 15, 16, 17]:
		var st := {"x": 0.0 if id == 10 else 10.0 * (id - 10), "y": 0.0, "own": id == 10}
		if id in ids_cat:
			st["hulls"] = PackedFloat32Array([c, -c])
		w.update_boat(id, st)
	var sel := w._select(SeaQuality.get_tier(SeaQuality.Tier.M), Vector2.ZERO)
	var hulls := 0
	for id in sel:
		hulls += 2 if id in ids_cat else 1
	check(sel.has(10) and sel.has(12) and hulls <= 7 and hulls >= 6,
		"cat wakes: tier M draws at most seven hulls' wakes, a catamaran two of them (%s: %d hulls)" % [sel.keys(), hulls])
	var w2 := SeaWakes.new()
	for id in 9:
		w2.update_boat(id, {"x": 10.0 * id, "y": 0.0, "own": id == 0})
	check(w2._select(SeaQuality.get_tier(SeaQuality.Tier.M), Vector2.ZERO).size() == 7,
		"cat wakes: a monohull fleet on tier M: own boat and the 6 nearest, as before")
	w.free()
	w2.free()


func check_wake_buffer_lifecycle() -> void:
	var holder := Node3D.new()
	var sea := Sea.new()
	sea.quality = SeaQuality.Tier.M
	holder.add_child(sea)
	var wakes := SeaWakes.new()
	holder.add_child(wakes)
	wakes.sea = sea
	root.add_child(holder)
	sea.update_frame(Vector3.ZERO)
	wakes._process(0.016)
	check(wakes.wake_buffer() == null, "wakes: no wake buffer without boats")
	wakes.update_boat(5, {"x": 0.0, "y": 0.0, "psi": 0.0, "own": true})
	sea.render_time_ms += 16.0
	wakes._process(0.016)
	check(wakes.wake_buffer() != null, "wakes: the first boat makes the wake buffer")
	sea.quality = SeaQuality.Tier.L
	wakes._process(0.016)
	check(wakes.wake_buffer() == null, "wakes: no wake buffer on tier L")
	sea.quality = SeaQuality.Tier.H
	wakes._process(0.016)
	check(wakes.wake_buffer() != null, "wakes: wake buffer again on tier H")
	wakes.remove_boat(5)
	wakes._process(0.016)
	check(wakes.wake_buffer() == null, "wakes: wake buffer dropped with the last boat")
	holder.queue_free()


func _land_emulated(x: float, y: float, g: Dictionary, rg: PackedFloat32Array, tw: float) -> float:
	var nx: int = g["nx"]
	var ny: int = g["ny"]
	var px := f32(x)
	var py := f32(y)
	if px < g["x0"] or py < g["y0"] or px > g["x0"] + (nx - 1) * g["dx"] or py > g["y0"] + (ny - 1) * g["dy"]:
		return 1.0
	var u := f32((px - g["x0"]) / g["dx"])
	var v := f32((py - g["y0"]) / g["dy"])
	var i := mini(int(u), nx - 2)
	var j := mini(int(v), ny - 2)
	var tx := f32(u - i)
	var ty := f32(v - j)
	var out := [0.0, 0.0]
	for c in 2:
		var r0 := lerpf(rg[2 * (j * nx + i) + c], rg[2 * (j * nx + i + 1) + c], tx)
		var r1 := lerpf(rg[2 * ((j + 1) * nx + i) + c], rg[2 * ((j + 1) * nx + i + 1) + c], tx)
		out[c] = f32(lerpf(r0, r1, ty))
	return f32(lerpf(out[0], out[1], tw))


## §9.2 far-field fade: the typical height the grid fade removes (2 sigma of the removed components) in pixels
## of the tier's reference screen (60 deg vertical field of view), by distance from the camera, for the reference
## sea states (fetch 10 km at 10 to 25 kn, and 20 kn with a 0.8 m swell). Must stay below 3 px up to 3 km.
func check_fade() -> void:
	var src := SeaEnvSource.new()
	src.fetch_m = 10000.0
	var dists := [5.0, 10.0, 25.0, 50.0, 100.0, 200.0, 400.0, 800.0, 1600.0, 3000.0]
	var screen := {SeaQuality.Tier.L: 720.0, SeaQuality.Tier.M: 800.0, SeaQuality.Tier.H: 1080.0}
	var worst := 0.0
	print("  far-field fade: removed height (2 sigma) in pixels by distance (m)")
	print("      sea           tier " + " ".join(dists.map(func(d): return "%6d" % d)))
	for case in [[10.0, 0.0], [15.0, 0.0], [20.0, 0.0], [25.0, 0.0], [20.0, 0.8]]:
		src.wind_kn = case[0]
		var comps := src._placeholder_components()
		if case[1] > 0.0:
			comps.append_array(_swell(case[1], 8.0, 1.0))
		var m := SeaModel.new()
		m.set_components(comps)
		for tier in [SeaQuality.Tier.L, SeaQuality.Tier.M, SeaQuality.Tier.H]:
			var t := SeaQuality.get_tier(tier)
			var q := SeaRadialGrid.ratio(t["rings"])
			var row := []
			for d in dists:
				var s := SeaRadialGrid.spacing(d, q, t["segments"])
				var px: float = d * 2.0 * tan(deg_to_rad(30.0)) / screen[tier]
				var e := 2.0 * m.faded_sigma(s) / px
				worst = maxf(worst, e)
				row.append("%6.2f" % e)
			print("      %2d kn%s  %s    %s" % [case[0], " + swell" if case[1] > 0.0 else "        ", t["name"],
					" ".join(row)])
	src.free()
	check(worst < 3.0, "far-field fade: removed height below 3 px up to 3 km on every tier (worst %.2f px)" % worst)


## water_render.md §3.2: SeaModel sorts the components by wavelength, longest first, with `wavelengths` matching
## them; the shader's band loop (wm_faded_slope: skip lam >= 4 s, stop at lam <= 2 px) equals the sum over every
## component with the full weights (1 - fade(s)) * fade(px).
func check_band_slope(scenarios: Array) -> void:
	var seas := []
	for sc in scenarios:
		seas.append(sc["components"])
	var src := SeaEnvSource.new()
	src.fetch_m = 10000.0
	src.wind_kn = 20.0
	var c20 := src._placeholder_components()
	c20.append_array(_swell(0.8, 8.0, 1.0))
	c20.reverse()  # unsorted input
	seas.append(c20)
	src.free()
	var sorted_ok := true
	var lam_ok := true
	var same_set := true
	var worst := 0.0
	var max_band := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for comps in seas:
		var m := SeaModel.new()
		m.set_components(comps)
		var n := m.components.size()
		lam_ok = lam_ok and m.wavelengths.size() == n
		for i in n:
			var c: Array = m.components[i]
			lam_ok = lam_ok and absf(m.wavelengths[i] - SeaModel.wavelength(c[1], c[2])) <= 1e-6 * m.wavelengths[i]
			if i > 0:
				sorted_ok = sorted_ok and m.wavelengths[i] <= m.wavelengths[i - 1]
		# the same components as the input (a permutation)
		var keys := {}
		for c in m.components:
			keys[str(c)] = true
		for i in mini(comps.size(), SeaModel.MAX_COMPONENTS):
			var c: Array = comps[i]
			same_set = same_set and keys.has(str([float(c[0]), float(c[1]), float(c[2]), float(c[3]), int(c[4])]))
		for k in 400:
			var s := exp(rng.randf_range(log(0.2), log(500.0)))
			var px := exp(rng.randf_range(log(0.002), log(20.0)))
			var x := rng.randf_range(-3000.0, 3000.0)
			var y := rng.randf_range(-3000.0, 3000.0)
			var full := Vector2.ZERO
			var band := Vector2.ZERO
			var mag := 0.0
			var n_band := 0
			for i in n:
				var c: Array = m.components[i]
				var g: Vector2 = Vector2(c[1], c[2]) * (c[0] * TAU * -sin(TAU * fposmod(c[1] * x + c[2] * y + c[3], 1.0)))
				full += (1.0 - SeaModel.fade(c[1], c[2], s)) * SeaModel.fade(c[1], c[2], px) * g
				mag += absf(c[0]) * TAU * Vector2(c[1], c[2]).length()
			for i in n:
				var lam: float = m.wavelengths[i]
				if lam >= 4.0 * s:
					continue
				if lam <= 2.0 * px:
					break
				var c: Array = m.components[i]
				var g: Vector2 = Vector2(c[1], c[2]) * (c[0] * TAU * -sin(TAU * fposmod(c[1] * x + c[2] * y + c[3], 1.0)))
				band += (1.0 - smoothstep(2.0, 4.0, lam / s)) * smoothstep(2.0, 4.0, lam / px) * g
				n_band += 1
			worst = maxf(worst, (full - band).length() / maxf(mag, 1e-9))
			max_band = maxi(max_band, n_band)
	check(sorted_ok, "band slope: components sorted by wavelength, longest first")
	check(lam_ok, "band slope: wavelengths match the components")
	check(same_set, "band slope: the sorted components are the input's")
	check(worst < 1e-6, "band slope: band loop equals the full sum (worst %s of the slope scale, at most %d in the band)" % [
			sci(worst), max_band])


## sea.md §3.2 swell components (random phases): r (0.92, 1, 1.08), w (0.5, 0.707, 0.5), +-8 deg.
func _swell(hs: float, tp: float, from: float) -> Array:
	var out := []
	var r := [0.92, 1.0, 1.08]
	var w := [0.5, 0.70710678, 0.5]
	var o := [-8.0, 0.0, 8.0]
	for i in 3:
		var T := int(tp * 1000.0 / r[i] + 0.5)
		var om := TAU * 1000.0 / T
		var kap := om * om / 9.81 / TAU
		var dir := from + PI + deg_to_rad(o[i])
		out.append([hs * 0.353553391 * w[i], kap * sin(dir), kap * cos(dir), 0.3 * i, T])
	return out


## §9.6 wake geometry: a boat at a steady 3 m/s; the half width 2 s behind the bow is w0 + 2.12 m (5 %), and rows
## stay where they were laid without current.
func check_wake_ribbon() -> void:
	var r := WakeRibbonRef.new()
	var flat := func(_x, _y): return 0.0
	var v := 3.0
	var w0 := 0.7
	var t := 0.0
	while t <= 3.0001:
		r.emit(t, Vector2(0.0, v * t), 0.0, v, w0, 0.5, true, v * t)
		r.step(t, 0.05, flat)
		t += 0.05
	t -= 0.05
	var row = null
	for k in r.rows:
		if absf(WakeRibbonRef.age(k, t) - 2.0) < 1e-6:
			row = k
	check(row != null, "wake: a row 2 s old exists")
	if row:
		var hw := WakeRibbonRef.half_width(row, t)
		check(absf(hw - (w0 + 2.12)) <= 0.05 * (w0 + 2.12), "wake: half width 2 s behind the bow %.3f m (expected %.3f)" % [
				hw, w0 + 2.12])
		var p0: Vector2 = row["p"]
		for i in 10:
			r.step(t + 0.05 * (i + 1), 0.05, flat)
		check(row["p"] == p0 and absf(p0.y - v * 1.0) < 1e-6, "wake: rows stay where they were laid")
	check(r.rows.size() <= WakeRibbonRef.N_ROWS, "wake: at most %d rows" % WakeRibbonRef.N_ROWS)
	# a long run: the ribbon stops opening at 4 s and lasts 9 s
	var r2 := WakeRibbonRef.new()
	t = 0.0
	while t <= 12.0001:
		r2.emit(t, Vector2(0.0, v * t), 0.0, v, w0, 0.5, true, v * t)
		r2.step(t, 0.05, flat)
		t += 0.05
	t -= 0.05
	var oldest: Dictionary = r2.rows[0]
	var age_old := WakeRibbonRef.age(oldest, t)
	check(age_old > 8.9 and age_old <= 9.0 + 1e-6, "wake: the ribbon lasts 9 s (oldest row %.2f s)" % age_old)
	var row6 = null
	for k in r2.rows:
		if absf(WakeRibbonRef.age(k, t) - 6.0) < 1e-6:
			row6 = k
	check(row6 != null and absf(WakeRibbonRef.half_width(row6, t) - (w0 + 0.354 * v * 4.0)) < 1e-6,
			"wake: it stops opening at 4 s (half width 6 s behind %.3f m)" % (WakeRibbonRef.half_width(row6, t) if row6 else 0.0))
	# the wake angle (Rabaud and Moisy): Kelvin's 19.47° up to Fr 0.59, then 0.1995 rad / Fr
	var lwl := 6.75
	var ok_angle := true
	var line_a := "  wake half angle:"
	for kn in [8.0, 15.0, 19.0]:
		var vv: float = kn * SeaWhitecaps.KNOT
		var ratio: float = vv / (1.34 * sqrt(lwl / 0.3048) * SeaWhitecaps.KNOT)
		var fr := vv / sqrt(9.81 * lwl)
		var want := minf(deg_to_rad(19.47), 0.1995 / fr)
		var got := atan(WakeRibbonRef.wake_tan(ratio))
		line_a += "  %.0f kn (Fr %.2f) %.1f°" % [kn, fr, rad_to_deg(got)]
		ok_angle = ok_angle and absf(got - want) < deg_to_rad(0.3)
	print(line_a)
	check(ok_angle, "wake: the wedge narrows with the Froude number as 1/Fr above Fr 0.59 (WM7: 19.5°, 12°, 9.5° at 8, 15, 19 kn)")
	var st := WakeRibbonRef.new()
	st.set_kind(1)
	var row_t := {"t": 0.0, "w0": 1.0, "v": 9.8, "ratio": 3.0}
	check(absf(WakeRibbonRef.half_width(row_t, 6.0, 1) - 1.9) < 1e-6, "wake: the turbulent wake widens slowly (1 m to 1.9 m in 6 s at 19 kn)")
	# the hourglass behind a planing transom: a waist about a boat length behind it, none at displacement speed
	var rp := {"t": 0.0, "w0": 1.0, "v": 9.8, "ratio": 3.0}
	var xw := 0.7 * 9.8 * 9.8 / 9.81
	var w_waist := WakeRibbonRef.half_width(rp, xw / 9.8, 1)
	var w_before := WakeRibbonRef.half_width(rp, 0.1, 1)
	var w_after := WakeRibbonRef.half_width(rp, 2.0 * xw / 9.8, 1)
	var rd := {"t": 0.0, "w0": 1.0, "v": 3.5, "ratio": 1.0}
	var hg_d := WakeRibbonRef.hourglass(rd, 1.0)
	check(w_waist < 0.6 * w_before and w_after > 1.5 * w_waist and hg_d == Vector3.ZERO and WakeRibbonRef.hourglass(rp, 0.05).z > 0.9,
			"wake: planing at 19 kn the turbulent wake is hollow behind the transom and pinches to %.2f m at %.1f m (%.2f m before, %.2f m after); none at displacement speed" % [
			w_waist, xw, w_before, w_after])
	var arr := r2.build_arrays(t)
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	# a row's foam is fainter and gone sooner when slow: at half of hull speed it is drawn for 5.85 of the 9 s
	var life_half := WakeRibbonRef.life(0.5) / WakeRibbonRef.LIFE_S
	check(cols.size() > 0 and absf(cols[0].g) < 1e-6 and absf(cols[cols.size() - 1].g - life_half) < 0.02,
			"wake: COLOR.g carries the row age over the 9 s (newest %.2f, oldest drawn %.2f at half of hull speed)" % [
			cols[0].g, cols[cols.size() - 1].g])
	check(WakeRibbonRef.strength(0.1) == 0.0 and absf(WakeRibbonRef.strength(0.55) - 0.5) < 1e-6
			and WakeRibbonRef.strength(1.0) == 1.0 and WakeRibbonRef.strength(3.0) == 1.0
			and absf(WakeRibbonRef.life(0.2) - 4.5) < 1e-6 and absf(WakeRibbonRef.life(0.5) - 5.85) < 1e-6
			and WakeRibbonRef.life(1.2) == 9.0 and WakeRibbonRef.life(3.0) == 9.0,
			"wake: the foam grows with the speed: none at a tenth of hull speed, full at hull speed; 4.5 s long when slow, 9 s from 1.2 of hull speed")
	var fast_row := {"t": 0.0, "v": 4.0, "w0": 0.7, "ratio": 1.3, "visible": true}
	var slow_row := {"t": 0.0, "v": 1.6, "w0": 0.7, "ratio": 0.5, "visible": true}
	check(WakeRibbonRef.alpha(fast_row, 6.0) > 0.3 and WakeRibbonRef.alpha(slow_row, 6.0) == 0.0
			and WakeRibbonRef.alpha(slow_row, 0.0) < 0.5 * WakeRibbonRef.alpha(fast_row, 0.0),
			"wake: 6 s behind, a boat at hull speed still has foam (%.2f), one at half of it none" % WakeRibbonRef.alpha(fast_row, 6.0))
	var uv2s: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
	check(uv2s.size() > 0 and absf(uv2s[0].length() - v) < 1e-4 and absf(uv2s[0].x + v) < 1e-4,
			"wake: UV2 carries the row's port direction times its speed (%.2f m/s)" % uv2s[0].length())
	check_wake_anchor()
	check_wake_edges()


## No hard lines in the wakes: with bursts of spray (the pulse of §5) the ribbon's outer edge moves at most 0.15 m
## from row to row beyond the Kelvin opening (rows 0.15 m apart), and the ribbons never write depth, so they do
## not cut each other.
## §5 "Along the hull": in a turn the bow ribbon's rows within the hull's length lie along the hull as it is now.
func check_wake_anchor() -> void:
	var flat := func(_x, _y): return 0.0
	var worst_on := 0.0
	var worst_off := 0.0
	var behind_moved := 0.0
	var straight := 0.0
	for turn in [0.5, 0.0]:   # rad/s to starboard, and a straight run
		var r := WakeRibbonRef.new()
		var v := 4.0
		var lwl := 6.5
		var psi := 0.0
		var pos := Vector2.ZERO
		var dist := 0.0
		var t := 0.0
		while t <= 6.0001:
			r.emit(t, pos, psi, v, 0.7, 1.2, true, dist)
			r.step(t, 0.05, flat)
			psi += turn * 0.05
			pos += Vector2(sin(psi), cos(psi)) * v * 0.05
			dist += v * 0.05
			t += 0.05
		t -= 0.05
		var fwd := Vector2(sin(psi), cos(psi))
		var port := Vector2(-fwd.y, fwd.x)
		r.set_anchor(pos, psi, lwl)
		for row: Dictionary in r.rows:
			var s: float = dist - float(row["dist"])
			var at: Array = r.placed(row)
			var off_placed: float = absf((at[0] - pos).dot(port))
			var off_laid: float = absf((row["p"] - pos).dot(port))
			if turn == 0.0:
				straight = maxf(straight, (at[0] as Vector2).distance_to(row["p"]))
			elif s <= 0.7 * lwl:
				worst_on = maxf(worst_on, off_placed)
				worst_off = maxf(worst_off, off_laid)
			elif s >= lwl:
				behind_moved = maxf(behind_moved, (at[0] as Vector2).distance_to(row["p"]))
	check(worst_on < 0.01 and worst_off > 0.5 and behind_moved == 0.0,
			"wake: turning at 0.5 rad/s the bow rows lie along the hull (off its line %.3f m, laid %.2f m); behind the hull they stay as laid" % [
			worst_on, worst_off])
	check(straight < 0.01, "wake: on a straight course the bow rows are where they were laid (%.4f m)" % straight)


func check_wake_edges() -> void:
	var r := WakeRibbonRef.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var v := 3.0
	var t := 0.0
	var h := func(_x, _y): return 0.0
	while t <= 4.0001:
		var row := r.emit(t, Vector2(0.0, v * t), 0.0, v, 0.7, 0.9, true, v * t)
		# bursts: some rows throw hard, most barely
		r.launch_spray(row, 4.0 if rng.randf() < 0.3 else 0.3, 0.2, [0.1, 0.1])
		r.step(t, 0.05, h)
		t += 0.05
	t -= 0.05
	var arrays := r.build_arrays(t)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n := verts.size() / WakeRibbonRef.ACROSS
	var worst := 0.0
	var worst_raw := 0.0
	var visible_rows := []
	for k in range(r.rows.size() - 1, -1, -1):
		if WakeRibbonRef.alpha(r.rows[k], t) > 0.0:
			visible_rows.append(r.rows[k])
	for k in n - 1:
		var a := verts[k * WakeRibbonRef.ACROSS]
		var b := verts[(k + 1) * WakeRibbonRef.ACROSS]
		var ra: Dictionary = visible_rows[k]
		var rb: Dictionary = visible_rows[k + 1]
		var oa := Vector2(a.x, -a.z).distance_to(ra["p"]) - 1.25 * WakeRibbonRef.half_width(ra, t)
		var ob := Vector2(b.x, -b.z).distance_to(rb["p"]) - 1.25 * WakeRibbonRef.half_width(rb, t)
		worst = maxf(worst, absf(oa - ob))
		worst_raw = maxf(worst_raw, absf(WakeRibbonRef.spray_excess(ra, t).x - WakeRibbonRef.spray_excess(rb, t).x))
	check(n > 20 and worst <= 0.15, "wake: outer edge steps at most 0.15 m row to row with bursts of spray (%.3f m; %.3f m unsmoothed)" % [
			worst, worst_raw])
	var code := (load("res://shaders/wake.gdshader") as Shader).code
	check(code.contains("depth_draw_never"), "wake: ribbons do not write depth")


## §4.4 whitecaps, on the CPU mirror of the shader (SeaWhitecaps) and the reference wind seas of sea.md §2 (fetch
## 10 km): the measured cover of the drawn foam (opacity on the texture's mean density levels) at each wind, none
## under 8 kn, more in puffs; caps riding their crests (each component's window, the foam texture and the whole
## field move with the waves); over 60 s at 60 frames per second the foam a point riding the dominant wave sees
## builds and fades without jumps.
func check_whitecaps() -> void:
	print("- whitecaps (water_render.md §4.4)")
	var lm := SeaWhitecaps.level_means()
	print("  foam texture level means %.3f %.3f %.3f %.3f" % [lm.r, lm.g, lm.b, lm.a])
	var rng := RandomNumberGenerator.new()
	rng.seed = 83
	var pts := PackedVector2Array()
	for k in 25000:
		pts.append(Vector2(rng.randf_range(-300.0, 300.0), rng.randf_range(-300.0, 300.0)))
	var covers := {}
	var line := "  cover:"
	for kn in [6.0, 7.9, 10.0, 12.0, 15.0, 18.0, 20.0, 24.0, 25.0]:
		var sea := _caps_sea(kn, 100000.0)
		covers[kn] = _caps_cover(sea, pts, kn * SeaWhitecaps.KNOT, lm)
		line += "  %.1f kn %.4f %%" % [kn, 100.0 * covers[kn]]
	print(line)
	check(covers[6.0] == 0.0 and covers[7.9] == 0.0, "no caps under 8 kn (6 and 7.9 kn: none)")
	var rising := true
	for pair in [[10.0, 12.0], [12.0, 15.0], [15.0, 18.0], [18.0, 20.0], [20.0, 24.0], [24.0, 25.0]]:
		# never falling (the fetch-limited seas of 24 and 25 kn are near-scaled copies with the same phases, so
		# their foam fields can count alike), and rising over the range
		rising = rising and covers[pair[1]] >= covers[pair[0]]
	rising = rising and covers[25.0] > 4.0 * covers[12.0]
	check(rising, "cover rises with the wind from 10 to 25 kn")
	var near := true
	var line2 := "  law:"
	for kn in [12.0, 15.0, 20.0, 25.0]:
		var w := SeaWhitecaps.cover_law(kn * SeaWhitecaps.KNOT)
		near = near and covers[kn] > w / 1.3 and covers[kn] < w * 1.3
		line2 += "  %.0f kn %.3f %%" % [kn, 100.0 * w]
	print(line2)
	check(near, "cover follows the measured law (Monahan) within x1.3 at 12, 15, 20 and 25 kn: %.2f, %.2f, %.2f, %.2f %%" % [
			100.0 * covers[12.0], 100.0 * covers[15.0], 100.0 * covers[20.0], 100.0 * covers[25.0]])
	var open := _caps_sea(25.0, 0.0, 30000.0, 0.8)
	var c_open := _caps_cover(open, pts, 25.0 * SeaWhitecaps.KNOT, lm)
	var w25 := SeaWhitecaps.cover_law(25.0 * SeaWhitecaps.KNOT)
	check(c_open > w25 / 1.3 and c_open < w25 * 1.3, "open sea (fetch 30 km, 0.8 m swell) at 25 kn: cover %.2f %% (law %.2f %%)" % [
			100.0 * c_open, 100.0 * w25])
	# caps belong to the wind sea: on a sea with a swell bigger than the wind sea's peak, no swell component is
	# selected, and the patches stay a few metres across in the chase view
	for case in [[25.0, 1.2], [18.0, 0.8], [12.0, 0.8]]:
		var sw := _caps_sea(case[0], 0.0, 30000.0, case[1])
		var comps: Array = (sw["model"] as SeaModel).components
		var p_all := SeaWhitecaps.dominant_index(comps)
		var swell_sel := false
		for i in sw["sel"]:
			swell_sel = swell_sel or float(comps[i][4]) > 8000.0
		var dom_swell := float(comps[p_all][4]) > 8000.0
		var ps := _caps_patches(sw, case[0])
		var w := SeaWhitecaps.cover_law(case[0] * SeaWhitecaps.KNOT)
		print("    %.0f kn, %.1f m swell (largest component a swell: %s): foam %.2f %% (law %.2f %%), %d patches, median %.1f m, 95 %% %.1f m, largest %.1f m" % [
				case[0], case[1], dom_swell, 100.0 * ps["cover"], 100.0 * w, ps["n"], ps["median"], ps["p95"], ps["max"]])
		check(not swell_sel, "%.0f kn with a %.1f m swell: no swell component carries caps" % [case[0], case[1]])
		check(ps["p95"] <= 8.0 and ps["max"] <= 16.0, "%.0f kn with a swell: caps a few metres across (95 %% at most 8 m: %.1f m, largest at most 16 m: %.1f m)" % [
				case[0], ps["p95"], ps["max"]])
		var cs := _caps_cover(sw, pts, case[0] * SeaWhitecaps.KNOT, lm)
		check(cs > w / 1.4 and cs < w * 1.4, "%.0f kn with a swell: cover %.2f %% within x1.4 of the law (%.2f %%)" % [
				case[0], 100.0 * cs, 100.0 * w])
	# short-crested breaking, not a zebra crossing: crests break in segments of one or two peak wavelengths and
	# neighbouring crests not in step (round 6)
	for kn in [25.0, 18.0]:
		var zs := _caps_sea(kn, 0.0, 30000.0)
		var z := _caps_zebra(zs, kn)
		print("    %.0f kn, 800 m aerial window: %d caps; crest-aligned runs 99th percentile %.1f lam_p (longest %.1f)" % [
				kn, z["caps"], z["run99"], z["run_max"]])
		check(z["run99"] < ZEBRA_RUN,
				"%.0f kn: no zebra crossing: crest-aligned runs of caps (99 %%) %.1f lam_p (under %.1f; the synchronised lines of round 5: 3.8 to 5.0)" % [
				kn, z["run99"], ZEBRA_RUN])
	var sea25 := _caps_sea(25.0, 0.0)
	# a cap grades from a bright core to a translucent trail, never one flat opacity
	var ck_g := _caps_comp(sea25, 100000.0)
	var grp_g := _caps_grp(sea25, 100000.0)
	var a_all := PackedFloat32Array()
	var core_a := 0.0
	var core_n := 0
	var trail_a := 0.0
	var trail_n := 0
	for x in pts:
		var dr := _caps_drawn(sea25, ck_g, grp_g, x, 25.0 * SeaWhitecaps.KNOT, 100000.0)
		if dr.x > 0.02:
			a_all.append(dr.x)
		if dr.y > 0.5:
			core_a += dr.x
			core_n += 1
		elif dr.y < 0.1 and dr.z > 0.05:
			trail_a += dr.x
			trail_n += 1
	var am := 0.0
	for v in a_all:
		am += v
	am /= maxf(a_all.size(), 1)
	var asd := 0.0
	for v in a_all:
		asd += (v - am) * (v - am)
	asd = sqrt(asd / maxf(a_all.size(), 1))
	core_a /= maxf(core_n, 1)
	trail_a /= maxf(trail_n, 1)
	print("    drawn caps at 25 kn: opacity mean %.2f, spread %.2f; core %.2f (%d points), residual %.2f (%d points)" % [
			am, asd, core_a, core_n, trail_a, trail_n])
	check(asd >= 0.15 and core_a > trail_a + 0.2 and trail_n > 0,
			"caps grade from a bright active core (%.2f) to translucent residual foam (%.2f), opacity spread %.2f (at least 0.15)" % [core_a, trail_a, asd])
	var area25 := _caps_cover(sea25, pts, 25.0 * SeaWhitecaps.KNOT, lm, SeaWhitecaps.MAX_CAPS, true)
	var area15 := _caps_cover(_caps_sea(15.0, 0.0), pts, 15.0 * SeaWhitecaps.KNOT, lm, SeaWhitecaps.MAX_CAPS, true)
	check(area25 < 4.5 * covers[25.0] and area15 < 4.5 * covers[15.0] + 0.0005,
			"sparse: water with visible foam, active and residual, %.2f %% at 25 kn, %.2f %% at 15 kn (at most 4.5 times the active cover)" % [
			100.0 * area25, 100.0 * area15])
	# no lattice: the foam field over 512 m (2 m samples, averaged into 8 m cells) has no secondary autocorrelation
	# peak above 0.3
	var nf := 64
	var field := PackedFloat32Array()
	field.resize(nf * nf)
	var ck25 := _caps_comp(sea25, 100000.0)
	var grp25 := _caps_grp(sea25, 100000.0)
	for j in nf * 4:
		for i in nf * 4:
			field[(j / 4) * nf + i / 4] += 0.0625 * _caps_f(sea25, ck25, grp25, Vector2(i * 2.0 - 256.0, j * 2.0 - 256.0),
					25.0 * SeaWhitecaps.KNOT, SeaWhitecaps.MAX_CAPS, 0.0, 100000.0)
	var peak := _second_peak(field, nf)
	check(peak < 0.3, "no regular pattern: the 25 kn foam field's autocorrelation rises at most %.2f above its ring mean (limit 0.3)" % peak)
	# the puffs: the same 20 kn sea under local winds of m times the base
	var sea20 := _caps_sea(20.0, 100000.0)
	var pc := []
	line = "  20 kn sea in puffs and lulls:"
	for m in [0.6, 0.8, 1.0, 1.1, 1.25]:
		pc.append(_caps_cover(sea20, pts, m * 20.0 * SeaWhitecaps.KNOT, lm))
		line += "  m %.2f %.3f %%" % [m, 100.0 * pc[-1]]
	print(line)
	check(pc[0] < pc[1] and pc[1] < pc[2] and pc[2] < pc[3] and pc[3] < pc[4], "more caps in the puffs, fewer in the lulls")
	var lc := [_caps_cover(_caps_sea(15.0, 0.0), pts, 15.0 * SeaWhitecaps.KNOT, lm, 4), pc[2],
			_caps_cover(_caps_sea(25.0, 0.0), pts, 25.0 * SeaWhitecaps.KNOT, lm, 4)]
	lc[1] = _caps_cover(sea20, pts, 20.0 * SeaWhitecaps.KNOT, lm, 4)
	print("  tier L (the 4 heaviest components): 15 kn %.3f %%, 20 kn %.3f %%, 25 kn %.3f %%" % [100.0 * lc[0], 100.0 * lc[1], 100.0 * lc[2]])
	var w20 := SeaWhitecaps.cover_law(20.0 * SeaWhitecaps.KNOT)
	check(lc[0] < lc[1] and lc[1] < lc[2] and lc[1] > w20 / 1.6 and lc[1] < w20 * 1.6, "tier L: cover rises with the wind, within x1.6 of the law at 20 kn")
	var sea7 := _caps_sea(7.0, 100000.0)
	check(_caps_cover(sea7, pts, 1.1 * 7.0 * SeaWhitecaps.KNOT, lm) == 0.0, "a puff on a 7 kn breeze (7.7 kn) makes no caps")

	# each component's crest window rides its crest: its value at t moved on by the phase velocity over dt is the same
	var comps: Array = sea20["model"].components
	var sel: PackedInt32Array = sea20["sel"]
	var cw: PackedVector4Array = sea20["cw"]
	var p := SeaWhitecaps.dominant_index(comps)
	var dt := 0.5
	var t0 := 100000.0
	var ck0 := _caps_comp(sea20, t0)
	var ck1 := _caps_comp(sea20, t0 + dt * 1000.0)
	var worst := 0.0
	for j in sel.size():
		var c: Array = comps[sel[j]]
		var kap := Vector2(c[1], c[2]).length()
		var v := Vector2(c[1], c[2]) / kap * ((1.0 / kap) / (float(c[4]) * 0.001))
		for k in 200:
			var x := pts[k]
			var x1 := x + v * dt
			var w0 := SeaWhitecaps.window(ck0[j].x * x.x + ck0[j].y * x.y + ck0[j].z, cw[j])
			var w1 := SeaWhitecaps.window(ck1[j].x * x1.x + ck1[j].y * x1.y + ck1[j].z, cw[j])
			worst = maxf(worst, absf(w1 - w0))
	check(sel.size() >= 4,
			"%d components carry foam, heaviest first (weights %s)" % [sel.size(), str(Array(ck0.slice(0, sel.size())).map(func(e): return snappedf(e.w, 0.0001)))])
	check(worst < 2e-3, "each component's foam window rides its crest at its phase speed (worst %s)" % sci(worst))
	# the foam texture rides the dominant wave: a point moving with it keeps its texture coordinates
	var c0: Array = comps[p]
	var kp := Vector2(c0[1], c0[2]).length()
	var vp := Vector2(c0[1], c0[2]) / kp * ((1.0 / kp) / (float(c0[4]) * 0.001))
	var ox := 1234.5
	var oy := -876.25
	var uv0 := SeaWhitecaps.uv_frame(comps, ox, oy, t0)
	var uv1 := SeaWhitecaps.uv_frame(comps, ox, oy, t0 + dt * 1000.0)
	var xr := Vector2(37.0, -12.0)
	var xr1 := xr + vp * dt
	var e := Vector2(uv0.x, uv0.y)
	var du := (xr1.dot(e) / SeaWhitecaps.TILE.x + uv1.z) - (xr.dot(e) / SeaWhitecaps.TILE.x + uv0.z)
	var dv := (xr1.dot(Vector2(-e.y, e.x)) / SeaWhitecaps.TILE.y + uv1.w) - (xr.dot(Vector2(-e.y, e.x)) / SeaWhitecaps.TILE.y + uv0.w)
	du -= roundf(du)
	dv -= roundf(dv)
	check(absf(du) < 1e-5 and absf(dv) < 1e-5, "the foam texture drifts with the dominant wave (%.2f m/s; texture slip %s, %s)" % [
			vp.length(), sci(du), sci(dv)])
	var gg0 := _caps_grp(sea20, t0)
	var gg1 := _caps_grp(sea20, t0 + dt * 1000.0)
	var xg1 := xr + 0.5 * vp * dt
	var dug := (xg1.dot(e) / SeaWhitecaps.GROUP_TILE + gg1.z) - (xr.dot(e) / SeaWhitecaps.GROUP_TILE + gg0.z)
	dug -= roundf(dug)
	check(absf(dug) < 1e-5, "the wave-group envelope drifts at half the dominant wave's speed (slip %s)" % sci(dug))
	check_caps_lifecycle()
	check_caps_solid_and_glow()


## The reference wind sea of sea.md §2 at kn knots (fetch 10 km) through the Sea's model, with the whitecap uniforms.
## §4.1.1 wind roughness: the slope the picture carries follows Cox and Munk's clean-sea mean square slope.
func check_wind_roughness() -> void:
	print("- wind roughness (§4.1.1)")
	var v := SeaTextures.detail_variance()
	check(v > 0.05 and v < 0.3, "normal map slope variance %.3f" % v)
	var r := {}
	for kn in [0.0, 8.0, 15.0, 25.0]:
		var sea := _caps_sea(maxf(kn, 1.0), 0.0)
		var geo := Sea.geo_slope_variance((sea["model"] as SeaModel).components) if kn > 0.0 else 0.0
		var u: float = kn * SeaWhitecaps.KNOT
		r[kn] = Sea.wind_roughness(u, geo, 0.02, 20.0, 0.5, v, 3)
		# near the camera the picture carries the clean sea's slope: the waves, the layers and the roughness
		var near_var: float = geo + r[kn][1] * r[kn][1] * v / 3.0 + r[kn][2] * r[kn][2] * v + pow(r[kn][0], 4.0)
		print("    %2d kn: roughness %.3f, k_detail %.3f, k_glint %.3f, slope variance %.4f (Cox-Munk %.4f)" % [
				kn, r[kn][0], r[kn][1], r[kn][2], near_var, 0.003 + 0.00512 * u])
		if kn > 0.0:
			check(absf(near_var - (0.003 + 0.00512 * u)) < 0.25 * (0.003 + 0.00512 * u) or geo > 0.008 + 0.00156 * u,
					"%d kn: the slope variance drawn near the camera within 25 %% of Cox-Munk" % kn)
	check(r[0.0][0] == 0.035 and r[0.0][1] == 0.0, "flat calm stays glassy")
	check(r[8.0][0] < r[15.0][0] and r[15.0][0] < r[25.0][0], "rougher with the wind (8 < 15 < 25 kn)")
	var far8: float = Sea.wind_roughness(8.0 * SeaWhitecaps.KNOT, 0.005, 1.0, 1500.0, 0.3, v, 3)[0]
	var far25: float = Sea.wind_roughness(25.0 * SeaWhitecaps.KNOT, 0.011, 1.0, 1500.0, 0.3, v, 3)[0]
	check(far25 > far8 and far25 > 0.4, "far away 25 kn matte (%.2f), 8 kn %.2f" % [far25, far8])
	var lv := Sea.wind_roughness(15.0 * SeaWhitecaps.KNOT, 0.008, 0.02, 20.0, 0.5, v, 2)
	var mv := Sea.wind_roughness(15.0 * SeaWhitecaps.KNOT, 0.008, 0.02, 20.0, 0.5, v, 3)
	check(absf(lv[1] * lv[1] / 2.0 - mv[1] * mv[1] / 3.0) < 1e-6, "tiers L and M draw the same detail slope variance")


func _caps_sea(kn: float, _t_ms: float, fetch := 10000.0, swell := 0.0) -> Dictionary:
	var src := SeaEnvSource.new()
	src.wind_kn = kn
	src.fetch_m = fetch
	src.puffs_enabled = false
	src.swell_hs = swell
	src.swell_tp = 12.0
	src.swell_from_deg = src.wind_from_deg + 10.0
	var m := SeaModel.new()
	m.set_components(src.sea_components())
	src.free()
	var cc := SeaWhitecaps.wind_sea_only(m.components, kn * SeaWhitecaps.KNOT)
	var sel := SeaWhitecaps.select(cc)
	return {"model": m, "comps": cc, "sel": sel, "cw": SeaWhitecaps.window_uniforms(cc, sel),
			"rest": SeaWhitecaps.rest_mean(cc, sel), "cal": SeaWhitecaps.calibrate(cc, sel),
			"e": SeaWhitecaps._dir(cc)}


## The shader's per-frame caps_k (kx, ky, d', b) at t_ms for a camera at the origin.
func _caps_comp(sea: Dictionary, t_ms: float) -> PackedVector4Array:
	var m: SeaModel = sea["model"]
	return SeaWhitecaps.wave_uniforms(sea["comps"], sea["sel"], m.phases(t_ms, 0.0, 0.0))


## The shader's caps_grp at t_ms for a camera at the origin.
func _caps_grp(sea: Dictionary, t_ms: float) -> Vector4:
	return SeaWhitecaps.group_frame(sea["comps"], sea["cal"], 0.0, 0.0, t_ms)


## The shader's caps_brk at t_ms for a camera at the origin.
func _caps_brk(sea: Dictionary, t_ms: float) -> Vector2:
	return SeaWhitecaps.break_frame(sea["comps"], 0.0, 0.0, t_ms)


## The shader's caps_ev at t_ms (legacy: no events, the steady caps of round 6).
func _caps_ev(sea: Dictionary, t_ms: float, legacy := false) -> Vector4:
	var ev := SeaWhitecaps.event_frame(sea["comps"], t_ms)
	if legacy:
		ev.y = 0.0
	return ev


## Foam intensity of a caps sea at a point, time and local wind (m/s), every component resolved.
func _caps_f(sea: Dictionary, ck: PackedVector4Array, grp: Vector4, x: Vector2, wind: float, n_caps := SeaWhitecaps.MAX_CAPS,
		px := 0.0, t_ms := -1.0, legacy := false) -> float:
	var tt := maxf(t_ms, 0.0)
	return SeaWhitecaps.intensity(ck, sea["cw"], sea["rest"], n_caps, x, px, 1.0, wind, sea["cal"], grp, sea["e"],
			_caps_brk(sea, tt), SeaWhitecaps.segment_frame(sea["comps"], 0.0, 0.0, tt), _caps_ev(sea, tt, legacy))


## Foam cover: the share of the points at two times with a foam intensity of at least 0.5 (the whitecap area a
## photograph counts); with `area` the share with any visible foam (opacity over 0.1) instead.
func _caps_cover(sea: Dictionary, pts: PackedVector2Array, wind: float, lm: Color, n_caps := SeaWhitecaps.MAX_CAPS,
		area := false) -> float:
	var s := 0.0
	var n := 0
	for t in [100000.0, 157300.0, 213900.0, 271100.0]:
		var ck := _caps_comp(sea, t)
		var grp := _caps_grp(sea, t)
		for x in pts:
			if area:
				s += 1.0 if _caps_drawn(sea, ck, grp, x, wind, t).x > 0.1 else 0.0
			else:
				s += 1.0 if _caps_f(sea, ck, grp, x, wind, n_caps, 0.0, t) >= 0.5 else 0.0
			n += 1
	return s / n


## An image sampled like a repeating linear-filtered texture at uv.
func _bilinear(img: Image, uv: Vector2) -> Color:
	var n := img.get_width()
	var x := uv.x * n - 0.5
	var y := uv.y * n - 0.5
	var i := int(floorf(x))
	var j := int(floorf(y))
	var tx := x - i
	var ty := y - j
	var c00 := img.get_pixel(posmod(i, n), posmod(j, n))
	var c10 := img.get_pixel(posmod(i + 1, n), posmod(j, n))
	var c01 := img.get_pixel(posmod(i, n), posmod(j + 1, n))
	var c11 := img.get_pixel(posmod(i + 1, n), posmod(j + 1, n))
	return c00.lerp(c10, tx).lerp(c01.lerp(c11, tx), ty)


## The drawn foam at a point (SeaWhitecaps.drawn: opacity, active core, residual), every component resolved; L the
## lace sample (by default the caps texture at the point), st the streaks and nb the wandering lace from the foam noise.
func _caps_drawn(sea: Dictionary, ck: PackedVector4Array, grp: Vector4, x: Vector2, wind: float, t_ms: float,
		L = null, st := -1.0, brk = null, legacy := false) -> Vector4:
	var b: Vector2 = brk if brk != null else _caps_brk(sea, t_ms)
	var sg := SeaWhitecaps.segment_frame(sea["comps"], 0.0, 0.0, t_ms)
	var ev := _caps_ev(sea, t_ms, legacy)
	var f := SeaWhitecaps.field(ck, sea["cw"], sea["rest"], SeaWhitecaps.MAX_CAPS, x, 0.0, 1.0, wind, sea["cal"], grp,
			sea["e"], b, sg, ev)
	if f.z <= 0.0:
		return Vector4.ZERO
	var res := SeaWhitecaps.residual(ck, sea["cw"], sea["rest"], SeaWhitecaps.MAX_CAPS, x, 0.0, 1.0, wind, sea["cal"], grp,
			sea["e"], b, sg, ev, f, 0.0, 0.03 * wind)
	if f.x <= -1.5 and res.x <= 0.0:
		return Vector4.ZERO
	var e: Vector2 = sea["e"]
	var q := Vector2(x.dot(e), x.dot(Vector2(-e.y, e.x)))
	if st < 0.0:
		st = SeaWhitecaps.foam_noise(q / SeaWhitecaps.STREAK_TILE + SeaWhitecaps.streak_frame(sea["comps"], 0.0, 0.0, t_ms,
				wind), 0)
	var img := SeaTextures.caps_image()
	var rf := SeaWhitecaps.residual_frame(sea["comps"], 0.0, 0.0, t_ms, wind)
	var cr := q / SeaWhitecaps.RESID_LACE_TILE + Vector2(rf.x, rf.y)
	var blob := SeaWhitecaps.foam_noise(q / SeaWhitecaps.RESID_BLOB_TILE + Vector2(rf.z, rf.w), 1)
	var nimg := img.get_width()
	var nb := _bilinear(img, cr)
	if L == null:
		var uv := SeaWhitecaps.uv_frame(sea["comps"], 0.0, 0.0, t_ms)
		var c := Vector2(q.x / SeaWhitecaps.TILE.x + uv.z, q.y / SeaWhitecaps.TILE.y + uv.w)
		var n := img.get_width()
		L = img.get_pixel(posmod(int(floorf(c.x * n)), n), posmod(int(floorf(c.y * n)), n))
	var d := SeaWhitecaps.drawn(f, res, L, st, nb, blob, (sea["cw"] as PackedVector4Array)[0].w)
	_last_glow = SeaWhitecaps.glow(f, L, (sea["cw"] as PackedVector4Array)[0].w)
	# w: the residual foam older than 1.5 s (no longer growing at the crest)
	return Vector4(d.x, d.y, d.z, d.z if res.y > 1.5 else 0.0)


## The cap mask (F >= 0.5) of an 800 m aerial window at 2 m: {caps, run99, run_max: crest-aligned runs of caps in
## peak wavelengths (caps linked when within an ellipse of 0.15 lam_p across the crests and 0.6 lam_p along them)}.
## threshold of the zebra check, calibrated on the synchronised lines of round 5 (3.8 to 5.0 lam_p over five 800 m
## windows at 25 kn) and on caps shifted at random across the crests (1.5 to 2.1)
const ZEBRA_RUN := 3.0


## §4.4 the whitecap life cycle (round 7): caps are events, not shapes carried across the sea. On the 25 kn sea
## (fetch 30 km), a 150 m window at 1.5 m, the drawn foam now (and with the steady caps of round 6 for comparison):
## (a) one second later, moved on with the dominant wave, it correlates weakly with itself; (d) its best-overlap IoU
## after one second is low (the shapes change); (b) the residual foam moves at about the drift, far below c_p; (c)
## active breaking at points riding the crests lasts 0.3 to 1.2 s (median), residual foam at fixed points 2 to 8 s,
## and the opacity never jumps.
func check_caps_lifecycle() -> void:
	var sea := _caps_sea(25.0, 0.0, 30000.0)
	var wind := 25.0 * SeaWhitecaps.KNOT
	var comps: Array = sea["comps"]
	var cpv := SeaWhitecaps.event_frame(comps, 0.0).z
	var e: Vector2 = sea["e"]
	var t0 := 100000.0
	var res := {}
	for legacy in [true, false]:
		var a0 := _caps_grid(sea, wind, t0, legacy, 0)
		var a1 := _caps_grid(sea, wind, t0 + 1000.0, legacy, 0)
		var a1s := _caps_grid(sea, wind, t0 + 1000.0, legacy, 0, e * cpv)
		var best_iou := 0.0
		var best_shift := 0.0
		for sh in range(-2, int(cpv) + 3):
			var iou := _iou(a0, _caps_grid(sea, wind, t0 + 1000.0, legacy, 0, e * float(sh)))
			if iou > best_iou:
				best_iou = iou
				best_shift = sh
		res[legacy] = {"corr": _corr(a0, a1s), "iou": best_iou, "shift": best_shift}
		print("    %s: one second on, moved with the crests (%.1f m) the foam correlates %.2f; best overlap %.2f at a %.0f m shift" % [
				"steady caps (round 6)" if legacy else "life cycle", cpv, res[legacy]["corr"], best_iou, best_shift])
	check(res[false]["corr"] < 0.4 and res[true]["corr"] > 0.6,
			"caps are not carried across: correlation with the foam moved on by c_p after 1 s %.2f (round 6: %.2f)" % [
			res[false]["corr"], res[true]["corr"]])
	check(res[false]["iou"] < 0.5, "the foam changes shape: best-overlap IoU after 1 s %.2f (round 6: %.2f)" % [
			res[false]["iou"], res[true]["iou"]])
	# (b) the residual foam alone: its best shift over 2 s
	var r0 := _caps_grid(sea, wind, t0, false, 3)
	var best_r := -2.0
	var v_r := 0.0
	for sh in range(-4, 2 * int(cpv) + 4):
		var c := _corr(r0, _caps_grid(sea, wind, t0 + 2000.0, false, 3, e * (0.5 * sh)))
		if c > best_r:
			best_r = c
			v_r = 0.5 * sh / 2.0
	check(absf(v_r) < 0.25 * cpv, "residual foam (older than 1.5 s) stays where it fell: it moves %.2f m/s (c_p %.1f m/s, drift %.2f m/s)" % [
			v_r, cpv, 0.03 * wind])
	# (c) lifetimes and popping, 30 s at 30 frames per second
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var n_pts := 400
	var fixed := PackedVector2Array()
	for k in n_pts:
		fixed.append(Vector2(rng.randf_range(-150.0, 150.0), rng.randf_range(-150.0, 150.0)))
	var vp := e * cpv
	var run_a := PackedInt32Array()
	run_a.resize(n_pts)
	var run_r := PackedInt32Array()
	run_r.resize(n_pts)
	var prev := PackedFloat32Array()
	prev.resize(n_pts)
	var prev_r := PackedFloat32Array()
	prev_r.resize(n_pts)
	var prev_c := PackedFloat32Array()
	prev_c.resize(n_pts)
	var lives_a := []
	var lives_r := []
	var max_jump := 0.0
	var fps := 30.0
	for fr in int(30.0 * fps):
		var t := t0 + fr * 1000.0 / fps
		var ck := _caps_comp(sea, t)
		var grp := _caps_grp(sea, t)
		for k in n_pts:
			var ride := _caps_drawn(sea, ck, grp, fixed[k] * 0.5 + vp * (fr / fps), wind, t)
			var fa := _caps_f(sea, ck, grp, fixed[k] * 0.5 + vp * (fr / fps), wind, SeaWhitecaps.MAX_CAPS, 0.0, t)
			if fa >= 0.5:
				run_a[k] += 1
			elif run_a[k] > 0:
				lives_a.append(run_a[k] / fps)
				run_a[k] = 0
			var dr := _caps_drawn(sea, ck, grp, fixed[k] + e * (0.03 * wind * fr / fps), wind, t)
			# popping: the active foam seen riding the crests, the residual foam seen drifting with it (both moving
			# past a fixed point is motion, not popping)
			var core_a := ride.y * 0.95
			if fr > 0:
				var jr := 0.0 if dr.y > 0.0 or prev_c[k] > 0.0 else absf(dr.x - prev_r[k])   # the active foam passing is motion
				max_jump = maxf(max_jump, maxf(absf(core_a - prev[k]), jr) * fps / 60.0)   # per 60 fps frame
			prev[k] = core_a
			prev_c[k] = dr.y
			prev_r[k] = dr.x
			if dr.z > 0.05:
				run_r[k] += 1
			elif run_r[k] > 0:
				lives_r.append(run_r[k] / fps)
				run_r[k] = 0
	lives_a.sort()
	lives_r.sort()
	var med_a: float = lives_a[lives_a.size() / 2] if lives_a.size() > 0 else 0.0
	var med_r: float = lives_r[lives_r.size() / 2] if lives_r.size() > 0 else 0.0
	print("    active breaking at points riding the crests: %d events, median %.2f s; residual foam at points drifting with the surface: %d, median %.2f s; largest change per frame %.3f" % [
			lives_a.size(), med_a, lives_r.size(), med_r, max_jump])
	check(lives_a.size() >= 10 and med_a >= 0.3 and med_a <= 2.0, "active breaking lasts %.2f s (median, 0.3 to 2 s: a third to half of a period at 25 kn)" % med_a)
	check(lives_r.size() >= 10 and med_r >= 2.0 and med_r <= 8.0, "residual foam lasts %.2f s (median, 2 to 8 s)" % med_r)
	check(max_jump < 0.15, "no popping: the foam opacity changes by at most %.3f in a frame at 60 fps (limit 0.15)" % max_jump)


## The drawn foam (what 0 all, 2 the residual alone, 3 the residual older than 1.5 s) on a 150 m window at 1.5 m around the origin, shifted by `shift`.
## Foam patches (4-connected cells with opacity over 0.1, at least 20 cells, 11 m2) of a side x side grid: for each,
## the share of its cells that are opaque (over 0.9).
func _opaque_shares(a: PackedFloat32Array, side := 100) -> PackedFloat32Array:
	var seen := PackedByteArray()
	seen.resize(a.size())
	var out := PackedFloat32Array()
	for k in a.size():
		if seen[k] or a[k] <= 0.1:
			continue
		var stack := [k]
		seen[k] = 1
		var n := 0
		var op := 0
		while stack.size() > 0:
			var c: int = stack.pop_back()
			n += 1
			op += 1 if a[c] > 0.9 else 0
			var ci := c % side
			var cj := c / side
			for nb in [[ci - 1, cj], [ci + 1, cj], [ci, cj - 1], [ci, cj + 1]]:
				if nb[0] < 0 or nb[0] >= side or nb[1] < 0 or nb[1] >= side:
					continue
				var m: int = nb[1] * side + nb[0]
				if not seen[m] and a[m] > 0.1:
					seen[m] = 1
					stack.append(m)
		if n >= 20:
			out.append(float(op) / n)
	return out


func check_caps_solid_and_glow() -> void:
	var sea := _caps_sea(25.0, 0.0, 30000.0)
	var wind := 25.0 * SeaWhitecaps.KNOT
	var worst := 0.0
	var n_p := 0
	var glow_max := 0.0
	for k in 6:
		var t := 100000.0 + 1700.0 * k
		# a 150 m window at 0.75 m
		var g := PackedFloat32Array()
		var ckg := _caps_comp(sea, t)
		var grpg := _caps_grp(sea, t)
		for j in 200:
			for i in 200:
				g.append(_caps_drawn(sea, ckg, grpg, Vector2(i * 0.75 - 75.0, j * 0.75 - 75.0), wind, t).x)
		var sh := _opaque_shares(g, 200)
		n_p += sh.size()
		for v in sh:
			worst = maxf(worst, v)
		var ck := _caps_comp(sea, t)
		var grp := _caps_grp(sea, t)
		for j in range(0, 100, 2):
			for i in range(0, 100, 2):
				_caps_drawn(sea, ck, grp, Vector2(i * 1.5 - 75.0, j * 1.5 - 75.0), wind, t)
				glow_max = maxf(glow_max, _last_glow)
	print("    25 kn: %d foam patches, the most opaque has %.0f %% of its area over 0.9; bubble glow mix at most %.3f" % [n_p, 100.0 * worst, glow_max])
	check(n_p >= 10 and worst < 0.3, "no solid foam slabs: under 30 %% of any patch is opaque (worst %.0f %%)" % (100.0 * worst))
	check(glow_max <= SeaWhitecaps.GLOW_MAX + 1e-4, "the bubble glow is a slight lift: its mix toward green-blue at most %.2f (%.3f)" % [SeaWhitecaps.GLOW_MAX, glow_max])


func _caps_grid(sea: Dictionary, wind: float, t_ms: float, legacy: bool, what: int, shift := Vector2.ZERO) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var ck := _caps_comp(sea, t_ms)
	var grp := _caps_grp(sea, t_ms)
	var brk := _caps_brk(sea, t_ms)
	for j in 100:
		for i in 100:
			var dr := _caps_drawn(sea, ck, grp, Vector2(i * 1.5 - 75.0, j * 1.5 - 75.0) + shift, wind, t_ms, null, -1.0, brk, legacy)
			out.append(dr.z if what == 2 else (dr.w if what == 3 else dr.x))
	return out


## Intersection over union of two foam fields thresholded at 0.3.
func _iou(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var inter := 0
	var uni := 0
	for k in a.size():
		var x := a[k] > 0.3
		var y := b[k] > 0.3
		if x and y:
			inter += 1
		if x or y:
			uni += 1
	return float(inter) / maxf(uni, 1)


func _caps_zebra(sea: Dictionary, kn: float) -> Dictionary:
	var res := 2.0
	var n := 400
	var t := 100000.0
	var ck := _caps_comp(sea, t)
	var grp := _caps_grp(sea, t)
	var comps: Array = sea["comps"]
	var p := SeaWhitecaps.dominant_index(comps)
	var lam := 1.0 / Vector2(comps[p][1], comps[p][2]).length()
	var e: Vector2 = sea["e"]
	var perp := Vector2(-e.y, e.x)
	var on := PackedByteArray()
	on.resize(n * n)
	for j in n:
		for i in n:
			var x := Vector2(i * res - 400.0, j * res - 400.0)
			if _caps_f(sea, ck, grp, x, kn * SeaWhitecaps.KNOT, SeaWhitecaps.MAX_CAPS, 0.0, t) >= 0.5:
				on[j * n + i] = 1
	# caps: connected cells, their centroids in (along e, along the crest)
	var seen := PackedByteArray()
	seen.resize(n * n)
	var cents := PackedVector2Array()
	var stack := PackedInt32Array()
	for k in n * n:
		if on[k] == 0 or seen[k] == 1:
			continue
		var sum := Vector2.ZERO
		var cnt := 0
		stack.append(k)
		seen[k] = 1
		while not stack.is_empty():
			var c := stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			var cx := c % n
			var cy := c / n
			var cp := Vector2(cx * res - 400.0, cy * res - 400.0)
			sum += cp
			cnt += 1
			for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
				var nx: int = cx + d[0]
				var ny: int = cy + d[1]
				if nx < 0 or ny < 0 or nx >= n or ny >= n:
					continue
				var q := ny * n + nx
				if on[q] == 1 and seen[q] == 0:
					seen[q] = 1
					stack.append(q)
		var cpt := sum / cnt
		cents.append(Vector2(cpt.dot(e), cpt.dot(perp)))
	# crest-aligned runs (union-find)
	var m := cents.size()
	var parent := PackedInt32Array()
	parent.resize(m)
	for i in m:
		parent[i] = i
	for i in m:
		for j in range(i + 1, m):
			var da := (cents[i].x - cents[j].x) / (0.15 * lam)
			var db := (cents[i].y - cents[j].y) / (0.6 * lam)
			if da * da + db * db < 1.0:
				var a := i
				while parent[a] != a:
					a = parent[a]
				var b := j
				while parent[b] != b:
					b = parent[b]
				if a != b:
					parent[a] = b
	var lo := {}
	var hi := {}
	for i in m:
		var r := i
		while parent[r] != r:
			r = parent[r]
		lo[r] = minf(lo.get(r, INF), cents[i].y)
		hi[r] = maxf(hi.get(r, -INF), cents[i].y)
	var runs := []
	for r in lo:
		runs.append((hi[r] - lo[r]) / lam)
	runs.sort()
	return {"caps": m, "run99": runs[int(runs.size() * 0.99)] if runs.size() > 0 else 0.0,
			"run_max": runs[-1] if runs.size() > 0 else 0.0}


## Foam patches in the chase view (every component resolved, 0.5 m cells over 200 m, a cell foamed when its
## intensity is at least 0.5, the active area): {cover: the foamed share, n, median, p95, max: patch sizes (the longer side of the bounding
## box, m)}.
func _caps_patches(sea: Dictionary, kn: float) -> Dictionary:
	var n := 400
	var res := 0.5
	var lm := SeaWhitecaps.level_means()
	var t := 100000.0
	var ck := _caps_comp(sea, t)
	var grp := _caps_grp(sea, t)
	var on := PackedByteArray()
	on.resize(n * n)
	var count := 0
	for j in n:
		for i in n:
			var a := _caps_f(sea, ck, grp, Vector2(i * res - 100.0, j * res - 100.0),
					kn * SeaWhitecaps.KNOT, SeaWhitecaps.MAX_CAPS, 0.0, t)
			if a >= 0.5:
				on[j * n + i] = 1
				count += 1
	var seen := PackedByteArray()
	seen.resize(n * n)
	var sizes := []
	var stack := PackedInt32Array()
	for k in n * n:
		if on[k] == 0 or seen[k] == 1:
			continue
		var x0 := n
		var x1 := -1
		var y0 := n
		var y1 := -1
		stack.append(k)
		seen[k] = 1
		while not stack.is_empty():
			var c := stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			var cx := c % n
			var cy := c / n
			x0 = mini(x0, cx)
			x1 = maxi(x1, cx)
			y0 = mini(y0, cy)
			y1 = maxi(y1, cy)
			for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
				var nx: int = cx + d[0]
				var ny: int = cy + d[1]
				if nx < 0 or ny < 0 or nx >= n or ny >= n:
					continue
				var q := ny * n + nx
				if on[q] == 1 and seen[q] == 0:
					seen[q] = 1
					stack.append(q)
		sizes.append(maxf(x1 - x0 + 1, y1 - y0 + 1) * res)
	sizes.sort()
	if sizes.is_empty():
		return {"cover": 0.0, "n": 0, "median": 0.0, "p95": 0.0, "max": 0.0}
	return {"cover": float(count) / (n * n), "n": sizes.size(), "median": sizes[sizes.size() / 2],
			"p95": sizes[int(sizes.size() * 0.95)], "max": sizes[-1]}


## Periodicity of an n x n field: the largest rise of its normalised autocorrelation (circular, brute force) above
## its mean at the same distance, over shifts of 2 to 16 cells. A lattice shows as peaks near 1, clusters do not.
func _second_peak(f: PackedFloat32Array, n: int) -> float:
	var m := 0.0
	for v in f:
		m += v
	m /= f.size()
	var c := PackedFloat32Array()
	c.resize(f.size())
	var var0 := 0.0
	for k in f.size():
		c[k] = f[k] - m
		var0 += c[k] * c[k]
	if var0 <= 0.0:
		return 0.0
	var ring_sum := PackedFloat32Array()
	var ring_max := PackedFloat32Array()
	var ring_n := PackedInt32Array()
	ring_sum.resize(17)
	ring_max.resize(17)
	ring_n.resize(17)
	ring_max.fill(-1.0)
	for dy in range(-16, 17):
		for dx in range(-16, 17):
			var r := roundi(sqrt(float(dx * dx + dy * dy)))
			if r < 2 or r > 16:
				continue
			var s := 0.0
			for j in n:
				var jj := posmod(j + dy, n) * n
				var row := j * n
				for i in n:
					s += c[row + i] * c[jj + posmod(i + dx, n)]
			s /= var0
			ring_sum[r] += s
			ring_n[r] += 1
			ring_max[r] = maxf(ring_max[r], s)
	var best := 0.0
	for r in range(2, 17):
		best = maxf(best, ring_max[r] - ring_sum[r] / ring_n[r])
	return best


func _corr(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var n := a.size()
	var ma := 0.0
	var mb := 0.0
	for i in n:
		ma += a[i]
		mb += b[i]
	ma /= n
	mb /= n
	var sab := 0.0
	var saa := 0.0
	var sbb := 0.0
	for i in n:
		sab += (a[i] - ma) * (b[i] - mb)
		saa += (a[i] - ma) * (a[i] - ma)
		sbb += (b[i] - mb) * (b[i] - mb)
	return sab / sqrt(maxf(saa * sbb, 1e-30))


func _start_scene() -> void:
	if _tiers_left.is_empty():
		_finish()
		return
	var tier: int = _tiers_left.pop_front()
	_scene = (load("res://scenes/water_test.tscn") as PackedScene).instantiate()
	_scene.get_node("Sea").quality = tier
	root.add_child(_scene)
	_scene_frames = 0


func _process(_delta: float) -> bool:
	if _scene == null:
		return false
	_scene_frames += 1
	if _scene_frames < 90:
		return false
	var sea: Sea = _scene.get_node("Sea")
	var t := sea.get_tier()
	var mesh: ArrayMesh = sea.get_node("Surface").mesh
	var nv: int = mesh.surface_get_array_len(0)
	check(nv == 1 + t["rings"] * t["segments"], "scene tier %s: grid %d vertices" % [t["name"], nv])
	var n_comp: int = sea.material.get_shader_parameter("n_comp")
	check(n_comp == sea.model.components.size() and n_comp > 0, "scene tier %s: %d sea components uploaded" % [
			t["name"], n_comp])
	var n_puff: int = sea.material.get_shader_parameter("n_puff")
	check(n_puff > 0, "scene tier %s: %d puff patches uploaded" % [t["name"], n_puff])
	var rib: Array = (_scene.get_node("Wakes") as SeaWakes).boat_ribbons(0)
	check(rib.size() == 2 and rib[0].row_count() >= 5, "scene tier %s: wake ribbon laid (%d rows)" % [
			t["name"], rib[0].row_count() if rib.size() else 0])
	# the uploaded phases equal the model's for the camera origin
	var comp: PackedVector4Array = sea.material.get_shader_parameter("comp")
	var ph := sea.model.phases(sea.render_time_ms, sea.origin.x, sea.origin.y)
	var worst := 0.0
	for i in n_comp:
		worst = maxf(worst, absf(comp[i].w - ph[i]))
	check(worst < 1e-6, "scene tier %s: uploaded phases match (worst %s cycles)" % [t["name"], sci(worst)])
	# the uploaded wavelengths: one per component, sorted, from (kx, ky), zero padding
	var lam: PackedFloat32Array = sea.material.get_shader_parameter("comp_lam")
	var lam_ok := lam.size() == SeaModel.MAX_COMPONENTS
	for i in n_comp if lam_ok else 0:
		var c: Array = sea.model.components[i]
		lam_ok = lam_ok and absf(lam[i] - SeaModel.wavelength(c[1], c[2])) <= 1e-6 * lam[i]
		lam_ok = lam_ok and (i == 0 or lam[i] <= lam[i - 1])
	check(lam_ok, "scene tier %s: uploaded wavelengths match the components, longest first" % t["name"])
	check_land_scene(sea, t["name"])
	var wb: SubViewport = (_scene.get_node("Wakes") as SeaWakes).wake_buffer()
	check((wb != null) == bool(t["wake_buffer"]), "scene tier %s: wake buffer %s" % [t["name"],
			"made for the drawn wakes" if t["wake_buffer"] else "not made"])
	check_shadows(sea, t)
	# §4.4: off by default (owner, 2026-10-05); the look panel / --caps=on turn the mechanism on
	check(not sea.whitecaps, "scene tier %s: whitecaps off by default" % t["name"])
	sea.whitecaps = true
	sea.update_frame(Vector3(sea.origin.x, 5.0, -sea.origin.y))  # caps_k is uploaded per frame
	var cw: PackedVector4Array = sea.material.get_shader_parameter("caps_w")
	var ck: PackedVector4Array = sea.material.get_shader_parameter("caps_k")
	var sel := SeaWhitecaps.select(sea.model.components)
	check(sel.size() >= 4 and cw == SeaWhitecaps.window_uniforms(sea.model.components, sel) and ck[0].w > 0.0
			and absf(ck[0].z - sea.model.phases(sea.render_time_ms, sea.origin.x, sea.origin.y)[sel[0]]) < 1e-6
			and sea.material.get_shader_parameter("caps_tex") != null,
			"scene tier %s: whitecap weights and foam texture uploaded when turned on" % t["name"])
	sea.whitecaps = false
	if t["name"] == "M":
		check_wake_buffer_lifecycle()
		check_bow_spray()
		check_cat_wakes()
	_scene.queue_free()
	_scene = null
	_start_scene()
	return false


func _finish() -> void:
	print("water renderer checks: %s" % ("all passed" if failures == 0 else "%d failed" % failures))
	quit(0 if failures == 0 else 1)
