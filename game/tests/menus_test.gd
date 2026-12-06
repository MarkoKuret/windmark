extends SceneTree
## Menus tests (menus.md): the lists come from the data on disk, the stepped race setup and the free sail write GameSetup and
## ask for the sail scene, keyboard navigation reaches and changes the rows, the settings file round-trips, the
## apply calls reach their targets, and the pause menu follows the sail scene's pause. Headless.
##   godot --headless --path game -s res://tests/menus_test.gd

const TEST_PATH := "user://menus_test_settings.cfg"

var t := TestLog.new()


func _init() -> void:
	Settings.path = TEST_PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	Settings.reset_current()
	test_data()
	test_look()
	test_settings_round_trip()
	test_device_defaults()
	test_apply()
	test_every_key_applied()
	await test_rebinding()
	await test_live_backdrop()
	await test_main_menu()
	await test_race_card()
	await test_names_fit()
	test_race_estimate()
	test_dev_tools()
	test_briefing()
	await test_weather_card()
	await test_light_rows()
	await test_touches()
	await test_words_keys_ambience()
	await test_pause_menu()
	await test_warmup()
	await test_scene_fade()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	t.finish(self, "menus")


func _disk_ids(dir: String, suffix: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(suffix):
			out.append(f.trim_suffix(suffix))
	out.sort()
	return out


func test_data() -> void:
	t.begin("lists from the data on disk")
	var cls := MenuData.ids(MenuData.classes())
	var disk := _disk_ids(BoatClassData.repo_path("data/classes"), ".boat.json")
	var sorted := cls.duplicate()
	sorted.sort()
	t.ok(sorted == disk and disk.size() >= 2, "classes %s = files %s" % [cls, disk])
	t.ok(MenuData.names(MenuData.classes()).has("Windmark 7 Sportsboat"), "class names from the class files")
	var by_size := MenuData.classes().map(func(e: Dictionary) -> float: return MenuData.class_facts(e["id"])["loa"])
	var ascending := true
	for i in range(1, by_size.size()):
		ascending = ascending and by_size[i] >= by_size[i - 1]
	t.ok(ascending and cls.has("wm7"), "the picker walks the fleet smallest first: %s" % [cls])
	t.ok(MenuData.tallest_mast() > 20.0, "the tallest mast in the fleet: %.1f m" % MenuData.tallest_mast())
	var pr := ClassLineup.profile("wm7")
	t.ok(pr.size() >= 4 and pr[0].size() == 7, "a class's profile: hull, mast, main, headsail (%d shapes)" % pr.size())
	t.ok(ClassLineup.profile("no_such_class").is_empty(), "no profile for an unknown class")
	var ven := MenuData.ids(MenuData.venues())
	t.ok(ven.has("practice_waters") and ven.size() == _disk_ids(BoatClassData.repo_path("data/venues"),
		".venue.json").size(), "venues %s" % [ven])
	t.ok(ven[0] == "practice_waters" and ven.slice(1) == (func() -> Array:
		var rest := ven.slice(1).duplicate()
		rest.sort_custom(func(a: String, b: String) -> bool:
			return MenuData.name_of(MenuData.venues(), a) < MenuData.name_of(MenuData.venues(), b))
		return rest).call(), "the practice venue first, the rest by name")
	var c7 := MenuData.ids(MenuData.courses("practice_waters", "wm7"))
	t.ok(c7.has("practice_waters/example_wl"), "practice_waters courses for wm7: %s" % [c7])
	t.ok(MenuData.courses("practice_waters", "no_such_class").is_empty(), "no course lists an unknown class")
	t.ok(MenuData.courses("no_such_venue", "wm7").is_empty(), "no courses for an unknown venue")


## menus.md §4: one accent (the HUD's yellow) as a fill with navy text, red only for destructive actions, the
## HUD's type.
static func _lum(c: Color) -> float:
	var l := func(x: float) -> float: return x / 12.92 if x <= 0.03928 else pow((x + 0.055) / 1.055, 2.4)
	return 0.2126 * l.call(c.r) + 0.7152 * l.call(c.g) + 0.0722 * l.call(c.b)


static func contrast(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func test_look() -> void:
	t.begin("look: one accent, red for destructive actions, Barlow")
	t.ok(MenuTheme.ACCENT == HudStyle.MARK, "menu accent is the HUD's mark yellow")
	var cloth := MenuTheme.CLOTH_SOLID
	t.ok(contrast(MenuTheme.NAVY, MenuTheme.ACCENT) >= 4.5, "navy text on the yellow fill: %.1f:1"
		% contrast(MenuTheme.NAVY, MenuTheme.ACCENT))
	t.ok(contrast(MenuTheme.NAVY, cloth) >= 4.5 and contrast(MenuTheme.MUTED, cloth) >= 4.5,
		"navy and muted text on the cloth: %.1f:1, %.1f:1" % [contrast(MenuTheme.NAVY, cloth),
		contrast(MenuTheme.MUTED, cloth)])
	t.ok(contrast(MenuTheme.SIGNAL, cloth) >= 4.5, "red text on the cloth (and cloth text on red): %.1f:1"
		% contrast(MenuTheme.SIGNAL, cloth))
	var th := MenuTheme.theme()
	var focus := th.get_stylebox("focus", "Button") as StyleBoxFlat
	t.ok(focus.bg_color == MenuTheme.ACCENT and th.get_color("font_focus_color", "Button") == MenuTheme.NAVY,
		"focused button: yellow fill, navy text")
	var quit := MenuTheme.button("Reset section", MenuTheme.ACTION_SIZE, true)
	t.ok(quit.get_theme_color("font_color") == MenuTheme.SIGNAL and quit.text == "RESET SECTION",
		"a destructive action: red caps")
	t.ok(quit.custom_minimum_size.y >= MenuTheme.ACTION_H, "footer actions are at least %d px tall" % MenuTheme.ACTION_H)
	var item := MenuTheme.button("Quit")
	t.ok(not item.has_theme_color_override("font_color") and th.get_color("font_color", "Button") == MenuTheme.NAVY
		and item.custom_minimum_size.y >= MenuTheme.ITEM_H,
		"menu items: navy, at least %d px tall" % MenuTheme.ITEM_H)
	item.free()
	var pnl := MenuTheme.panel()
	t.ok(pnl.shadow_size == 0 and pnl.border_width_bottom == 0, "cloth panels are flat: no shadow, no edge")
	var f := quit.get_theme_font("font") as FontVariation
	t.ok(f != null and f.base_font.resource_path.ends_with("BarlowSemiCondensed-Bold.ttf"), "buttons in Barlow Bold")
	quit.free()
	var r := MenuRow.range_row("Wind speed", "wind_kn", 4, 25, 1, 12.0, func(v: float) -> String: return "%d kn" % v)
	var vf := r._value.get_theme_font("font") as FontVariation
	t.ok(r._name.text == "Wind speed" and vf != null and vf.opentype_features.size() > 0,
		"rows: sentence-case names, tabular values")
	# the arrows show on the focused row only and keep their room (menus.md §4)
	t.ok(r._value.text == "12 kn" and r._arrows.size() == 1
		and r._arrows[0].get_theme_color("font_color").a == 0.0, "rows: the value alone, no arrows without the focus")
	t.ok(r._name.clip_text == false and r._value.clip_text, "the name shows whole, a long value is trimmed")
	r._focused = true
	r._style()
	t.ok(r._value.text == "‹  12 kn" and r._arrows[0].get_theme_color("font_color") == MenuTheme.NAVY
		and (r.get_theme_stylebox("panel") as StyleBoxFlat).border_width_left == 0,
		"the focused row: the arrows, a plain yellow bar with no edge")
	var pk := MenuRow.picker("venue", ["a", "b"], ["A", "B"], "a")
	t.ok(pk._arrows.size() == 2 and pk._arrows[0].get_theme_color("font_color") == MenuTheme.NAVY
		and pk._value.text == "A", "a picker always shows its two arrows")
	pk.free()
	r.free()


func _odd_settings() -> Settings:
	var s := Settings.new()
	s.helm_mode = PlayerControls.HelmMode.HOLD_TO_STEER
	s.stick_dead_zone = 0.2
	s.keys_toggle = true
	s.weather_helm = true
	s.vibration = 0.3
	s.camera_speed = 1.75
	s.invert_x = true
	s.invert_y = true
	s.heel_follow = 0.4
	s.reduced_motion = true
	s.assist = Hud.Assist.MINIMAL
	s.hud_density = Hud.Density.DATA
	s.ui_scale = 1.15
	s.palette = "tritanopia"
	s.quality = SeaQuality.Tier.H
	s.render_scale = 0.75
	s.aa = "fxaa"
	s.fullscreen = true
	s.vsync = false
	s.fps_limit = 90
	s.capture_preset = "portrait"
	s.master_volume = 0.5
	s.effects_volume = 0.25
	s.signals_volume = 0.75
	s.ambience_volume = 0.0
	s.interface_volume = 0.6
	s.last_setup = {"class_id": "wm12", "fleet_size": 7}
	s.welcomed = true
	s.bindings = {"let_fly": [["key", KEY_Q, ""], [], ["button", JOY_BUTTON_Y]]}
	return s


## menus.md §3 device defaults: the adapter class from injected names, and what a first start picks for it.
func test_device_defaults() -> void:
	t.begin("settings: device defaults at the first start")
	var I := Settings.Gpu.INTEGRATED
	var D := Settings.Gpu.DISCRETE
	var IG := RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
	var DG := RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
	var cases := [
		# adapter, vendor, device type, Steam Deck, class, the anti-aliasing a first start picks
		["Intel(R) UHD Graphics 620", "Intel", IG, false, I, "fxaa"],
		["Intel(R) Iris(R) Xe Graphics", "Intel", IG, false, I, "fxaa"],
		["Intel(R) HD Graphics 520", "Intel", -1, false, I, "fxaa"],
		["Mesa Intel(R) UHD Graphics 620 (KBL GT2)", "Intel", IG, false, I, "fxaa"],
		["Intel(R) Arc(TM) Graphics", "Intel", IG, false, I, "fxaa"],
		["Intel(R) Arc(TM) A770 Graphics", "Intel", DG, false, D, "smaa"],
		["Intel(R) Arc(TM) B580 Graphics", "Intel", -1, false, D, "smaa"],
		["AMD Radeon(TM) Graphics", "AMD", IG, false, I, "fxaa"],
		["AMD Radeon(TM) Vega 8 Graphics", "AMD", -1, false, I, "fxaa"],
		["AMD Radeon(TM) RX Vega 10 Graphics", "AMD", IG, false, I, "fxaa"],
		["AMD Radeon 780M", "AMD", -1, false, I, "fxaa"],
		["AMD Radeon Graphics (RADV RENOIR)", "AMD", IG, false, I, "fxaa"],
		["AMD Radeon RX 6600", "AMD", DG, false, D, "smaa"],
		["AMD Radeon RX 7600M XT", "AMD", DG, false, D, "smaa"],
		["AMD Radeon Pro 5500M", "AMD", DG, false, D, "smaa"],
		["NVIDIA GeForce RTX 3060", "NVIDIA", DG, false, D, "smaa"],
		["NVIDIA GeForce MX450", "NVIDIA", DG, false, D, "smaa"],
		["Apple M1", "Apple", IG, false, Settings.Gpu.APPLE, "smaa"],
		["Apple M5", "Apple", -1, false, Settings.Gpu.APPLE, "smaa"],
		["AMD Custom GPU 0405 (RADV VANGOGH)", "AMD", IG, false, Settings.Gpu.STEAM_DECK, "smaa"],
		["AMD Custom GPU 0932", "AMD", IG, false, Settings.Gpu.STEAM_DECK, "smaa"],
		["AMD Radeon Graphics", "AMD", IG, true, Settings.Gpu.STEAM_DECK, "smaa"],
		["llvmpipe (LLVM 15.0.7, 256 bits)", "Mesa", RenderingDevice.DEVICE_TYPE_CPU, false, I, "fxaa"],
		["Qualcomm(R) Adreno(TM) X1-85 GPU", "Qualcomm", IG, false, I, "fxaa"],
		["Some New GPU", "Unknown", IG, false, I, "fxaa"],
		["Some New GPU", "Unknown", DG, false, D, "smaa"],
		["", "", -1, false, Settings.Gpu.UNKNOWN, "smaa"],
	]
	var wrong := []
	for c in cases:
		var got := Settings.gpu_class(c[0], c[1], c[2], c[3])
		if got != c[4]:
			wrong.append("%s -> %s (want %s)" % [c[0], Settings.Gpu.keys()[got], Settings.Gpu.keys()[c[4]]])
		elif Settings.device_graphics(got)["aa"] != c[5]:
			wrong.append("%s -> %s (want %s)" % [c[0], Settings.device_graphics(got)["aa"], c[5]])
	t.ok(wrong.is_empty(), "adapter classes and anti-aliasing from %d names %s" % [cases.size(), wrong])
	var g := Settings.device_graphics(I)
	t.ok(g["quality"] == SeaQuality.Tier.L and is_equal_approx(g["render_scale"], 0.67) and g["aa"] == "fxaa"
		and g["fps_limit"] == 60, "integrated: tier L at 67 %, FXAA, 60 fps")
	g = Settings.device_graphics(Settings.Gpu.STEAM_DECK)
	t.ok(g["quality"] == SeaQuality.Tier.L and g["render_scale"] == 0.0 and g["aa"] == "smaa" and g["fps_limit"] == 60,
		"Steam Deck: tier L, Auto (native), SMAA, 60 fps")
	for k in [D, Settings.Gpu.APPLE, Settings.Gpu.UNKNOWN]:
		g = Settings.device_graphics(k)
		var fps := 60 if k == Settings.Gpu.APPLE else 0
		t.ok(g["quality"] == SeaQuality.Tier.M and g["render_scale"] == 0.0 and g["aa"] == "smaa"
			and g["fps_limit"] == fps, "%s: M, Auto, SMAA, frame limit %d" % [Settings.Gpu.keys()[k], fps])
	# the first start: no file, so the detected device decides; a file keeps the player's values
	var first := "user://menus_test_first_start.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(first))
	Settings.path = first
	Settings.gpu_override = I
	Settings.reset_current()
	var s := Settings.current()
	t.ok(s.quality == SeaQuality.Tier.L and is_equal_approx(s.render_scale, 0.67) and s.aa == "fxaa",
		"first start on an integrated GPU: tier L at 67 %, FXAA")
	s.quality = SeaQuality.Tier.H
	s.render_scale = 1.0
	s.aa = "smaa"
	s.save_file()
	Settings.reset_current()
	s = Settings.current()
	t.ok(s.quality == SeaQuality.Tier.H and s.render_scale == 1.0 and s.aa == "smaa",
		"a saved file keeps the player's choice")
	s.reset("graphics")
	t.ok(s.quality == SeaQuality.Tier.L and is_equal_approx(s.render_scale, 0.67) and s.aa == "fxaa",
		"Reset Graphics: the device defaults")
	# an older file without the key: SMAA, whatever the device
	var cf := ConfigFile.new()
	cf.load(first)
	cf.erase_section_key("graphics", "aa")
	cf.save(first)
	Settings.reset_current()
	t.ok(Settings.current().aa == "smaa", "a settings file from before the key keeps SMAA on an integrated GPU")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(first))
	Settings.gpu_override = Settings.Gpu.APPLE
	Settings.reset_current()
	s = Settings.current()
	t.ok(s.quality == SeaQuality.Tier.M and s.render_scale == 0.0 and s.aa == "smaa" and s.fps_limit == 60,
		"first start on Apple silicon: M, Auto, SMAA, 60 fps")
	# a version 1 file (before the limit had a device default) with the limit off takes the device's once (menus.md §3)
	s.fps_limit = 0
	s.save_file()
	cf = ConfigFile.new()
	cf.load(first)
	cf.set_value("settings", "version", 1)
	cf.set_value("graphics", "render_scale", 1.0)
	cf.save(first)
	Settings.reset_current()
	t.ok(Settings.current().fps_limit == 60, "a version 1 file with no limit takes the 60 fps limit on Apple silicon")
	t.ok(Settings.current().render_scale == 0.0, "a version 1 file's render scale (the old row's 100 %) back to Auto")
	Settings.current().fps_limit = 0
	Settings.current().save_file()
	Settings.reset_current()
	t.ok(Settings.current().fps_limit == 0, "a version 2 file keeps the player's Off")
	Settings.current().render_scale = 0.85
	Settings.current().save_file()
	Settings.reset_current()
	t.ok(is_equal_approx(Settings.current().render_scale, 0.85), "a version 2 file keeps its render scale")
	cf.load(first)
	cf.set_value("settings", "version", 1)
	cf.set_value("graphics", "fps_limit", 90)
	cf.save(first)
	Settings.reset_current()
	t.ok(Settings.current().fps_limit == 90, "a version 1 file keeps a limit the player chose")
	s = Settings.current()
	s.fps_limit = 144
	s.reset("graphics")
	t.ok(s.fps_limit == 60, "a reset of the graphics fields: the device's frame rate limit")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(first))
	Settings.gpu_override = Settings.Gpu.STEAM_DECK
	Settings.reset_current()
	s = Settings.current()
	t.ok(s.quality == SeaQuality.Tier.L and s.render_scale == 0.0 and s.aa == "smaa",
		"first start on a Steam Deck: L, Auto, SMAA")
	Settings.gpu_override = -1
	Settings.path = TEST_PATH
	Settings.reset_current()


func test_settings_round_trip() -> void:
	t.begin("settings save and load")
	var fresh := Settings.new()
	var s := _odd_settings()
	var differs := 0
	for sec in Settings.FIELDS:
		for f in Settings.FIELDS[sec]:
			if s.get(f) != fresh.get(f):
				differs += 1
			else:
				t.ok(false, "test value of %s is its default" % f)
	t.ok(s.save_file(TEST_PATH) == OK, "saved")
	var back := Settings.new()
	t.ok(back.load_file(TEST_PATH) == OK, "loaded")
	t.ok(back.to_dict() == s.to_dict(), "every field back (%d fields)" % differs)
	var cf := ConfigFile.new()
	cf.load(TEST_PATH)
	t.ok(cf.get_value("settings", "version", 0) == Settings.VERSION, "file carries its version")
	# a damaged file: wrong types keep the defaults, out-of-range values are clamped
	cf.set_value("controls", "stick_dead_zone", "wide")
	cf.set_value("controls", "vibration", 9.0)
	cf.set_value("hud", "assist", 7)
	cf.set_value("graphics", "vsync", 3)
	cf.set_value("graphics", "render_scale", 7)
	cf.set_value("graphics", "aa", "msaa")
	t.ok(not cf.has_section_key("graphics", "capture_preset") and back.capture_preset == "off",
		"the capture preset is session only: not saved, Off after a load (menus.md §3)")
	cf.set_value("graphics", "capture_preset", "portrait")
	cf.save(TEST_PATH)
	var d := Settings.new()
	d.load_file(TEST_PATH)
	t.near(d.stick_dead_zone, 0.10, 1e-9, "wrong type keeps the default")
	t.near(d.vibration, 1.0, 1e-9, "vibration clamped to 100 %")
	t.ok(d.assist == Hud.Assist.MINIMAL, "assist clamped to Minimal")
	t.ok(d.vsync == true, "vsync of the wrong type keeps the default")
	t.near(d.render_scale, 1.0, 1e-9, "render scale clamped to 100 %")
	t.ok(d.aa == "smaa", "an unknown anti-aliasing keeps SMAA")
	t.ok(d.capture_preset == "off", "a capture preset in an older file is ignored: the game starts with it Off")
	t.ok(Settings.new().capture_preset == "off", "capture preset defaults to Off")
	t.near(Settings.new().render_scale, 0.0, 0.0, "render scale defaults to Auto")
	t.ok(Settings.new().load_file("user://no_such_settings.cfg") != OK, "missing file: defaults")
	s.reset("audio")
	t.near(s.master_volume, fresh.master_volume, 1e-9, "reset a section: audio back to defaults")
	t.ok(s.fps_limit == 90, "reset a section keeps the others")
	s.reset("graphics")
	t.ok(s.capture_preset == "off", "reset graphics turns the capture preset off")
	var u := _odd_settings()
	u.reset("audio")
	t.ok(u.capture_preset == "portrait", "reset of another section keeps the capture preset")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


func test_apply() -> void:
	t.begin("apply reaches its targets")
	var s := _odd_settings()
	var pc := PlayerControls.new()
	s.apply_controls(pc)
	t.ok(pc.helm_mode == PlayerControls.HelmMode.HOLD_TO_STEER, "controls: helm key mode")
	t.near(pc.stick_dead_zone, 0.2, 1e-9, "controls: stick dead zone")
	t.ok(pc.let_fly_toggle and pc.helm_fine_toggle, "controls: the held keys as toggles")
	var rig := CameraRig.new()
	s.apply_cameras(rig)
	var o := rig.options
	t.near(o.speed, 1.75, 1e-9, "cameras: speed")
	t.ok(o.invert_orbit_x and o.invert_orbit_y and o.invert_look_x and o.invert_look_y,
		"cameras: one inversion per axis on the orbit and the look")
	t.ok(o.reduced_motion and o.boost_toggle, "cameras: reduced motion, the boost as a toggle")
	t.near(rig.onboard.heel_follow, 0.4, 1e-9, "cameras: onboard heel follow")
	rig.call("free")
	var hud := Hud.new()
	s.apply_hud(hud)
	t.ok(hud.assist == Hud.Assist.MINIMAL, "HUD: assist preset")
	hud.free()
	var sea := (load("res://scenes/sea/sea.tscn") as PackedScene).instantiate() as Sea
	s.apply_sea(sea)
	t.ok(sea.quality == SeaQuality.Tier.H, "sea: quality tier")
	sea.free()
	var fps := Engine.max_fps
	var scale := root.content_scale_factor
	s.apply_display(root)
	t.ok(Engine.max_fps == 90, "display: frame rate limit")
	Settings.set_background(true)
	t.ok(Engine.max_fps == Settings.BACKGROUND_FPS, "no focus: at most %d fps" % Settings.BACKGROUND_FPS)
	Settings.set_background(false)
	t.ok(Engine.max_fps == 90, "the focus back: the player's limit back")
	t.ok(Settings.background_cap(0) == 30 and Settings.background_cap(144) == 30 and Settings.background_cap(24) == 24,
		"background cap: 30, or the player's lower limit")
	t.near(root.content_scale_factor, 1.15, 1e-6, "display: UI scale")
	Engine.max_fps = fps
	root.content_scale_factor = scale
	test_render_scale(s)
	s.apply_audio()
	var m := AudioServer.get_bus_index("Master")
	t.near(AudioServer.get_bus_volume_db(m), linear_to_db(0.5), 1e-3, "audio: master volume")
	Settings.new().apply_audio()


## menus.md §3 render scale: the setting on the root viewport's 3D scale and upscaler, the 2D untouched, Auto's
## rule, the command-line override.
func test_render_scale(s: Settings) -> void:
	var sc0 := root.scaling_3d_scale
	var mode0 := root.scaling_3d_mode
	var cs0 := root.content_scale_factor
	s.apply_display(root)
	t.near(root.scaling_3d_scale, 0.75, 1e-6, "render scale: 75 % on the viewport's 3D scale")
	var rd := RenderingServer.get_current_rendering_method() in ["forward_plus", "mobile"]
	t.ok(root.scaling_3d_mode == (Viewport.SCALING_3D_MODE_FSR if rd else Viewport.SCALING_3D_MODE_BILINEAR),
		"render scale: FSR 1.0 upscales on %s (mode %d)" % [RenderingServer.get_current_rendering_method(),
		root.scaling_3d_mode])
	t.near(root.content_scale_factor, 1.15, 1e-6, "render scale leaves the 2D (UI scale) alone")
	var a := Settings.new()
	a.render_scale = 0.0
	a.apply_render_scale(root)
	var want := Settings.auto_render_scale(root.size, DisplayServer.screen_get_scale())
	t.near(root.scaling_3d_scale, want, 1e-6, "Auto on a %s window: %.2f" % [root.size, want])
	a.render_scale = 1.0
	a.apply_render_scale(root)
	t.ok(root.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR and absf(root.scaling_3d_scale - 1.0) < 1e-6,
		"100 %: no upscaler")
	# water_render.md §7: SMAA at every scale and upscaler, off only under a temporal upscaler
	t.ok(root.screen_space_aa == Viewport.SCREEN_SPACE_AA_SMAA, "100 %%: SMAA (screen-space AA %d)" % root.screen_space_aa)
	t.ok(int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/screen_space_aa")) == Viewport.SCREEN_SPACE_AA_SMAA,
		"project default: SMAA from start-up")
	for m in [Viewport.SCALING_3D_MODE_BILINEAR, Viewport.SCALING_3D_MODE_FSR, Viewport.SCALING_3D_MODE_METALFX_SPATIAL]:
		t.ok(Settings.screen_space_aa(m) == Viewport.SCREEN_SPACE_AA_SMAA, "SMAA with %s" % Settings.upscaler_name(m))
	for m in [Viewport.SCALING_3D_MODE_FSR2, Viewport.SCALING_3D_MODE_METALFX_TEMPORAL]:
		t.ok(Settings.screen_space_aa(m) == Viewport.SCREEN_SPACE_AA_DISABLED, "no SMAA under %s" % Settings.upscaler_name(m))
	# the player's setting (menus.md §3), the temporal upscalers over it, the command line over both
	t.ok(Settings.screen_space_aa(Viewport.SCALING_3D_MODE_FSR, "fxaa") == Viewport.SCREEN_SPACE_AA_FXAA, "setting: FXAA")
	t.ok(Settings.screen_space_aa(Viewport.SCALING_3D_MODE_FSR2, "fxaa") == Viewport.SCREEN_SPACE_AA_DISABLED,
		"no FXAA under FSR2 either")
	a.aa = "fxaa"
	a.apply_render_scale(root)
	t.ok(root.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA, "the FXAA setting on the root viewport")
	a.aa = "smaa"
	a.apply_render_scale(root)
	t.ok(root.screen_space_aa == Viewport.SCREEN_SPACE_AA_SMAA, "and SMAA again")
	Settings.aa_override = "fxaa"
	t.ok(Settings.screen_space_aa(Viewport.SCALING_3D_MODE_FSR) == Viewport.SCREEN_SPACE_AA_FXAA, "--aa=fxaa for this run")
	Settings.aa_override = "smaa"
	t.ok(Settings.screen_space_aa(Viewport.SCALING_3D_MODE_FSR, "fxaa") == Viewport.SCREEN_SPACE_AA_SMAA,
		"--aa=smaa over the FXAA setting")
	Settings.aa_override = ""
	for c in [[Vector2i(2560, 1600), 2.0, 0.67], [Vector2i(2560, 1600), 1.0, 0.67], [Vector2i(2880, 1800), 2.0, 0.67],
			[Vector2i(3840, 2160), 1.0, 0.5301], [Vector2i(6880, 2880), 1.0, 0.3430],
			[Vector2i(1920, 1200), 1.0, 1.0], [Vector2i(1920, 1080), 1.0, 1.0], [Vector2i(1280, 800), 1.0, 1.0],
			[Vector2i(1280, 800), 2.0, 1.0], [Vector2i(1440, 900), 2.0, 0.67], [Vector2i(2560, 1080), 1.0, 0.67]]:
		t.near(Settings.auto_render_scale(c[0], c[1]), c[2], 1e-3, "Auto at %s, screen scale %.1f" % [c[0], c[1]])
	# the portrait capture preset (menus.md §3): Auto picks 100 %, the window is 1080 x 1920 or the largest 9:16
	a.render_scale = 0.0
	a.capture_preset = "portrait"
	t.near(a.effective_render_scale(root), 1.0, 1e-9, "capture preset: Auto picks 100 %")
	a.render_scale = 0.75
	t.near(a.effective_render_scale(root), 0.75, 1e-9, "capture preset: a chosen render scale stays")
	a.capture_preset = "off"
	a.render_scale = 1.0
	for c in [[Vector2i(2560, 1950), Vector2i(1080, 1920)], [Vector2i(3840, 2100), Vector2i(1080, 1920)],
			[Vector2i(1920, 1050), Vector2i(590, 1050)], [Vector2i(1440, 875), Vector2i(492, 875)],
			[Vector2i(500, 1920), Vector2i(500, 888)]]:
		t.ok(Settings.capture_window_size(c[0]) == c[1], "portrait window on a %s usable area: %s (%s)" % [c[0],
			c[1], Settings.capture_window_size(c[0])])
	# on, off: the window gets its previous size back, centred in the usable area
	var usable := Rect2i(Vector2i(0, 25), Vector2i(2560, 1950))
	var w := Settings.new()
	t.ok(w.capture_window_rect(Vector2i(1600, 900), usable) == Rect2i(), "Off: no change")
	w.capture_preset = "portrait"
	t.ok(w.capture_window_rect(Vector2i(1600, 900), usable) == Rect2i(Vector2i(740, 40), Vector2i(1080, 1920)),
		"Portrait: 1080 x 1920 centred")
	t.ok(w.capture_window_rect(Vector2i(1080, 1920), usable) == Rect2i(), "Portrait again: no change")
	w.capture_preset = "off"
	t.ok(w.capture_window_rect(Vector2i(1080, 1920), usable) == Rect2i(Vector2i(480, 550), Vector2i(1600, 900)),
		"Off: the previous 1600 x 900 back, centred")
	t.ok(w.capture_window_rect(Vector2i(1600, 900), usable) == Rect2i(), "Off again: nothing remembered")
	Settings.render_scale_override = 0.5
	a.apply_render_scale(root)
	t.near(root.scaling_3d_scale, 0.5, 1e-6, "command-line override replaces the setting")
	Settings.upscaler_override = "bilinear"
	a.apply_render_scale(root)
	t.ok(root.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR, "command-line upscaler override")
	Settings.render_scale_override = 0.0
	Settings.upscaler_override = ""
	root.scaling_3d_scale = sc0
	root.scaling_3d_mode = mode0
	root.content_scale_factor = cs0


class StubSim extends SimSource:
	var ev := []

	func contact_events() -> Array:
		return ev


## menus.md §3 "Where each setting goes": every key of the settings file reaches its target (only settings the game
## reads are offered).
func test_every_key_applied() -> void:
	t.begin("every setting is applied")
	var s := _odd_settings()
	var fresh := Settings.new()
	var pc := PlayerControls.new()
	s.apply_controls(pc)
	var rig := CameraRig.new()
	s.apply_cameras(rig)
	var hud := Hud.new()
	s.apply_hud(hud)
	var sea := (load("res://scenes/sea/sea.tscn") as PackedScene).instantiate() as Sea
	s.apply_sea(sea)
	var fps := Engine.max_fps
	var cs := root.content_scale_factor
	var sc3 := root.scaling_3d_scale
	s.apply_display(root)
	s.apply_audio()
	s.apply_bindings()
	var bus := func(n: String) -> float: return db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(n)))
	var got := {
		"controls.helm_mode": pc.helm_mode == s.helm_mode,
		"controls.stick_dead_zone": is_equal_approx(pc.stick_dead_zone, s.stick_dead_zone),
		"controls.keys_toggle": pc.let_fly_toggle and pc.helm_fine_toggle and hud.rankings_toggle
			and rig.options.boost_toggle,
		"controls.vibration": is_equal_approx(pc.rumble.strength, s.vibration),
		# applied at world creation (core_sim_source.gd create), not by apply_controls
		"controls.weather_helm": s.weather_helm == true,
		"cameras.camera_speed": is_equal_approx(rig.options.speed, s.camera_speed),
		"cameras.invert_x": rig.options.invert_orbit_x and rig.options.invert_look_x,
		"cameras.invert_y": rig.options.invert_orbit_y and rig.options.invert_look_y,
		"cameras.heel_follow": is_equal_approx(rig.onboard.heel_follow, s.heel_follow),
		"cameras.reduced_motion": rig.options.reduced_motion,
		"hud.assist": hud.assist == s.assist,
		"hud.hud_density": hud.density == s.hud_density and not hud.density_auto,
		"hud.ui_scale": is_equal_approx(root.content_scale_factor, s.ui_scale),
		"hud.palette": HudStyle.palette == "tritanopia" and HudStyle.STBD == HudStyle.PALETTES["tritanopia"][0]
			and HudStyle.TINTS[RaceHudValues.Tint.RED] == HudStyle.PALETTES["tritanopia"][1],
		"graphics.quality": sea.quality == s.quality,
		"graphics.render_scale": is_equal_approx(root.scaling_3d_scale, s.render_scale),
		"graphics.aa": root.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA,
		"graphics.fullscreen": DisplayServer.get_name() == "headless",  # the window mode: not in headless runs
		"graphics.vsync": DisplayServer.get_name() == "headless",
		"graphics.fps_limit": Engine.max_fps == s.fps_limit,
		"menu.last_setup": true,  # the setup pages and Continue (test_main_menu, test_touches)
		"menu.welcomed": true,  # the first-launch screen (test_touches)
		"bindings.bindings": Bindings.slots("let_fly") == s.bindings["let_fly"],
	}
	for f in Settings.BUSES:
		var ok := true
		for b in Settings.BUSES[f]:
			ok = ok and (absf(bus.call(b) - float(s.get(f))) < 1e-3 or (float(s.get(f)) <= 0.0
				and AudioServer.is_bus_mute(AudioServer.get_bus_index(b))))
		got["audio." + f] = ok
	for sec in Settings.FIELDS:
		for f in Settings.FIELDS[sec]:
			var k: String = sec + "." + f
			t.ok(got.get(k, false), "%s applied" % k)
	t.ok("voice" in Settings.BUSES["signals_volume"], "the signals volume drives the hails' voice bus too")
	t.ok(not (SettingsPanel.HELP["signals_volume"] as String).to_lower().contains("hail"),
		"the signals help promises no hails (online only): %s" % SettingsPanel.HELP["signals_volume"])
	# a file from an older build with the dropped keys: the others load, the dropped ones are not written again
	var old := ConfigFile.new()
	old.set_value("settings", "version", 1)
	old.set_value("hud", "captions", true)
	old.set_value("audio", "voice_volume", 0.2)
	old.set_value("controls", "stick_curve", 2.0)
	old.set_value("controls", "let_fly_toggle", true)
	old.set_value("cameras", "invert_look_y", true)
	old.set_value("cameras", "smooth_switch", true)
	old.set_value("audio", "master_volume", 0.4)
	var old_path := "user://menus_test_old.cfg"
	old.save(old_path)
	var older := Settings.new()
	t.ok(older.load_file(old_path) == OK and is_equal_approx(older.master_volume, 0.4), "an older file still loads")
	older.save_file(old_path)
	var back := ConfigFile.new()
	back.load(old_path)
	t.ok(not back.has_section_key("hud", "captions") and not back.has_section_key("audio", "voice_volume")
		and not back.has_section_key("controls", "stick_curve") and not back.has_section_key("controls", "let_fly_toggle")
		and not back.has_section_key("cameras", "invert_look_y") and not back.has_section_key("cameras", "smooth_switch"),
		"the dropped keys are not saved again")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(old_path))
	# back to the defaults
	fresh.apply_hud(hud)
	t.ok(HudStyle.palette == "standard" and HudStyle.PORT == Color("#FF4438"), "standard palette back")
	fresh.apply_bindings()
	Engine.max_fps = fps
	root.content_scale_factor = cs
	root.scaling_3d_scale = sc3
	fresh.apply_audio()
	hud.free()
	rig.call("free")
	sea.free()
	# the options' behaviour: rankings toggle, camera boost toggle, vibration
	var h := Hud.new()
	h.ui_input(RawInput.new().hold(&"rankings"))
	t.ok(h.show_ranking, "rankings hold: open while held")
	h.ui_input(RawInput.new())
	t.ok(not h.show_ranking, "rankings hold: closed on release")
	h.rankings_toggle = true
	h.ui_input(RawInput.new().press(&"rankings"))
	h.ui_input(RawInput.new())
	t.ok(h.show_ranking, "rankings toggle: a press opens it")
	var dens := h.density
	h.ui_input(RawInput.new().press(&"rankings_pad"), 0.05)
	h.ui_input(RawInput.new(), 0.05)
	t.ok(not h.show_ranking and h.density == dens, "rankings toggle: a View press closes it and leaves the density")
	h.free()
	var fc := FreeCamera.new()
	var o := CamTypes.Options.new()
	var ci := CameraInput.new()
	ci.boost = true
	fc.handle_input(ci, o, 0.016)
	t.ok(fc._boost, "boost hold: on while held")
	o.boost_toggle = true
	ci = CameraInput.new()
	fc.handle_input(ci, o, 0.016)
	t.ok(fc._boost, "boost toggle: stays on when released")
	ci.boost_pressed = true
	fc.handle_input(ci, o, 0.016)
	t.ok(not fc._boost, "boost toggle: the next press turns it off")
	var rb := Rumble.new()
	rb.devices = [99]  # no such pad: nothing is driven in the test
	rb.strength = 0.5
	var stub := StubSim.new()
	stub.ev = [{"boat": 0, "begin": true, "closing_speed": 1.0}, {"boat": 1, "begin": true, "closing_speed": 4.0}]
	rb.tick(stub, 0)
	rb.frame(0.05, false)
	t.near(rb.strong, 0.25, 1e-6, "vibration: own contact min(1, 1.0 / 2) x 50 %")
	rb.frame(0.2, false)
	t.near(rb.strong, 0.0, 1e-6, "vibration: the contact rumble lasts 0.2 s")
	rb.frame(0.016, true)
	t.near(rb.weak, 0.05, 1e-6, "vibration: let fly buzz 0.1 x 50 %")
	rb.strength = 0.0
	rb.frame(0.016, true)
	t.ok(rb.weak == 0.0 and rb.strong == 0.0, "vibration Off: nothing")
	rb.strength = 1.0
	rb.frame(0.016, true, false)
	t.ok(rb.weak == 0.0, "no vibration while not sailing (paused, watching)")


## menus.md §3 Rebinding: bind a slot, the conflict shown on both rows, default pairs not conflicts, clear, reset,
## saved and loaded with the settings.
func test_rebinding() -> void:
	t.begin("rebinding")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	Settings.reset_current()
	var st := Settings.current()
	st.apply_bindings()
	t.ok(Bindings.all_conflicts().is_empty(), "the defaults have no conflicts (context pairs: %s)" %
		["Shift for fine helm and camera boost" if Bindings.default_pair("helm_fine", "camera_boost") else "none"])
	var p := SettingsPanel.new()
	p.build(st)
	root.add_child(p)
	await process_frame
	p.show_section("controls", false)
	t.ok(p.binding_rows.is_empty() and p.rows.size() == 3, "Controls: three options, no bindings under them")
	p.show_section("advanced", false)
	var row: BindingRow = p.binding_rows.get("let_fly")
	t.ok(row != null and p.binding_rows.size() == Bindings.actions().size(), "a row per action (%d)"
		% p.binding_rows.size())
	# WM-208: hail and protest are online only, not in the list until online play exists; no wind shadow view row
	t.ok(not p.binding_rows.has("hail") and not p.binding_rows.has("protest") and p.binding_rows.has("map")
		and not p.binding_rows.has("wind_shadow_view"), "no Hail, Protest or Wind shadow view row")
	t.ok(Bindings.slots("map")[2] == ["button", JOY_BUTTON_DPAD_UP], "the map's Pad slot: D-pad up")
	t.ok(row._slots.size() == 3 and p.binding_rows["camera_zoom_in"]._slots.size() == 4,
		"Key 1, Key 2, Pad (zoom: three keys, its defaults have three)")
	# keyboard: focus the row, pick Key 2, Enter listens, T binds
	row.grab_focus()
	await process_frame
	_key("ui_right")
	await process_frame
	t.ok(row.slot == 1, "right picks Key 2")
	_key("ui_accept")
	await process_frame
	t.ok(row.listening and row._slots[1].text == "Press a key", "Enter listens: %s" % row._slots[1].text)
	var k := InputEventKey.new()
	k.physical_keycode = KEY_T
	k.pressed = true
	root.push_input(k)
	await process_frame
	t.ok(not row.listening and Bindings.slots("let_fly")[1] == ["key", KEY_T, ""], "T bound to let fly's Key 2")
	t.ok(InputMap.action_has_event("let_fly", Bindings.decode(["key", KEY_T, ""])), "in the input map at once")
	t.ok(row.conflicts.has(1) and p.binding_rows["auto_trim"].conflicts.has(0),
		"conflict with auto trim shown on both rows")
	t.ok(row.help.contains("Auto trim"), "the help names the other action: %s" % row.help)
	t.ok(st.bindings.has("let_fly") and not st.bindings.has("auto_trim"), "only the changed action stored")
	# a gamepad button goes to the Pad slot whichever slot is picked; Esc cancels
	row.slot = 0
	row.listen()
	var jb := InputEventJoypadButton.new()
	jb.button_index = JOY_BUTTON_Y
	jb.pressed = true
	root.push_input(jb)
	await process_frame
	t.ok(Bindings.slots("let_fly")[2] == ["button", JOY_BUTTON_Y] and row.conflicts.has(2),
		"Y to the Pad slot (conflicts with camera next)")
	row.listen()
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await process_frame
	t.ok(not row.listening and p.is_visible_in_tree(), "Esc cancels listening (the settings stay open)")
	# a modifier alone binds itself on release; with a key, the combination
	row.slot = 0
	row.listen()
	var sh := InputEventKey.new()
	sh.physical_keycode = KEY_SHIFT
	sh.pressed = true
	root.push_input(sh)
	var f2 := InputEventKey.new()
	f2.physical_keycode = KEY_F2
	f2.shift_pressed = true
	f2.pressed = true
	root.push_input(f2)
	await process_frame
	t.ok(Bindings.slots("let_fly")[0] == ["key", KEY_F2, "shift"], "Shift + F2: %s" % [Bindings.slots("let_fly")[0]])
	# clear a slot
	row.slot = 2
	row.clear_slot()
	t.ok(Bindings.slots("let_fly")[2].is_empty(), "Delete or X clears the slot")
	# saved on close, applied at start
	p.close()
	var back := Settings.new()
	back.load_file(TEST_PATH)
	t.ok(back.bindings.get("let_fly", []) == Bindings.slots("let_fly"), "saved in the settings file: %s"
		% [back.bindings.get("let_fly")])
	Bindings.apply({})
	back.apply_bindings()
	t.ok(Bindings.slots("let_fly")[1] == ["key", KEY_T, ""], "loaded and applied at start")
	# reset
	p.reset_bindings()
	t.ok(Bindings.slots("let_fly") == Bindings.default_slots("let_fly") and st.bindings.is_empty()
		and Bindings.all_conflicts().is_empty(), "Reset bindings: the defaults, nothing stored, no conflicts")
	t.ok(SettingsPanel.binding_text("let_fly").contains("Space"), "bindings shown: %s" %
		SettingsPanel.binding_text("let_fly"))
	p.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	Settings.reset_current()


func _key(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	root.push_input(e)
	var r := InputEventAction.new()
	r.action = action
	r.pressed = false
	root.push_input(r)


## menus.md §4 live backdrop: the sail scene with AI boats only, no chrome, no input, no sound, a drifting
## camera; the painted backdrop when it does not load.
func test_live_backdrop() -> void:
	t.begin("main menu: live backdrop")
	Settings.reset_current()
	Settings.current().welcomed = true
	Settings.current().quality = SeaQuality.Tier.L
	var m := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	m.change_scenes = false
	root.add_child(m)
	await process_frame
	t.ok(m.stage != null and m.stage.scene != null, "the sail scene runs behind the menu")
	if m.stage != null and m.stage.scene != null:
		var sc: Variant = m.stage.scene
		t.ok(not m.backdrop.draw_scene and m.backdrop.haze, "painted scene off, the haze on")
		var n := m.stage.boat_count()
		print("  backdrop: %d boats on %s" % [n, "the core" if sc.on_core else "FakeSim"])
		t.ok(n == (MenuStage.FLEET_L if sc.on_core else 1), "%d boats on tier L (%s)" % [n,
			"core" if sc.on_core else "FakeSim"])
		t.ok(not m.stage.sun_shadows() and Engine.max_fps == MenuStage.FPS_L,
			"tier L: no sun shadows, %d fps cap (max_fps %d)" % [MenuStage.FPS_L, Engine.max_fps])
		Settings.current().fps_limit = 144
		m._setting_changed("fps_limit")
		t.ok(Engine.max_fps == MenuStage.FPS_L, "a display change keeps the 30 fps cap on L")
		Settings.current().fps_limit = 0
		t.ok(not sc.racing and sc.watch, "no player: every boat sails itself")
		t.ok(not sc.hud.visible, "no HUD")
		t.ok(sc.get_node_or_null("PauseMenu") == null, "no pause menu")
		t.ok(sc.scripted_input != null and sc.scripted_input.pressed.is_empty(), "no player input reaches it")
		t.ok(not sc.audio.audible, "silent")
		if sc.course_view != null:
			t.ok(not sc.course_view.show_guides and not sc.course_view.show_laylines, "no course guides on the water")
		t.ok(sc.sea.quality == SeaQuality.Tier.L, "the player's quality tier")
		var cam := m.stage.camera()
		t.ok(cam != null and cam.current, "seen through the scene's camera")
		var p0 := cam.global_position
		for i in 30:
			await process_frame
		var p1 := cam.global_position
		var d := Vector2(p1.x, p1.z).distance_to(Vector2(m.stage._focus.x, m.stage._focus.z))
		t.ok(p0.distance_to(p1) > 0.01 and d > MenuStage.DIST.x * 0.8 and d < MenuStage.DIST.y * 1.2
			and p1.y >= 3.0, "the camera drifts round the boat at %.0f m, %.1f m up" % [d, p1.y])
		# the showcase boat (menus.md §4.1): the Boat step puts the chosen class on the water and the camera
		# circles it; the class swaps it, the sail number repaints it, leaving the step frees it
		root.size = Vector2i(1280, 800)
		m.open_page("quick")
		await process_frame
		await process_frame
		var st := m.stage
		var q := m.quick
		var cls0 := str(q.rows["class_id"].value)
		t.ok(st.showcase != null and st.showcase_class == cls0 and st.showcase.get_parent() == sc
			and st.showcase.model != null, "the Boat step: a showcase %s on the stage" % cls0)
		var sv := st._show_sails
		var info := st.showcase.info
		t.ok(sv != null and sv.sails.size() == info.sails.size() and sv.front < 0, "a sail state per sail, no front sail set")
		var first := st.showcase
		for i in 20:
			await process_frame
		var at := st.showcase.global_position
		var want := Frames.enu_to_scene(MenuStage.SHOW_POS.x, MenuStage.SHOW_POS.y, 0.0)
		var mast_ref := MenuStage.reference_mast(cls0, info.loa)
		var lift := MenuStage.lift_for(cls0)
		t.ok(Vector2(at.x, at.z).distance_to(Vector2(want.x, want.z)) < 0.01 and absf(at.y - lift) < 0.01
			and lift > MenuData.class_draft(cls0) + 0.5,
			"the boat hangs at its place, its keel clear of the water: %s (draft %.2f m)" % [at, MenuData.class_draft(cls0)])
		t.ok(absf(st._show_sails.awa - MenuStage.SHOW_AWA) < 1e-9
			and absf(st.showcase.global_transform.basis.y.angle_to(Vector3.UP)) < 1e-3, "upright on its cradle")
		var up := 0
		for sst in st._show_sails.sails:
			up += 1 if sst.phase != SimSource.Phase.DOWN else 0
		t.ok(up == 0, "every sail down in the yard")
		t.ok(st.yard != null and st.yard.visible and st.yard.cradle_parts() >= 10
			and absf(lift - BoatYard.waterline(MenuData.class_draft(cls0))) < 1e-6 and BoatYard.TOP > 1.0,
			"the yard: a quay clear of the waves, a cradle of %d parts under the boat" % st.yard.cradle_parts())
		# the site (menus.md §4.1): the water's edge close beside the boat, a lift, a shed, containers; nothing
		# where the camera goes round
		var ys := st.yard.site
		t.ok(ys.has("quay") and ys.has("lift") and ys.has("shed") and ys["containers"].size() >= 4
			and ys["bollards"].size() >= 10 and ys["bay"].size() == 4 and BoatYard.EDGE < 20.0,
			"the yard's site: quay, lift, shed, %d containers, %d bollards, the water %d m from the boat"
			% [ys["containers"].size(), ys["bollards"].size(), BoatYard.EDGE])
		var blocked := []
		for part in st.yard.find_children("*", "MeshInstance3D", true, false):
			var mi := part as MeshInstance3D
			if mi.name in ["Quay", "QuayWall", "EdgeLine", "Shadow"] or String(mi.name).begins_with("BayLine"):
				continue
			var rel: Vector3 = mi.global_position - st.yard.global_position
			if rel.y + 0.5 * mi.get_aabb().size.y - BoatYard.TOP < 2.0:
				continue  # low things (bollards, wheels) are far under the camera
			var reach := 0.5 * Vector2(mi.get_aabb().size.x, mi.get_aabb().size.z).length()
			var away := Vector2(rel.x, rel.z).length()
			if away + reach > BoatYard.CLEAR_RING.x and away - reach < BoatYard.CLEAR_RING.y:
				blocked.append("%s at %.0f m" % [mi.name, away])
		var orbit: float = MenuStage.SHOW_DIST * mast_ref + MenuStage.SHOW_DIST_ADD
		t.ok(blocked.is_empty() and orbit > BoatYard.CLEAR_RING.x and orbit < BoatYard.CLEAR_RING.y,
			"nothing stands where the camera goes round (%.0f m): %s" % [orbit, blocked])
		t.ok(MenuData.class_draft("wmc") > 0.5 and MenuData.class_draft("wm16") > MenuData.class_draft("wm7"),
			"the draft from the keel, the boards or the rudder")
		var cp := cam.global_position
		var focus := Frames.enu_to_scene(MenuStage.SHOW_POS.x, MenuStage.SHOW_POS.y, 0.0)
		var dist := Vector2(cp.x, cp.z).distance_to(Vector2(focus.x, focus.z))
		var mast := MenuStage.reference_mast(cls0, info.loa)
		t.ok(absf(mast - MenuData.tallest_mast()) < 1e-6 and mast > MenuData.class_facts("wm7")["mast_height"] + 1.0,
			"the camera's reference is the fleet's tallest mast (%.1f m), not this class's" % mast)
		t.ok(absf(dist - (MenuStage.SHOW_DIST * mast + MenuStage.SHOW_DIST_ADD)) < 0.5
			and absf(cp.y - BoatYard.TOP - MenuStage.SHOW_HEIGHT * mast) < 0.5, "the camera circles it at %.1f m, %.1f m up" % [dist, cp.y])
		t.ok(st.frame_x > 0.0 and st.frame_x < 0.5 and st.frame_offset(cam) < 0.0,
			"the boat framed left of centre, clear of the page (frame_x %.2f)" % st.frame_x)
		var b0 := st._show_bearing
		for i in 10:
			await process_frame
		t.ok(st._show_bearing != b0, "the camera goes round")
		var bearing_before := st._show_bearing
		var eye_before := cam.global_position
		q.rows["class_id"].step_value(1)
		await process_frame
		var cls1 := str(q.rows["class_id"].value)
		t.ok(st.showcase != first and st.showcase_class == cls1 and (not is_instance_valid(first) or first.is_queued_for_deletion()),
			"a new class: a new showcase boat (%s), the old one freed" % cls1)
		t.ok(absf(wrapf(st._show_bearing - bearing_before, -PI, PI)) < 0.05
			and cam.global_position.distance_to(eye_before) < 1.0,
			"a class swap keeps the camera where it was: the new boat at true scale beside the old one's place")
		t.ok(q.lineup.is_visible_in_tree() and q.lineup.chosen == cls1 and q.lineup.classes == MenuData.ids(MenuData.classes()),
			"the fleet line-up marks the chosen class")
		var second := st.showcase
		var lv0 := st.showcase_livery
		q.rows["livery"].step_value(1)
		await process_frame
		t.ok(st.showcase == second and st.showcase_livery != lv0 and st.showcase_livery == str(q.rows["livery"].value),
			"a new sail number repaints the same boat: %s" % st.showcase_livery)
		q.next()
		await process_frame
		t.ok(st.showcase == second and st.yard.visible, "the Venue step: the boat stays in the yard")
		m.close_page()
		for i in 5:
			await process_frame
		t.ok(st.showcase == null and st.showcase_class == "" and not st.yard.visible,
			"back on the menu: the boat freed, the yard hidden")
		var p2 := cam.global_position
		var d2 := Vector2(p2.x, p2.z).distance_to(Vector2(st._focus.x, st._focus.z))
		t.ok(d2 > MenuStage.DIST.x * 0.8 and d2 < MenuStage.DIST.y * 1.2, "the drift is back on the fleet at %.0f m" % d2)
		Settings.current().quality = SeaQuality.Tier.H
		m._setting_changed("quality")
		t.ok(sc.sea.quality == SeaQuality.Tier.H, "a quality change reaches the backdrop at once")
		t.ok(m.stage.sun_shadows() and Engine.max_fps == 0, "tier H: sun shadows back, no frame cap")
		Settings.current().quality = SeaQuality.Tier.L
		m._setting_changed("quality")
	m.queue_free()
	await process_frame
	t.ok(Engine.max_fps == Settings.current().fps_limit, "leaving the menu puts the player's frame limit back")
	t.ok(MenuStage.fleet_for(SeaQuality.Tier.M) == MenuStage.FLEET and MenuStage.fleet_for(SeaQuality.Tier.H)
		== MenuStage.FLEET and MenuStage.FLEET_L == 2, "4 boats on M and H, 2 on L")
	t.ok(MenuStage.frame_cap(SeaQuality.Tier.L, 0) == 30 and MenuStage.frame_cap(SeaQuality.Tier.L, 144) == 30
		and MenuStage.frame_cap(SeaQuality.Tier.L, 24) == 24 and MenuStage.frame_cap(SeaQuality.Tier.M, 0) == 0
		and MenuStage.frame_cap(SeaQuality.Tier.H, 90) == 90, "frame cap: 30 on L (or the lower limit), the player's on M and H")
	var f := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	f.change_scenes = false
	f.stage_scene = "res://scenes/no_such_scene.tscn"
	root.add_child(f)
	await process_frame
	t.ok(f.stage == null and f.backdrop.draw_scene, "fallback: the painted backdrop when the scene does not load")
	f.queue_free()
	await process_frame
	Settings.reset_current()


func test_main_menu() -> void:
	t.begin("main menu: the race setup's steps and the free sail")
	Settings.reset_current()
	Settings.current().welcomed = true
	var m := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	m.change_scenes = false
	m.live_backdrop = false
	var asked: Array[String] = []
	m.scene_requested.connect(func(p: String) -> void: asked.append(p))
	root.add_child(m)
	await process_frame
	root.size = Vector2i(1280, 800)
	await process_frame
	await process_frame
	t.ok(root.gui_get_focus_owner() == m.buttons["quick"], "focus starts on Race")
	t.ok(InputMap.action_get_events("ui_accept").any(func(e: InputEvent) -> bool:
		return e is InputEventJoypadButton and e.button_index == JOY_BUTTON_A)
		and InputMap.action_get_events("ui_cancel").any(func(e: InputEvent) -> bool:
		return e is InputEventJoypadButton and e.button_index == JOY_BUTTON_B), "the pad's A accepts and B goes back")
	# menus.md §1: the items in order with their hints, the key line
	var names := []
	for e in MainMenu.ITEMS:
		names.append(m.buttons[e[0]].text)
	t.ok(names == ["CONTINUE", "RACE", "FREE SAIL", "SETTINGS", "QUIT"], "items: %s" % [names])
	# nothing under the items: no hints, no key line (menus.md §1)
	var extra := []
	for c in m._card.get_child(0).get_children():
		if not c is Button:
			extra.append(c.name)
	t.ok(extra.is_empty(), "the menu card holds the items alone (else: %s)" % [extra])
	var q := m.quick
	t.ok(q.steps == SetupPanel.STEPS_RACE and m.free_sail.steps == SetupPanel.STEPS_FREE, "four race steps, three free sail steps")
	t.ok(q.rows["class_id"].choices == MenuData.ids(MenuData.classes()), "race: classes from disk")
	t.ok(q.rows["venue"].choices == MenuData.ids(MenuData.venues()), "race: venues from disk")
	t.ok(q.rows["course"].choices.has("practice_waters/example_wl"), "race: the venue's courses")
	t.ok(q.rows["livery"].choices == MenuData.ids(MenuData.liveries(str(q.rows["class_id"].value)))
		and q.rows["livery"].choices.size() >= 12, "race: the class's boats (sail numbers) from disk")
	t.ok(q.rows["class_id"].is_picker and q.rows["venue"].is_picker and not q.rows["livery"].is_picker,
		"the class and the venue are pickers")
	# keyboard: Enter opens Race at the Boat step, the menu card hidden, the page narrow, the focus on the picker
	var boats: Array = []
	q.boat_changed.connect(func(c: String, l: String) -> void: boats.append([c, l]))
	_key("ui_accept")
	await process_frame
	await process_frame
	t.ok(m.page == "quick" and q.is_visible_in_tree() and q.step_id() == "boat", "Enter opens Race at the Boat step")
	t.ok(not m._card.visible, "the menu card is hidden while the page shows")
	t.ok(root.gui_get_focus_owner() == q.rows["class_id"], "focus on the class picker")
	t.ok(q.narrow_page() and absf(m.page_width() - (SetupPanel.NARROW_W + 56.0)) < 1.0,
		"the Boat step's page is narrow: %d px" % m.page_width())
	t.ok(q.find_child("ClassLine", true, false) == null and q.find_child("VenueLine", true, false) == null,
		"no sentence describing the class or the venue: the names and the numbers say it")
	t.ok(q._fact_values["length"].text == "7.2 m" and q._fact_values["sail_area"].text == "37 m²"
		and q._fact_values["crew"].text == "4" and q._fact_values["kite"].text == "Asymmetric 54 m²",
		"the key numbers: %s %s %s %s" % [q._fact_values["length"].text, q._fact_values["sail_area"].text,
		q._fact_values["crew"].text, q._fact_values["kite"].text])
	t.ok(not q._preview.visible and not q.rows["venue"].visible and not q.rows["fleet_size"].visible,
		"the Boat step shows no venue, course or race rows")
	var cls0 := str(q.rows["class_id"].value)
	_key("ui_right")
	await process_frame
	var cls1 := str(q.rows["class_id"].value)
	t.ok(cls1 != cls0 and cls1 == q.rows["class_id"].choices[(q.rows["class_id"].choices.find(cls0) + 1)
		% q.rows["class_id"].choices.size()], "right cycles the class: %s -> %s" % [cls0, cls1])
	t.ok(boats.size() == 1 and boats[0][0] == cls1, "the showcase boat follows: %s" % [boats])
	t.ok(q.rows["livery"].choices == MenuData.ids(MenuData.liveries(cls1)), "the sail numbers follow the class")
	_key("ui_left")
	await process_frame
	t.ok(str(q.rows["class_id"].value) == cls0, "left cycles back")
	_key("ui_down")
	await process_frame
	t.ok(root.gui_get_focus_owner() == q.rows["livery"], "down: the Sail number row")
	_key("ui_right")
	await process_frame
	t.ok(boats.size() == 3 and boats[2][1] == str(q.rows["livery"].value), "a new sail number repaints the showcase boat")
	_key("ui_down")
	await process_frame
	t.ok(root.gui_get_focus_owner() == q.next_button, "down from the last row: Next")
	_key("ui_left")
	await process_frame
	t.ok(root.gui_get_focus_owner() == q.back_button, "left from Next: Back")
	_key("ui_right")
	await process_frame
	_key("ui_accept")
	await process_frame
	await process_frame
	t.ok(q.step_id() == "venue" and root.gui_get_focus_owner() == q.rows["venue"], "Next: the Venue step, focus on the venue picker")
	t.ok(not q.narrow_page() and m.page_width() > SetupPanel.NARROW_W + 100.0, "the Venue step's page is wide: %d px" % m.page_width())
	var frame0: Rect2 = q.course_map.extent
	t.ok(q._preview.visible and frame0.has_area() and not q.course_map.land.is_empty()
		and is_equal_approx(frame0.size.x, frame0.size.y) and frame0.size.x >= CourseMap.FRAME_MIN,
		"the chart: the course in its surroundings, with the land (%d m across)" % frame0.size.x)
	var framed := true
	for pt in q.course_map.points.values():
		framed = framed and frame0.has_point(pt)
	t.ok(framed and not q.course_map.points.is_empty(), "every mark is inside the chart's frame")
	t.ok(q.rows["course"].visible and q._course_head.is_visible_in_tree(), "the Course row under its heading")
	var ven0 := str(q.rows["venue"].value)
	_key("ui_right")
	await process_frame
	var ven1 := str(q.rows["venue"].value)
	t.ok(ven1 != ven0
		and q.briefing_text() == VenueWeather.text(MenuData.venue_info(ven1), "local", {}, q._timing(
		MenuData.venue_info(ven1))).split("\n", true, 1)[1],
		"right cycles the venue, the briefing follows: %s" % ven1)
	t.ok(q.course_map.extent != frame0 and MenuData.venue_shapes(ven1)["bounds"].intersects(q.course_map.extent),
		"the chart shows the new venue")
	_key("ui_left")
	await process_frame
	t.ok(str(q.rows["venue"].value) == ven0, "left cycles back")
	# Enter on a picker is Next (menus.md §1.1)
	_key("ui_accept")
	await process_frame
	await process_frame
	t.ok(q.step_id() == "race" and root.gui_get_focus_owner() == q.rows["fleet_size"], "Enter on the picker: the Race step, focus on Fleet")
	t.ok(q.course_map.extent == frame0, "the Race step's chart is framed as the Venue step's")
	var fleet := int(q.rows["fleet_size"].value)
	_key("ui_right")
	_key("ui_right")
	await process_frame
	t.ok(int(q.rows["fleet_size"].value) == fleet + 2, "right x2: fleet %d -> %d" % [fleet, q.rows["fleet_size"].value])
	for i in 5:
		_key("ui_down")
		await process_frame
	t.ok(root.gui_get_focus_owner() == q.next_button, "down x5 (AI level, Weather, Time, Sky): Next")
	_key("ui_accept")
	await process_frame
	await process_frame
	t.ok(q.step_id() == "start" and root.gui_get_focus_owner() == q.start_button, "the Start step, focus on Start race")
	var sl := q.summary_lines()
	t.ok(sl.size() == 7 and sl[0] == ["Boat", "Windmark 7 Sportsboat"] and sl[3][0] == "Duration"
		and String(sl[3][1]).begins_with("about ") and sl[4][1] == "%d boats · Easy" % (fleet + 2)
		and sl[5][1] == "Typical" and sl[6] == ["Light", "14:30, fair"], "the summary: %s" % [sl])
	# Esc goes back one step, from the first step to the menu
	_key("ui_cancel")
	await process_frame
	await process_frame
	t.ok(q.step_id() == "race" and root.gui_get_focus_owner() == q.rows["fleet_size"], "Esc: back to the Race step")
	q.go(3)
	await process_frame
	q.rows["class_id"].set_value("wm12", true)
	t.ok(q.rows["livery"].choices == MenuData.ids(MenuData.liveries("wm12")), "the sail number list follows the class")
	q.rows["livery"].set_value("nightjar", true)
	q.rows["ai_level"].set_value("hard", true)
	q.rows["wind_kn"].set_value(15.0, true)
	q.rows["wind_from_deg"].set_value(90.0, true)
	q.start_button.grab_focus()
	await process_frame
	_key("ui_accept")
	await process_frame
	var g := GameSetup.current()
	t.ok(g.mode == "race" and g.class_id == "wm12" and g.venue == "practice_waters", "GameSetup: race, wm12, venue")
	t.ok(g.course == "practice_waters/example_wl" and g.fleet_size == fleet + 2 and g.ai_level == "hard",
		"GameSetup: course, fleet, AI level")
	t.ok(g.livery == "nightjar", "GameSetup: the chosen boat")
	t.near(g.wind_kn, 15.0, 1e-9, "GameSetup: wind speed")
	t.near(g.wind_from_deg, 90.0, 1e-9, "GameSetup: wind direction")
	t.ok(asked == [MainMenu.SAIL_SCENE], "sail scene requested: %s" % [asked])
	var saved := Settings.new()
	saved.load_file(TEST_PATH)
	t.ok(saved.last_setup.get("fleet_size", 0) == fleet + 2, "last setup remembered in the settings file")
	# Esc from the first step closes the page to the menu; the card is back
	q.go(0)
	await process_frame
	_key("ui_cancel")
	await process_frame
	t.ok(m.page == "" and m._card.visible and root.gui_get_focus_owner() == m.buttons["quick"], "Esc from the Boat step: back to the menu")
	# the gamepad: A opens Race, the D-pad cycles the class and reaches Next, A goes on, B goes back
	_pad(JOY_BUTTON_A)
	await process_frame
	await process_frame
	t.ok(m.page == "quick" and q.step_id() == "boat" and root.gui_get_focus_owner() == q.rows["class_id"],
		"A opens Race at the Boat step")
	_pad(JOY_BUTTON_DPAD_RIGHT)
	await process_frame
	t.ok(str(q.rows["class_id"].value) != "wm12", "D-pad right cycles the class: %s" % q.rows["class_id"].value)
	_pad(JOY_BUTTON_DPAD_DOWN)
	_pad(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	t.ok(root.gui_get_focus_owner() == q.next_button, "D-pad down x2: Next")
	_pad(JOY_BUTTON_A)
	await process_frame
	await process_frame
	t.ok(q.step_id() == "venue", "A: the Venue step")
	_pad(JOY_BUTTON_B)
	await process_frame
	await process_frame
	t.ok(q.step_id() == "boat" and root.gui_get_focus_owner() == q.rows["class_id"], "B: back to the Boat step")
	_pad(JOY_BUTTON_B)
	await process_frame
	t.ok(m.page == "" and root.gui_get_focus_owner() == m.buttons["quick"], "B: back to the menu")
	# the step bar: a click on a step done goes back to it
	m.open_page("quick")
	await process_frame
	q.go(2)
	await process_frame
	q.step_buttons[0].pressed.emit()
	await process_frame
	t.ok(q.step_id() == "boat", "the step bar: a click on 1 Boat goes back to it")
	q.step_buttons[3].pressed.emit()
	await process_frame
	t.ok(q.step_id() == "boat", "a step ahead cannot be clicked")
	m.close_page()
	# Free sail: Boat, Venue, Set sail; the weather rows on the last step with the summary; Set sail starts
	m.buttons["free"].pressed.emit()
	await process_frame
	var f := m.free_sail
	t.ok(m.page == "free" and f.step_id() == "boat" and f.narrow_page(), "Free sail opens at the Boat step")
	f.next()
	await process_frame
	t.ok(f.step_id() == "venue" and not f.rows.has("course") and f.course_map.extent.has_area(), "Venue step: the chart, no Course row")
	f.next()
	await process_frame
	t.ok(f.step_id() == "sail" and f.rows["weather"].visible and f.summary.get_parent().visible
		and f.primary() == f.start_button and f.start_button.text == "SET SAIL", "Set sail step: weather rows, the summary, Set sail")
	# menus.md §1.1: free sail lays the venue's first course for the class; the summary names it, the chart draws it
	var fcs := MenuData.courses(str(f.rows["venue"].value), "wm12")
	var c_lines := f.summary_lines().filter(func(l: Array) -> bool: return l[0] == "Course")
	t.ok(not fcs.is_empty() and f.free_course() == fcs[0]["id"], "free sail lays the first course for the class (%s)"
		% f.free_course())
	t.ok(c_lines.size() == 1 and c_lines[0][1] == fcs[0]["name"] and f.summary_lines()[2][0] == "Course",
		"Set sail summary: the Course line after the Venue (%s)" % str(c_lines))
	t.ok(str(f.course_map.course.get("id", "")) == fcs[0]["id"].get_slice("/", 1) and f.course_caption() != "",
		"Set sail chart: the course drawn on the venue (%s)" % f.course_caption())
	f.rows["wind_kn"].set_value(8.0, true)
	f.start_button.pressed.emit()
	t.ok(g.mode == "free" and g.class_id == "wm12" and absf(g.wind_kn - 8.0) < 1e-9,
		"free sail: mode free, the remembered class, its wind")
	t.ok(g.course == fcs[0]["id"], "free sail: the setup carries the course it lays (%s)" % g.course)
	t.ok(asked.size() == 2 and asked[1] == MainMenu.SAIL_SCENE, "sail scene requested again")
	# settings page: a change is saved on close
	m.close_page()
	m.open_page("settings")
	await process_frame
	t.ok(not m._card.visible, "the menu card hides for the settings too")
	m.settings_panel.show_section("advanced")
	m.settings_panel.rows["fps_limit"].set_value(60, true)
	t.ok(Engine.max_fps == 60, "frame rate limit applied at once")
	m.settings_panel.close()
	saved.load_file(TEST_PATH)
	t.ok(saved.fps_limit == 60 and m.page == "" and m._card.visible, "settings saved on close, the card back")
	Engine.max_fps = 0
	# render scale from the settings screen: applied to the viewport at once, saved on close
	m.open_page("settings")
	await process_frame
	m.settings_panel.show_section("graphics")
	t.ok(m.settings_panel.rows.keys() == ["quality", "fullscreen"], "Graphics: Quality and Display alone")
	m.settings_panel.show_section("advanced")
	var adv: Array = m.settings_panel.rows.keys()
	t.ok(adv == ["stick_dead_zone", "keys_toggle", "ui_scale", "palette", "aa", "vsync", "fps_limit", "capture_preset"],
		"Advanced: %s" % [adv])
	# no row for the render scale or the onboard heel follow (menus.md §3): Auto and the default stay
	var offered := []
	for sec in SettingsPanel.SECTIONS:
		m.settings_panel.show_section(sec)
		offered.append_array(m.settings_panel.rows.keys())
	t.ok(not offered.has("render_scale") and not offered.has("heel_follow"), "no render scale or heel follow row")
	m.settings.render_scale = 0.67
	m.settings.heel_follow = 0.2
	m.settings_panel.show_section("advanced")
	m.settings_panel.reset_shown()
	m.settings_panel.show_section("cameras")
	m.settings_panel.reset_shown()
	t.ok(m.settings.render_scale == Settings.device_defaults().render_scale
		and m.settings.heel_follow == Settings.new().heel_follow, "Reset section still puts the two back")
	var pal: MenuRow
	m.settings_panel.show_section("advanced")
	pal = m.settings_panel.rows["palette"]
	t.ok(pal._name.text == "Colour-blind mode" and pal.names[0] == "Off", "the palette row: Colour-blind mode, Off first")
	m.settings_panel.close()
	# every section builds its rows, the bindings are shown
	for sec in SettingsPanel.SECTIONS:
		m.settings_panel.show_section(sec)
		t.ok(m.settings_panel.rows.size() + m.settings_panel.binding_rows.size() > 0, "section %s has rows" % sec)
	m.settings_panel.show_section("controls")
	t.ok(SettingsPanel.binding_text("let_fly").contains("Space") and SettingsPanel.binding_text("let_fly").contains("A"),
		"bindings shown: let fly = %s" % SettingsPanel.binding_text("let_fly"))
	# Steam Deck and the portrait capture window: every page and every step inside 1280 x 800 and 1080 x 1920 at
	# 80 %, 100 % and 130 %: the page, Back, the primary action, the step bar; the menu card when no page shows
	for scr in [Vector2i(1280, 800), Vector2i(1080, 1920)]:
		root.size = scr
		for sc in [0.8, 1.0, 1.3]:
			m.settings.ui_scale = sc
			m.settings.apply_display(root)
			await process_frame
			await process_frame
			var vis := root.get_visible_rect().grow(1)
			t.ok(vis.encloses(m._card.get_global_rect()) and vis.encloses(m.buttons["quit"].get_global_rect()),
				"the menu card within %s at %d %%: %s" % [scr, roundi(sc * 100), m._card.get_global_rect()])
			for p in ["quick", "free", "settings"]:
				m.open_page(p)
				await process_frame
				await process_frame
				var sp: SetupPanel = m.quick if p == "quick" else m.free_sail if p == "free" else null
				var n_steps := sp.steps.size() if sp != null else 1
				for i in n_steps:
					if sp != null:
						sp.go(i)
						await process_frame
						await process_frame
					var need: Array = [m._panel]
					if sp != null:
						need.append_array([sp.back_button, sp.primary(), sp.step_buttons[i], sp.first_row()])
					else:
						need.append(m.settings_panel.get_child(-1))
					var inside := true
					for c in need:
						inside = inside and vis.encloses((c as Control).get_global_rect())
					if not inside:
						print("  vis %s: %s" % [vis, need.map(func(c: Control) -> Rect2: return c.get_global_rect())])
					t.ok(inside, "%s%s within %s at %d %%" % [p, " step " + sp.step_id() if sp else "", scr, roundi(sc * 100)])
				m.close_page()
			# the logo inside the window, clear of the menu (menus.md §1.2)
			await process_frame
			var mark := m.find_child("Wordmark", true, false) as Wordmark
			var mr := mark.get_global_rect()
			var menu_r := (m.find_child("Menu", true, false) as Control).get_global_rect()
			print("  logo %s at %d %%: %s, WINDMARK %d px" % [scr, roundi(sc * 100), mr.size, mark.title_px])
			t.ok(root.get_visible_rect().grow(1).encloses(mr) and not mr.intersects(menu_r),
				"logo within %s at %d %%, clear of the menu: %s, WINDMARK %d px" % [scr, roundi(sc * 100), mr,
				mark.title_px])
	m.settings.ui_scale = 1.0
	root.content_scale_factor = 1.0
	m.queue_free()
	await process_frame
	Settings.reset_current()


## A gamepad button press and release.
func _pad(button: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	root.push_input(e)
	var r := InputEventJoypadButton.new()
	r.button_index = button
	r.pressed = false
	root.push_input(r)


## menus.md §1.1, §1.1.1: the course map from the course file, the venue chart with the land, the keys on the Race
## step, the layout of every step at the Deck's size and in portrait.
func test_race_card() -> void:
	t.begin("race setup: the race card, the chart and the layout")
	Settings.reset_current()
	Settings.current().welcomed = true
	var c := MenuData.course_file("practice_waters/example_wl")
	t.ok(c.get("id", "") == "example_wl", "course file read")
	var p := CourseMap.resolve(c, 0.0)
	t.ok(p["rc"].distance_to(Vector2(125, -300)) < 0.01 and p["pin"].distance_to(Vector2(-125, -300)) < 0.01,
		"start ends square to a north wind: rc %s, pin %s" % [p["rc"], p["pin"]])
	t.ok(p["w"].distance_to(Vector2(0, 400)) < 0.01, "windward mark 700 m upwind of the line: %s" % p["w"])
	var e := CourseMap.resolve(c, PI * 0.5)
	t.ok(e["w"].distance_to(Vector2(700, -300)) < 0.01, "wind from the east: windward mark to the east %s" % e["w"])
	t.ok(CourseMap.laps_legs(c) == Vector2i(2, 6), "2 laps, 6 legs")
	t.ok(CourseMap.rounding_ids(c).has("w") and CourseMap.rounding_ids(c).has("g1")
		and not CourseMap.rounding_ids(c).has("rc"), "rounding marks: the sequence's marks and gates")
	# the venue chart (menus.md §1.1.1): the venue's bounds and land, a scale bar, the marks at their place
	var shapes := MenuData.venue_shapes("practice_waters")
	t.ok(shapes["bounds"] == Rect2(-2000, -2000, 4000, 5400) and shapes["land"].size() == 1,
		"Practice Waters: bounds %s, %d land polygon" % [shapes["bounds"], shapes["land"].size()])
	for v in MenuData.ids(MenuData.venues()):
		var sh := MenuData.venue_shapes(v)
		t.ok(sh["bounds"].has_area(), "%s has bounds for the chart" % v)
	var cm := CourseMap.new()
	cm.size = Vector2(400, 400)
	cm.show_course(c, 0.0, 12.0, true, shapes["land"], shapes["bounds"])
	var k := cm.scale_px()
	t.near(k * 5400.0, 400.0 - 16.0, 0.5, "the chart fits the venue's taller side: %.4f px per m" % k)
	t.ok(cm.scale_length(k) == 1000.0 and CourseMap.scale_text(1000.0) == "1 km", "scale bar 1 km on a 400 px chart")
	t.ok(cm.land_px().size() == 1 and cm.land_px()[0].size() == 12, "the island in px")
	var fit := cm._fit()
	var w_px: Vector2 = fit.call(p["w"])
	t.ok(w_px.x > 180.0 and w_px.x < 220.0 and w_px.y > 200.0, "the windward mark on the chart where the racing is: %s" % w_px)
	cm.show_course(c, 0.0, 12.0, true, shapes["land"], Rect2())
	t.ok(cm.scale_length(cm.scale_px()) == 0.0 and not cm.extent.has_area(), "the course map has no scale bar")
	cm.free()
	var m := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	m.change_scenes = false
	m.live_backdrop = false
	root.add_child(m)
	root.size = Vector2i(1280, 800)
	await process_frame
	m.open_page("quick")
	await process_frame
	await process_frame
	var q := m.quick
	q.go(2)
	await process_frame
	t.ok(q.course_map != null and q.course_map.points.has("w"), "the course map shows the chosen course")
	q.rows["weather"].set_value("custom", true)
	q.rows["wind_from_deg"].set_value(90.0, true)
	q.rows["wind_kn"].set_value(18.0, true)
	t.ok(absf(q.course_map.wind_from_deg - 90.0) < 1e-6 and absf(q.course_map.wind_kn - 18.0) < 1e-6
		and q.course_map.points["w"].x > 600.0, "the map follows the wind rows")
	q.rows["fleet_size"].set_value(12.0, true)
	q.rows["ai_level"].set_value("hard", true)
	# the course's name says "2 laps": the caption gives the legs alone (menus.md §1.1.1)
	t.ok(q.course_map.caption == "6 legs", "course caption: %s" % q.course_map.caption)
	var island := SetupPanel.caption_for({"name": "Round the island", "sequence": [{}, "lap", {}]})
	t.ok(island == "2 laps, 3 legs", "caption: a name without its laps keeps them: %s" % island)
	var no_dup := true
	var seen := {}
	for v in MenuData.venues():
		for cl in MenuData.classes():
			for cs in MenuData.courses(str(v["id"]), str(cl["id"])):
				seen[str(cs["id"])] = true
	t.ok(seen.size() >= 6, "captions: %d courses on disk" % seen.size())
	for cid in seen:
		var cdoc := MenuData.course_file(str(cid))
		var lap_word := "%d lap" % CourseMap.laps_legs(cdoc).x
		var cap := SetupPanel.caption_for(cdoc)
		if str(cdoc.get("name", "")).to_lower().contains(lap_word) and cap.contains(lap_word):
			no_dup = false
			print("  caption repeats the name: %s / %s" % [cdoc.get("name"), cap])
	t.ok(no_dup, "no course name and caption both say the laps")
	# keyboard: down from the last row is Next, up from Next the last row (Sky, after the weather rows)
	t.ok(q.last_row() == q.rows["light_conditions"], "Custom: the last row is Sky")
	q.rows["light_conditions"].grab_focus()
	await process_frame
	_key("ui_down")
	await process_frame
	t.ok(root.gui_get_focus_owner() == q.next_button, "down from the last row: Next")
	_key("ui_up")
	await process_frame
	t.ok(root.gui_get_focus_owner() == q.rows["light_conditions"], "up from Next: the last row")
	q.rows["weather"].set_value("local", true)
	t.ok(q.last_row() == q.rows["light_conditions"] and not q.rows["wind_kn"].visible, "Local: the Custom rows hidden")
	q.rows["weather"].grab_focus()
	await process_frame
	_key("ui_down")
	await process_frame
	t.ok(root.gui_get_focus_owner() == q.rows["light_time"], "Local: down from Weather is Time")
	_key("ui_down")
	await process_frame
	_key("ui_down")
	await process_frame
	t.ok(root.gui_get_focus_owner() == q.next_button, "Local: down from Sky is Next")
	_key("ui_up")
	await process_frame
	t.ok(root.gui_get_focus_owner() == q.rows["light_conditions"], "Local: up from Next is Sky")
	q.rows["fleet_size"].grab_focus()
	await process_frame
	_key("ui_up")
	await process_frame
	t.ok(root.gui_get_focus_owner() == q.rows["fleet_size"], "up from the first row stays")
	# no course for the boat: Next stops on the Venue step with the reason, Start is disabled
	q.go(1)
	q.rows["course"].set_choices([], [])
	q.rows["course"].set_value("", false)
	q.start_button.disabled = true
	q.next_button.disabled = true
	q._note.text = "This venue has no course for this boat yet."
	t.ok(not q.can_start() and q.next_button.disabled and q._note.text.begins_with("This venue has no course"),
		"no course: Next and Start blocked with the reason")
	q._refresh_courses()
	t.ok(q.can_start() and not q.next_button.disabled and q._note.text == "", "a course again: unblocked")
	# the layout of every step: the right column beside the rows when there is room, under them when not; the
	# primary action always on screen; the chart and the briefing on screen on the wide steps
	for c2 in [[Vector2i(1280, 800), 0.8], [Vector2i(1280, 800), 1.0], [Vector2i(1280, 800), 1.3],
			[Vector2i(1080, 1920), 0.8], [Vector2i(1080, 1920), 1.0], [Vector2i(1080, 1920), 1.3]]:
		root.size = c2[0]
		m.settings.ui_scale = c2[1]
		m.settings.apply_display(root)
		for i in q.steps.size():
			q.go(i)
			await process_frame
			await process_frame
			var vis := root.get_visible_rect().grow(1)
			var wide: bool = q.size.x >= SetupPanel.TWO_COLUMNS_MIN
			print("  %s %s at %d %%: page %d px, %s" % [q.step_id(), c2[0], roundi(c2[1] * 100), q.size.x,
				"two columns" if wide else "one column"])
			t.ok(q.body.vertical != wide, "%s %s at %d %%: %s (page %d px)" % [q.step_id(), c2[0], roundi(c2[1] * 100),
				"preview beside the rows" if wide else "preview under the rows", q.size.x])
			t.ok(vis.encloses(q.primary().get_global_rect()) and vis.encloses(q.back_button.get_global_rect()),
				"%s: Back and the primary action on screen" % q.step_id())
			if q.step_id() == "boat":
				t.ok(q.narrow_page() and not q._preview.visible, "the Boat step: no preview column")
				t.ok(vis.encloses(q.facts.get_global_rect()) and vis.encloses(q.rows["livery"].get_global_rect()),
					"the key numbers and the Sail number on screen")
			elif c2[0] == Vector2i(1280, 800) and c2[1] <= 1.0:
				t.ok(wide, "the logo leaves the %s step two columns at %d %%" % [q.step_id(), roundi(c2[1] * 100)])
			if wide and q.step_id() != "boat":
				t.ok(vis.encloses(q.course_map.get_global_rect()), "the map on screen")
				t.ok(vis.encloses(q.briefing.get_global_rect()), "the briefing on screen")
			# the last row and the primary action reachable by the keyboard at this size
			if q.last_row() != null:
				q.last_row().grab_focus()
				await process_frame
				_key("ui_down")
				await process_frame
				t.ok(root.gui_get_focus_owner() == q.primary(), "down to the primary action")
	m.settings.ui_scale = 1.0
	m.settings.apply_display(root)
	root.size = Vector2i(1280, 800)
	m.queue_free()
	await process_frame
	Settings.reset_current()


## menus.md §1.1 (WM-251, WM-255, WM-258): every class and venue name shows whole on its picker at 1280 x 800 at every
## UI scale (shrunk to fit, never trimmed); every class has a one-line character; no Start summary value wraps for
## any class and venue at 1280 x 800; the Venue step's course line reads from the left.
func test_names_fit() -> void:
	t.begin("setup: names whole on the pickers, the character line, the summary on one line")
	Settings.reset_current()
	Settings.current().welcomed = true
	root.size = Vector2i(1280, 800)
	var m := _menu()
	await process_frame
	m.open_page("quick")
	await process_frame
	await process_frame
	var q: SetupPanel = m.quick
	var classes := MenuData.ids(MenuData.classes())
	var venues := MenuData.ids(MenuData.venues())
	for sc in [0.8, 0.9, 1.0, 1.1, 1.2, 1.3]:
		m.settings.ui_scale = sc
		m.settings.apply_display(root)
		root.size = Vector2i(1280, 800)
		q.go(0)
		await process_frame
		await process_frame
		var cut := []
		var smallest := MenuTheme.ITEM_SIZE
		for id in classes:
			q.rows["class_id"].set_value(id, true)
			await process_frame
			var r: MenuRow = q.rows["class_id"]
			smallest = mini(smallest, r.value_font_size())
			if r.value_trimmed():
				cut.append(id)
		t.ok(cut.is_empty(), "every class name whole on the Boat step at %d %% (smallest %d px)%s" % [roundi(sc * 100),
			smallest, "" if cut.is_empty() else ", cut: %s" % [cut]])
		q.go(1)
		await process_frame
		await process_frame
		cut = []
		smallest = MenuTheme.ITEM_SIZE
		for id in venues:
			q.rows["venue"].set_value(id, true)
			await process_frame
			var r: MenuRow = q.rows["venue"]
			smallest = mini(smallest, r.value_font_size())
			if r.value_trimmed():
				cut.append(id)
		t.ok(cut.is_empty(), "every venue name whole on the Venue step at %d %% (smallest %d px)%s" % [roundi(sc * 100),
			smallest, "" if cut.is_empty() else ", cut: %s" % [cut]])
	# PRACTICE WATERS at 100 %: shrunk, not trimmed (the beta sweep's PRACTICE WATE...)
	m.settings.ui_scale = 1.0
	m.settings.apply_display(root)
	root.size = Vector2i(1280, 800)
	q.go(1)
	q.rows["venue"].set_value("practice_waters", true)
	await process_frame
	await process_frame
	var pw: MenuRow = q.rows["venue"]
	t.ok(not pw.value_trimmed() and pw.value_font_size() >= MenuRow.PICKER_MIN_SIZE,
		"Practice Waters whole at %d px" % pw.value_font_size())
	# the course line under its heading reads from the left (menus.md §1.1)
	var cr: MenuRow = q.rows["course"]
	t.ok(cr.left_value and cr._value.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT and not cr._name.visible,
		"the course line left-aligned, no name")
	var x0 := cr._value.global_position.x
	cr.grab_focus()
	await process_frame
	t.ok(absf(cr._value.global_position.x - x0) < 0.5 and not cr._value.text.begins_with("‹"),
		"the course line does not move as the focus comes")
	# the character line (WM-255): one per class, plain, one line on the narrow Boat step; wm7 the one to start with
	q.go(0)
	await process_frame
	for id in classes:
		q.rows["class_id"].set_value(id, true)
		await process_frame
		await process_frame
		var txt := q.character.text
		t.ok(txt != "" and not txt.contains("—") and q.character.get_line_count() == 1 and q.character.visible,
			"%s: %s" % [id, txt])
	q.rows["class_id"].set_value("wm7", true)
	t.ok(q.character.text.contains("start with"), "wm7 is the boat to start with")
	q.go(1)
	await process_frame
	t.ok(not q.character.get_parent().visible, "the character line on the Boat step only")
	# the Start summary (WM-258): no value wraps, for every class on every venue
	var wrapped := []
	for v in venues:
		q.rows["venue"].set_value(v, true)
		for id in classes:
			q.rows["class_id"].set_value(id, true)
			q.go(3)
			await process_frame
			await process_frame
			var kids := q.summary.get_children()
			for i in range(1, kids.size(), 2):
				var l := kids[i] as Label
				if l.get_line_count() > 1:
					wrapped.append("%s/%s %s (%d px of %d)" % [v, id, l.text, l.get_theme_font("font").get_string_size(l.text,
						HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x, l.size.x])
	t.ok(wrapped.is_empty(), "no summary value wraps at 1280 x 800%s" % ("" if wrapped.is_empty() else ": %s" % [wrapped]))
	# Custom: the picks on their own lines, with the rows' names and the 8-point compass
	q.rows["weather"].set_value("custom", true)
	q.rows["wind_from_deg"].set_value(200.0, true)
	q.refresh_summary()
	var sl := q.summary_lines()
	var labels := sl.map(func(l: Array) -> String: return l[0])
	t.ok(labels.has("Wind") and labels.has("Shifts") and labels.has("Gusts")
		and sl[labels.find("Weather")][1] == "Custom" and String(sl[labels.find("Wind")][1]).ends_with("from the S"),
		"Custom summary: %s" % [sl])
	m.queue_free()
	await process_frame
	Settings.reset_current()


## menus.md §1.1 Duration (WM-256): the estimate against the core's AI fleet (windmark_race_trace ai --course, 8 boats,
## the winner's minutes): within 20 % on a scaled course in a breeze and in light air and on the fixed island course.
func test_race_estimate() -> void:
	t.begin("setup: the race duration estimate")
	# [course, class, kn, the winner's minutes in the core]
	for e in [["practice_waters/example_wl", "wm7", 12.0, 10.0], ["practice_waters/example_wl", "wm21", 6.0, 13.4],
			["garda/garda_wl", "wm9", 6.0, 16.0], ["solent/cowes_wl", "wm16", 16.0, 16.0],
			["practice_waters/island_port", "wm10", 6.0, 45.1], ["practice_waters/island_port", "wm12", 20.0, 23.3],
			["fremantle/gage_roads_wl", "wmc", 20.0, 17.8]]:
		var c := MenuData.course_file(e[0])
		var est := RaceEstimate.seconds(c, e[1], float(e[2]) * RaceEstimate.KNOT, 0.0) / 60.0
		t.ok(absf(est / float(e[3]) - 1.0) <= 0.2, "%s %s at %d kn: about %.1f min, the core %.1f" % [e[0], e[1],
			int(e[2]), est, e[3]])
	var c2 := MenuData.course_file("practice_waters/island_port")
	t.ok(RaceEstimate.text(c2, "wm10", 6.0, 20.0, 0.0).begins_with("about ")
		and RaceEstimate.text(c2, "wm10", 6.0, 20.0, 0.0).contains(" to "), "a wide wind range: a range of minutes, %s"
		% RaceEstimate.text(c2, "wm10", 6.0, 20.0, 0.0))
	t.ok(RaceEstimate.text(MenuData.course_file("practice_waters/example_wl"), "wm7", 12.0, 12.0, 0.0) == "about 11 min",
		"one wind: one number, %s" % RaceEstimate.text(MenuData.course_file("practice_waters/example_wl"), "wm7", 12.0,
		12.0, 0.0))
	t.ok(RaceEstimate.text({}, "wm7", 12.0, 12.0, 0.0) == "", "no course: no line")


## menus.md §1 (WM-254): the developer tools only in a debug build or with --dev: the Capture preset row and the
## dev version stamp.
func test_dev_tools() -> void:
	t.begin("developer tools: debug builds and --dev only")
	var stamped := FileAccess.file_exists(BuildInfo.STAMP)
	BuildInfo.dev_override = false
	var rel := BuildInfo.text()
	t.ok(not rel.contains("dev") and rel.begins_with("v"), "a release build: no dev in the version (%s)" % rel)
	var sp := SettingsPanel.new()
	root.add_child(sp)
	sp.build(Settings.new())
	sp.show_section("advanced", false, true)
	t.ok(not sp.rows.has("capture_preset") and sp.rows.has("fps_limit"), "a release build: no Capture preset row")
	BuildInfo.dev_override = true
	sp.show_section("advanced", false, true)
	t.ok(sp.rows.has("capture_preset"), "the developer tools on: the Capture preset row")
	t.ok(stamped or BuildInfo.text().ends_with("dev"), "the developer tools on: dev when unstamped (%s)" % BuildInfo.text())
	BuildInfo.dev_override = null
	t.ok(BuildInfo.dev_tools() == (OS.is_debug_build() or OS.get_cmdline_user_args().has("--dev")),
		"follows the build otherwise")
	sp.queue_free()


const TIDAL := "res://tests/fixtures/tidal_test.venue.json"


## A venue file's weather info (VenueWeather.info), {} when it does not read.
func _vi(path: String) -> Dictionary:
	var v: Variant = BoatClassData._read_json(ProjectSettings.globalize_path(path) if path.begins_with("res://")
		else path)
	return VenueWeather.info(v) if v is Dictionary else {}


## A venue doc with these conditions (SI), for the threshold checks.
func _cond(c: Dictionary, extra := {}) -> Dictionary:
	var d := {"id": "t", "name": "Test", "fetch": 10000.0, "conditions": c}
	d.merge(extra, true)
	return VenueWeather.info(d)


## menus.md §1.3: the briefing's lines, number formats and thresholds; the spec's examples; Random shows nothing
## but the Unknown line; the Tip in Local only; the Today line of menus.md §5.
func test_briefing() -> void:
	t.begin("venue briefing: lines, thresholds, modes")
	var KN := VenueWeather.KNOT
	var tm := {"t_gun": 330.0, "t_race": 900.0}
	# Practice Waters, Local
	var pw := MenuData.venue_info("practice_waters")
	t.ok(pw.get("has_conditions", false) and VenueWeather.modes(pw) == ["local", "random", "custom"],
		"Practice Waters: conditions, three weather modes")
	var txt := VenueWeather.text(pw, "local", {}, tm)
	print("  Practice Waters (Local):\n    " + txt.replace("\n", "\n    ").replace("\t", "  "))
	t.ok(txt == "PRACTICE WATERS\nWind\t10-14 kn from the N\nShifts\tStable: small, slow (3°)\n"
		+ "Gusts\tLight: to +15 %, frequent\nCurrent\tLight, 0.3 kn, sets E\nSea\tChop\nTip\t" + str(pw["tip"]),
		"Practice Waters briefing (Local)")
	t.ok(str(pw["tip"]).length() <= 80 and not str(pw["tip"]).contains("—"), "the tip: at most 80 characters, no em dash")
	# Random: only the Unknown line, nothing about the conditions
	var rnd := VenueWeather.lines(pw, "random", {}, tm)
	t.ok(rnd.size() == 1 and rnd[0][0] == "Weather" and rnd[0][1] == "Unknown: read it on the water",
		"Random: only `Weather  Unknown: read it on the water`")
	t.ok(not VenueWeather.text(pw, "random", {}, tm).contains(" kn"), "Random: no numbers at all")
	# Custom: the picks, the venue's current and sea, no Tip
	var cus := VenueWeather.text(pw, "custom", {"kn": 18.0, "from_deg": 90.0, "shift": "unstable", "gusts": "gusty"}, tm)
	t.ok(cus == "PRACTICE WATERS\nWind\t18 kn from the E\nShifts\tUnstable: very large, fast (25°)\n"
		+ "Gusts\tVery strong: to +45 %, frequent\nCurrent\tLight, 0.3 kn, sets E\nSea\tModerate", "Custom briefing: %s"
		% cus.replace("\n", " / "))
	t.ok(not cus.contains("Tip"), "Custom: no Tip")
	var none := VenueWeather.text(pw, "custom", {"kn": 4.0, "from_deg": 0.0, "shift": "steady", "gusts": "none"}, tm)
	t.ok(none.contains("Shifts\tSteady\n") and none.contains("Gusts\tNone") and none.contains("Sea\tFlat"),
		"Custom steady, no gusts, 4 kn: %s" % none.replace("\n", " / "))
	var cd := VenueWeather.custom_defaults(pw)
	t.ok(cd == {"kn": 12.0, "from_deg": 0.0, "shift": "stable", "gusts": "light"}, "Custom defaults: %s" % [cd])
	# the tide and trend fixture
	var td := _vi(TIDAL)
	var ttm := tm.duplicate()
	ttm["tide_factor"] = 0.6  # a race drawn at the flood's peak
	var tt := VenueWeather.text(td, "local", {}, ttm)
	print("  Tidal fixture (Local):\n    " + tt.replace("\n", "\n    ").replace("\t", "  "))
	t.ok(tt == "TIDAL TEST · Strong tide\nWind\t10-16 kn from the SW\nShifts\tStable: small, slow (4°), backs 7°\n"
		+ "Gusts\tLight: to +15 %, frequent\nCurrent\tStrong, 1.5 kn, flooding (sets E)\n"
		+ "Sea\tFlat to chop, swell 0.4 m from the SW\nTip\tThe stream runs hardest mid-channel; cheat it along the shore.",
		"tide and trend fixture briefing")
	var short := VenueWeather.lines(td, "local", {}, VenueWeather.timing(MenuData.course_file("practice_waters/example_wl")))
	t.ok(short[1][1] == "Stable: small, slow (4°), backs 5°", "the trend over the course's own timing: %s" % short[1][1])
	# the spec's examples (venues.md §2) from their sketched conditions
	var solent := _cond({"wind": {"speed": [10 * KN, 16 * KN], "from": deg_to_rad(225)},
		"shift": {"amplitude": deg_to_rad(4.0), "hold_max": 120}, "puffs": {"preset": "light"},
		"tide": {"scale": 0.6, "period": 44712}},
		{"fetch": 8000.0, "current_field": {"ref_speed": 1.29, "ref_to": deg_to_rad(75.0)}})
	var stm := tm.duplicate()
	stm["tide_factor"] = 0.6
	var sl := VenueWeather.lines(solent, "local", {}, stm)
	t.ok(sl.map(func(l: Array) -> String: return l[1]) == ["10-16 kn from the SW", "Stable: small, slow (4°)",
		"Light: to +15 %, frequent", "Strong, 1.5 kn, flooding (sets E)", "Flat to chop"], "Solent example: %s" % [sl])
	# the spec's other Solent races (venues.md §2): a moderate ebb and slack
	for c in [[-0.45, "Moderate, 1.1 kn, ebbing (sets W)"], [0.05, "Slack, turning"], [-0.1, "Slack, turning"],
			[0.15, "Light, 0.4 kn, flooding (sets E)"]]:
		stm["tide_factor"] = c[0]
		var cl: String = VenueWeather.lines(solent, "local", {}, stm)[3][1]
		t.ok(cl == c[1], "Solent tide factor %+.2f: %s" % [c[0], cl])
	# without the race's tide (no seed known) the line names no state
	t.ok(VenueWeather.lines(solent, "local", {}, tm)[3][1] == "Strong, 1.5 kn", "tide state unknown: strength only")
	var fre := _cond({"wind": {"speed": [16 * KN, 24 * KN], "from": deg_to_rad(230)},
		"shift": {"amplitude": deg_to_rad(5.0), "hold_max": 90, "trend_rate": deg_to_rad(-0.5) / 60.0,
		"trend_max": deg_to_rad(15.0)}, "puffs": {"preset": "standard"},
		"sea": {"swells": [{"hs": 0.8, "tp": 12.0, "from": deg_to_rad(240)}]}}, {"fetch": 30000.0})
	var fl := VenueWeather.lines(fre, "local", {}, tm)
	t.ok(fl.map(func(l: Array) -> String: return l[1]) == ["16-24 kn from the SW",
		"Stable: small, regular (5°), backs 8°", "Moderate: to +25 %, frequent", "None",
		"Moderate to rough, swell 0.8 m from the SW"], "Fremantle example: %s" % [fl])
	var tri := _cond({"wind": {"speed": [16 * KN, 24 * KN], "from": deg_to_rad(65)},
		"shift": {"amplitude": deg_to_rad(22.0), "hold_max": 45}, "puffs": {"preset": "gusty"},
		"current": {"speed": 0.3 * KN, "to": deg_to_rad(225)}}, {"fetch": 3000.0})
	var tl := VenueWeather.lines(tri, "local", {}, tm)
	t.ok(tl.map(func(l: Array) -> String: return l[1]) == ["16-24 kn from the NE", "Unstable: very large, fast (22°)",
		"Very strong: to +45 %, frequent", "Light, 0.3 kn, sets SW", "Flat to chop"], "Trieste example: %s" % [tl])
	# shift thresholds: word and size by A, pace by H
	for c in [[1.4, 120, "Steady"], [1.5, 120, "Stable: small, slow (2°)"], [5.4, 100, "Stable: small, slow (5°)"],
			[5.5, 99, "Oscillating: medium, regular (6°)"], [11.4, 55, "Oscillating: medium, regular (11°)"],
			[11.5, 54, "Shifty: large, fast (12°)"], [19.9, 60, "Shifty: large, regular (20°)"],
			[20.0, 45, "Unstable: very large, fast (20°)"]]:
		var s := VenueWeather.shifts_text(deg_to_rad(c[0]), c[1], 0.0)
		t.ok(s == c[2], "shifts A %.1f°, H %d s: %s" % [c[0], c[1], s])
	t.ok(VenueWeather.shifts_text(deg_to_rad(3.0), 120, 2.4) == "Stable: small, slow (3°)", "a trend under 3° not shown")
	t.ok(VenueWeather.shifts_text(deg_to_rad(3.0), 120, 3.0) == "Stable: small, slow (3°), veers 3°", "veers 3°")
	t.ok(VenueWeather.shifts_text(0.0, 0, -6.0) == "Steady, backs 6°", "steady with a back")
	# gust thresholds by g = min(cap_up, strength_max), spread by cover
	for c in [[0.17, "Light"], [0.18, "Moderate"], [0.279, "Moderate"], [0.28, "Strong"], [0.399, "Strong"],
			[0.40, "Very strong"]]:
		var p := VenueWeather.puff_preset("standard")
		p["puff_cap_up"] = c[0]
		p["puff_strength_max"] = 0.9
		t.ok(VenueWeather.gusts_text(p).begins_with(c[1] + ":"), "gusts g %.3f: %s" % [c[0], VenueWeather.gusts_text(p)])
	var sp := VenueWeather.puff_preset("standard")
	sp["puff_count"] = 2
	t.ok(VenueWeather.gusts_text(sp).ends_with("scattered"), "few puffs: scattered")
	sp["puff_count"] = 8
	t.ok(VenueWeather.gusts_text(sp).ends_with("everywhere"), "many puffs: everywhere")
	t.ok(VenueWeather.gusts_text(VenueWeather.puff_preset("none")) == "None", "puffs off: None")
	# current thresholds and the tide's turn
	for c in [[0.19, "None"], [0.2, "Light, 0.2 kn, sets N"], [0.59, "Light, 0.6 kn, sets N"],
			[0.6, "Moderate, 0.6 kn, sets N"], [1.2, "Strong, 1.2 kn, sets N"], [2.0, "Very strong, 2.0 kn, sets N"]]:
		var x := {"current": c[0] * KN, "uniform": c[0] * KN, "uniform_to": 0.0, "tide": {}}
		t.ok(VenueWeather.current_text(x) == c[1], "current %.2f kn: %s" % [c[0], VenueWeather.current_text(x)])
	# the tide near slack: the stream under 0.3 kn; with a uniform current the uniform line
	for c in [[0.29, 0.0, "Slack, turning"], [0.31, 0.0, "Light, 0.3 kn, ebbing (sets S)"],
			[0.29, 0.3, "Light, 0.6 kn, sets N"]]:
		var x := {"current": (c[0] + c[1]) * KN, "uniform": c[1] * KN, "uniform_to": 0.0, "tide": {"scale": 1.0},
			"tide_factor": -0.5, "tide_stream": c[0] * KN, "ref_to": 0.0}
		t.ok(VenueWeather.current_text(x) == c[2], "tide %.2f kn, uniform %.1f kn: %s" % [c[0], c[1],
			VenueWeather.current_text(x)])
	# sea words
	for c in [[0.24, "Flat"], [0.25, "Chop"], [0.5, "Moderate"], [1.0, "Rough"]]:
		t.ok(VenueWeather._sea_word(c[0]) == c[1].to_lower(), "sea %.2f m: %s" % [c[0], c[1]])
	# the Today line after a Random race (menus.md §5)
	var today := VenueWeather.today({"wind_speed": 18 * KN, "wind_from": deg_to_rad(225), "shift_amplitude":
		deg_to_rad(15.0), "puffs": true, "puff": {"cap_up": 0.45, "puff_strength_max": 0.7}})
	t.ok(today == "Today: 18 kn from the SW · Shifty wind · Very strong gusts", "Today line: %s" % today)
	t.ok(VenueWeather.today({"wind_speed": 8 * KN, "wind_from": 0.0, "shift_amplitude": 0.0, "puffs": false})
		== "Today: 8 kn from the N · Steady wind · No gusts", "Today line without gusts")
	# no em dashes in any fixed text
	var dash := false
	for k in Strings.EN:
		dash = dash or str(Strings.EN[k]).contains("—")
	t.ok(not dash, "no em dashes in the string table")


## menus.md §1, §1.1, §1.3: the Weather row and its modes on the race card, the Custom rows, the briefing following
## the rows for every venue on disk, a venue without conditions (Custom only), GameSetup and the results' Today line.
func test_weather_card() -> void:
	t.begin("quick race: weather row and briefing")
	Settings.reset_current()
	Settings.current().welcomed = true
	var m := _menu()
	root.size = Vector2i(1280, 800)
	await process_frame
	m.open_page("quick")
	await process_frame
	await process_frame
	var q := m.quick
	q.go(2)  # the Race step holds the weather rows (menus.md §1.1)
	q.rows["venue"].set_value("practice_waters", true)
	t.ok(q.rows["weather"].choices == ["local", "random", "custom"] and q.rows["weather"].value == "local",
		"Weather row: Local, Random, Custom; Local by default")
	t.ok(q.rows["weather"].names == ["Typical", "Surprise", "Custom"], "mode names: %s" % [q.rows["weather"].names])
	for k in SetupPanel.CUSTOM_ROWS:
		t.ok(not q.rows[k].visible, "Local: %s hidden" % k)
	t.ok(q.briefing_grid.get_child_count() == 12, "Local: six lines, the Tip last, no header (%d cells)"
		% q.briefing_grid.get_child_count())
	var bst := q.briefing.get_theme_stylebox("panel") as StyleBoxFlat
	t.ok(bst.bg_color.a == 0.0 and (q.briefing_grid.get_child(1) as Label).get_theme_color("font_color") == MenuTheme.NAVY,
		"the briefing is plain navy text on the cloth, no box")
	t.ok(q.briefing_text().begins_with("Wind\t") and not q.briefing_text().contains("Light\t"),
		"Local: starts at the Wind line, no Light line (the rows show the light)")
	t.ok(q.briefing_text().contains("Tip\t"), "Local: the Tip")
	t.ok(q.preview_order() == ["CourseMap", "Briefing"], "the chart over the briefing")
	t.ok(q.course_map.wind_shown and absf(q.course_map.wind_kn - 12.0) < 0.01 and q.course_map.wind_from_deg == 0.0,
		"Local: the map's wind is the typical direction and the middle of the range")
	# Random: nothing but the Unknown line, no wind on the map
	q.rows["weather"].set_value("random", true)
	t.ok(q.briefing_grid.get_child_count() == 2
		and (q.briefing_grid.get_child(1) as Label).text == "Unknown: read it on the water",
		"Random: only the Unknown line")
	t.ok(not q.course_map.wind_shown, "Random: no wind arrow or numbers on the map")
	for k in SetupPanel.CUSTOM_ROWS:
		t.ok(not q.rows[k].visible, "Random: %s hidden" % k)
	# Custom: four rows on the venue's defaults, the briefing follows them, no Tip
	q.rows["weather"].set_value("custom", true)
	for k in SetupPanel.CUSTOM_ROWS:
		t.ok(q.rows[k].visible, "Custom: %s shown" % k)
	t.ok(q.rows["wind_kn"].value == 12.0 and q.rows["shift"].value == "stable" and q.rows["gusts"].value == "light",
		"Custom rows on the venue's defaults")
	t.ok(q.rows["gusts"].names == ["None", "Light", "Moderate", "Very strong"], "Gusts names: %s" % [q.rows["gusts"].names])
	q.rows["wind_kn"].set_value(18.0, true)
	q.rows["wind_from_deg"].set_value(225.0, true)
	q.rows["shift"].set_value("shifty", true)
	q.rows["gusts"].set_value("standard", true)
	var bt := q.briefing_text()
	t.ok(bt.contains("Wind\t18 kn from the SW") and bt.contains("Shifts\tShifty: large, regular (15°)")
		and bt.contains("Gusts\tModerate: to +25 %, frequent") and not bt.contains("Tip"),
		"Custom: the briefing follows the rows, no Tip: %s" % bt.replace("\n", " / "))
	t.ok(q.course_map.wind_shown and absf(q.course_map.wind_kn - 18.0) < 1e-6, "Custom: the map's wind is the pick")
	q.start_button.pressed.emit()
	var g := GameSetup.current()
	t.ok(g.weather == "custom" and g.wind_kn == 18.0 and g.wind_from_deg == 225.0 and g.shift == "shifty"
		and g.gusts == "standard", "GameSetup: the weather and the Custom picks")
	m.open_page("quick")
	await process_frame
	q.rows["weather"].set_value("random", true)
	q.start_button.pressed.emit()
	t.ok(GameSetup.current().weather == "random", "GameSetup: Random")
	t.ok(m.settings.last_setup.get("weather", "") == "random", "the weather mode is remembered")
	m.open_page("quick")
	await process_frame
	# a tidal venue: the card's race seed fixes the tide the Current line names, and Start passes that seed on
	if MenuData.ids(MenuData.venues()).has("solent"):
		q.rows["venue"].set_value("solent", true)
		q.rows["weather"].set_value("local", true)
		var seed := q.race_seed
		var r := CoreSimSource.resolve_settings({"race_seed": seed, "weather": 0}, "solent", str(q.rows["course"].value))
		var tau := VenueWeather.tide_at_gun(r, float(VenueWeather.timing(q._course_doc())["t_gun"]))
		var cur: String = q.briefing_lines()[3][1]
		var want := "Slack, turning" if absf(tau) * 1.2873 / VenueWeather.KNOT < 0.3 else ("flooding (sets E)" if tau > 0.0
			else "ebbing (sets W)")
		print("  Solent card, seed %d: tide factor %+.3f, Current  %s" % [seed, tau, cur])
		t.ok(seed != 0 and cur.ends_with(want), "Solent seed %d: tide factor %+.3f, Current %s" % [seed, tau, cur])
		q.start_button.pressed.emit()
		t.ok(GameSetup.current().seed == seed, "Start passes the seed the briefing was made for")
		t.ok(q.race_seed != seed, "the card draws a new seed for its next start")
		m.open_page("quick")
		await process_frame
		var seen := {}
		for s in range(1, 41):  # flood, ebb and slack all come up over seeds
			q.race_seed = s
			q._tide_cache.clear()
			var line: String = q.briefing_lines()[3][1]
			seen["flood" if line.contains("flooding") else ("ebb" if line.contains("ebbing") else "slack")] = true
		print("  Solent over 40 seeds: %s" % [seen.keys()])
		t.ok(seen.size() == 3, "Solent over 40 seeds: %s" % [seen.keys()])
		q.rows["venue"].set_value("practice_waters", true)
	# every venue on disk has a briefing (Local on its conditions, Custom without), and it follows the venue
	for vid in MenuData.ids(MenuData.venues()):
		q.rows["venue"].set_value(vid, true)
		var vi := MenuData.venue_info(vid)
		var want := "local" if vi.get("has_conditions", false) else "custom"
		q.rows["weather"].set_value(want, true)
		var ls := q.briefing_lines()
		t.ok(ls.size() >= 5 and ls[0][0] == "Wind" and q.briefing_grid.get_child_count() == 2 * ls.size(),
			"%s: a %s briefing of %d lines" % [vid, want, ls.size()])
	# a venue without conditions (data_format.md §6.9): Custom only, on 12 kn, 0°, Shifty, Moderate, no Tip
	var old := {"id": "old_bay", "name": "Old Bay", "fetch": 10000.0}
	MenuData._venue_info[BoatClassData.repo_path("data/venues/old_bay.venue.json")] = VenueWeather.info(old)
	var ids: Array = q.rows["venue"].choices.duplicate()
	ids.append("old_bay")
	q.rows["venue"].set_choices(ids, q.rows["venue"].names + ["Old Bay"])
	q.rows["venue"].set_value("old_bay", true)
	t.ok(q.rows["weather"].choices == ["custom"] and q.rows["weather"].value == "custom", "no conditions: Custom only")
	t.ok(q.rows["wind_kn"].value == 12.0 and q.rows["wind_from_deg"].value == 0.0 and q.rows["shift"].value == "shifty"
		and q.rows["gusts"].value == "standard", "no conditions: 12 kn, 0°, Shifty, Moderate")
	var ob := q.briefing_text()
	t.ok(ob == "Wind\t12 kn from the N\nShifts\tShifty: large, regular (15°)\n"
		+ "Gusts\tModerate: to +25 %, frequent\nCurrent\tNone\nSea\tChop", "no conditions: %s" % ob.replace("\n", " / "))
	MenuData._venue_info.erase(BoatClassData.repo_path("data/venues/old_bay.venue.json"))
	q.rows["venue"].set_value("practice_waters", true)
	t.ok(q.rows["weather"].choices.size() == 3, "back on Practice Waters: three modes")
	# a remembered setup on a venue that is gone falls back to the default venue
	t.ok(SetupPanel._pick(["a_venue", "practice_waters", "z_venue"], "example_bay") == "practice_waters",
		"a remembered venue no longer on disk falls back to the default")
	# Steam Deck: the card at 1280 x 800 in every mode, the briefing and Start on screen
	for mode in ["local", "random", "custom"]:
		q.rows["weather"].set_value(mode, true)
		for sc in [0.8, 1.0, 1.3]:
			m.settings.ui_scale = sc
			m.settings.apply_display(root)
			await process_frame
			await process_frame
			var vis := root.get_visible_rect().grow(1)
			var wide: bool = q.size.x >= SetupPanel.TWO_COLUMNS_MIN
			t.ok(vis.encloses(q.primary().get_global_rect()), "%s at %d %%: Next on screen" % [mode, roundi(sc * 100)])
			if wide:
				t.ok(vis.encloses(q.briefing.get_global_rect()), "%s at %d %%: the briefing on screen" % [mode,
					roundi(sc * 100)])
	m.settings.ui_scale = 1.0
	m.settings.apply_display(root)
	# the results screen's Today line: after a Random race only
	var rs: Node = (load("res://scenes/menu/results_screen.gd") as GDScript).new()
	var hs := GDScript.new()
	hs.source_code = "extends Node\nvar weather_settings := {}\n"
	hs.reload()
	var host: Node = hs.new()
	rs.host = host
	host.weather_settings = {"weather_mode": "random", "wind_speed": 18 * VenueWeather.KNOT,
		"wind_from": deg_to_rad(225), "shift_amplitude": deg_to_rad(15.0), "puffs": true,
		"puff": {"cap_up": 0.45, "puff_strength_max": 0.7}}
	t.ok(rs.today_text() == "Today: 18 kn from the SW · Shifty wind · Very strong gusts", "results after Random: %s"
		% rs.today_text())
	host.weather_settings["weather_mode"] = "local"
	t.ok(rs.today_text() == "", "results after Local: no Today line")
	host.weather_settings["weather_mode"] = "custom"
	t.ok(rs.today_text() == "", "results after Custom: no Today line")
	rs.free()
	host.free()
	m.queue_free()
	await process_frame
	Settings.reset_current()


## menus.md §1: the Time of day and Sky rows: always a real value (the venue's own until the player picks), hidden
## in a Surprise, the venue's window, GameSetup.light_time and light_conditions, the summary's Light line, remembered
## and given to Continue.
func test_light_rows() -> void:
	t.begin("quick race: Time and Sky rows")
	Settings.reset_current()
	Settings.current().welcomed = true
	var m := _menu()
	root.size = Vector2i(1280, 800)
	await process_frame
	m.open_page("quick")
	await process_frame
	await process_frame
	var q := m.quick
	q.go(2)  # the Race step holds the Time and Sky rows (menus.md §1.1)
	q.rows["venue"].set_value("practice_waters", true)
	q.rows["weather"].set_value("local", true)
	var tr: MenuRow = q.rows["light_time"]
	var sr: MenuRow = q.rows["light_conditions"]
	t.ok(tr.visible and sr.visible and tr.value == 14.5 and sr.value == "fair",
		"Time and Sky shown on the venue's own hour and sky")
	t.ok(tr.value_text() == "14:30" and sr.value_text() == "Fair" and q.rows["light_time"]._name.text == "Time of day",
		"both read a real value: %s, %s" % [tr.value_text(), sr.value_text()])
	t.ok(tr.choices[0] == 10.0 and tr.choices[-1] == 18.5 and tr.choices.size() == 18,
		"Time: 10:00 to 18:30 in 30 min steps (%d values)" % tr.choices.size())
	t.ok(tr.names[0] == "10:00" and tr.names[-1] == "18:30", "Time names: %s .. %s" % [tr.names[0], tr.names[-1]])
	t.ok(sr.names == ["Clear", "Fair", "Hazy", "Overcast"], "Sky names: %s" % [sr.names])
	for n in sr.names + tr.names:
		t.ok(not str(n).contains("—") and str(n) != "Venue default", "a plain value: %s" % n)
	t.ok(q.summary_lines()[-1] == ["Light", "14:30, fair"], "the summary's Light line: %s" % [q.summary_lines()[-1]])
	q.start_button.pressed.emit()
	var g := GameSetup.current()
	t.ok(g.light_time == -1.0 and g.light_conditions == "", "untouched rows: GameSetup light_time -1, conditions empty")
	m.open_page("quick")
	await process_frame
	q.go(2)
	tr.set_value(16.5, true)
	sr.set_value("overcast", true)
	t.ok(tr.value_text() == "16:30" and sr.value_text() == "Overcast", "picked 16:30, Overcast")
	t.ok(q.summary_lines()[-1] == ["Light", "16:30, overcast"], "the summary's Light line follows the rows")
	# stepping back on to the venue's own hour is the venue's again
	tr.set_value(14.5, true)
	t.ok(q._light_keep["light_time"] == -1.0, "the venue's own hour is kept as the venue's")
	tr.set_value(16.5, true)
	# a Surprise: both rows hidden, the summary does not say; the picks come back after it
	q.rows["weather"].set_value("random", true)
	t.ok(not tr.visible and not sr.visible, "Surprise: the Time and Sky rows are hidden")
	t.ok(q.summary_lines()[-1][0] == "Weather" and q.summary_lines()[-1][1] == "Surprise",
		"Surprise: no Light line in the summary")
	t.ok(q.last_row() == q.rows["weather"], "Surprise: Weather is the last row")
	q.start_button.pressed.emit()
	g = GameSetup.current()
	t.ok(g.light_time == -1.0 and g.light_conditions == "", "Surprise: the seed decides (-1, empty)")
	t.ok(m.settings.last_setup.get("light_time") == 16.5 and m.settings.last_setup.get("light_conditions") == "overcast",
		"the picks are remembered through a Surprise")
	m.open_page("quick")
	await process_frame
	q.go(2)
	q.rows["weather"].set_value("custom", true)
	t.ok(tr.visible and sr.visible and tr.value == 16.5 and sr.value == "overcast", "leaving a Surprise gives the picks back")
	q.start_button.pressed.emit()
	g = GameSetup.current()
	t.ok(g.light_time == 16.5 and g.light_conditions == "overcast", "GameSetup: 16.5 h, overcast")
	m.continue_last()
	t.ok(GameSetup.current().light_time == 16.5 and GameSetup.current().light_conditions == "overcast",
		"Continue keeps the light")
	m.open_page("quick")
	await process_frame
	# another venue: its window; a time it lacks falls back to the venue's own
	if MenuData.ids(MenuData.venues()).has("garda"):
		tr.set_value(10.0, true)
		q.rows["venue"].set_value("garda", true)
		var gl := VenueLook.load_venue("garda")
		t.ok(tr.choices[0] == gl.race_window.x and tr.choices[-1] == gl.race_window.y,
			"Garda: Time over %s to %s" % [tr.names[0], tr.names[-1]])
		t.ok(tr.value == gl.time and q._light_keep["light_time"] == -1.0, "10:00 is outside Garda's window: Garda's own hour")
		t.ok(sr.value == "overcast", "the Sky pick stays")
		tr.set_value(16.0, true)
		q.rows["venue"].set_value("practice_waters", true)
		t.ok(tr.value == 16.0, "back on Practice Waters 16:00 stays")
	if MenuData.ids(MenuData.venues()).has("solent"):
		# a venue's own hour and sky show on its rows
		q._light_keep = {"light_time": -1.0, "light_conditions": ""}
		q.rows["venue"].set_value("solent", true)
		var sl := VenueLook.load_venue("solent")
		t.ok(tr.value == sl.time and sr.value == sl.conditions, "Solent: its own %s, %s" % [tr.value_text(), sr.value_text()])
		q.rows["venue"].set_value("practice_waters", true)
	t.ok(SetupPanel.light_from({"light_time": 3.0, "light_conditions": "foggy"}, "practice_waters", "local")
		== {"light_time": -1.0, "light_conditions": ""}, "a remembered time outside the window and unknown sky: defaults")
	m.queue_free()
	await process_frame
	Settings.reset_current()


func _menu() -> MainMenu:
	var m := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	m.change_scenes = false
	m.live_backdrop = false
	root.add_child(m)
	return m


## menus.md §1, §3, §4: the first-launch screen, Continue, the version, the wordmark, the help line, the sounds.
func test_touches() -> void:
	t.begin("first launch, Continue, version, wordmark, help line, sounds")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	Settings.reset_current()
	root.size = Vector2i(1280, 800)
	var m := _menu()
	await process_frame
	await process_frame
	t.ok(m.welcome != null and not m._row.visible, "first launch: the welcome screen, the menu hidden")
	t.ok(root.gui_get_focus_owner() == m.welcome.rows["helm_mode"], "focus on Steering")
	_key("ui_right")
	await process_frame
	_key("ui_down")
	await process_frame
	_key("ui_right")
	await process_frame
	t.ok(m.welcome.rows["helm_mode"].value == PlayerControls.HelmMode.HOLD_TO_STEER
		and m.welcome.rows["quality"].value == SeaQuality.Tier.H, "keyboard: Hold to steer, High")
	m.welcome.go_button.pressed.emit()
	await process_frame
	var saved := Settings.new()
	saved.load_file(TEST_PATH)
	t.ok(saved.welcomed and saved.helm_mode == PlayerControls.HelmMode.HOLD_TO_STEER
		and saved.quality == SeaQuality.Tier.H, "Let's sail keeps the choices and saves, welcomed")
	t.ok(m.welcome == null and m._row.visible and root.gui_get_focus_owner() == m.buttons["quick"],
		"then the menu, focus on Quick race")
	t.ok(not m.buttons["continue"].visible, "no Continue before a first session")
	m.queue_free()
	await process_frame
	Settings.reset_current()
	m = _menu()
	await process_frame
	t.ok(m.welcome == null, "shown once")
	m.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	Settings.reset_current()
	m = _menu()
	await process_frame
	m.welcome.rows["quality"].set_value(SeaQuality.Tier.L)
	_key("ui_cancel")
	await process_frame
	t.ok(m.welcome == null and m.settings.welcomed and m.settings.quality == Settings.device_defaults().quality, "Esc skips: the defaults")
	# the wordmark and the version
	var mark := m.find_child("Wordmark", true, false)
	t.ok(mark is Wordmark and (mark.get_node("Title") as Label).text == "WINDMARK", "the wordmark scene")
	var wm := mark as Wordmark
	var tf := wm.title.get_theme_font("font") as FontVariation
	var gf := wm.tagline.get_theme_font("font") as FontVariation
	t.ok(tf != null and tf.base_font.resource_path.ends_with("BarlowSemiCondensed-BlackItalic.ttf")
		and tf.base_font.get_font_style_name() == "Black Italic",
		"WINDMARK in Black Italic: %s" % (tf.base_font.resource_path if tf else "none"))
	t.ok(gf != null and gf.base_font.resource_path.ends_with("BarlowSemiCondensed-ExtraBoldItalic.ttf")
		and gf.base_font.get_font_style_name() == "ExtraBold Italic",
		"tagline in ExtraBold Italic")
	# 1280 x 800 at 100 %: 73 px, so the race card keeps its two columns (menus.md §1.2)
	t.ok(wm.title_px >= roundi(0.9 * Wordmark.SIZE) and wm.title_px < Wordmark.SIZE, "WINDMARK %d px at 1280 x 800, 100 %%"
		% wm.title_px)
	wm.fit_width(10000.0)
	t.ok(wm.title_px == Wordmark.SIZE and wm.tagline.text == "REGATTA SAILING SIMULATOR", "WINDMARK at 76 px with room")
	t.ok(wm.title.get_theme_constant("outline_size") == 9 and wm.shadow_navy.position - wm.title.position
		== Vector2(3, 3) and wm.shadow_yellow.position - wm.title.position == Vector2(6, 6)
		and wm.shadow_yellow.get_index() < wm.shadow_navy.get_index() and wm.shadow_navy.get_index()
		< wm.title.get_index(), "outline 9 (2.25 px a side), shadows +3 and +6 px, yellow at the back")
	t.ok(wm.title.get_theme_color("font_color") == Color("f4f1e8") and wm.title.get_theme_color("font_outline_color")
		== Color("1a2a3a") and wm.shadow_yellow.get_theme_color("font_outline_color") == Color("ffd23f"),
		"cream fill, navy outline, yellow shadow outlined in yellow")
	var lean := (wm.bar[1].x - wm.bar[2].x) / (wm.bar[2].y - wm.bar[1].y)
	t.near(rad_to_deg(atan(lean)), 14.0, 0.01, "tagline bar slanted 14°")
	t.ok(wm.bar_shadow[0] - wm.bar[0] == Vector2(4, 4), "bar shadow +4 px")
	var wsz := wm.natural_size(Wordmark.SIZE)
	t.ok(wsz.x <= 420.0 and wsz.y <= 110.0, "lockup %s at 76 px" % wsz)
	wm.fit_width(200.0)
	t.ok(wm.natural_size(wm.title_px).x <= 200.0 and wm.title_px < Wordmark.SIZE, "fit to 200 px: WINDMARK %d px"
		% wm.title_px)
	wm.fit_width(10000.0)
	t.ok(wm.title_px == Wordmark.SIZE, "never above 76 px")
	m._fit()
	t.ok(m.version_label.text.begins_with("v" + str(ProjectSettings.get_setting("application/config/version")))
		and root.get_visible_rect().encloses(m.version_label.get_global_rect()), "version in the corner: %s"
		% m.version_label.text)
	# Continue: after a session it starts that setup again
	var asked: Array[String] = []
	m.scene_requested.connect(func(p: String) -> void: asked.append(p))
	m.open_page("quick")
	await process_frame
	m.quick.rows["fleet_size"].set_value(6.0, true)
	m.quick.rows["wind_kn"].set_value(9.0, true)
	m.quick.start_button.pressed.emit()
	m.close_page()
	t.ok(m.buttons["continue"].visible, "Continue shows after a race")
	GameSetup.next = null
	m.buttons["continue"].pressed.emit()
	var g := GameSetup.current()
	t.ok(g.mode == "race" and g.fleet_size == 6 and absf(g.wind_kn - 9.0) < 1e-6 and g.seed == 0
		and asked.size() == 2, "Continue starts the same race again")
	m.open_page("free")
	await process_frame
	m.free_sail.start_button.pressed.emit()
	m.close_page()
	t.ok(m.settings.last_setup.get("mode") == "free", "then a free sail is the one remembered")
	m.settings.last_setup["mode"] = "race"
	m.settings.last_setup["course"] = "practice_waters/no_such_course"
	m._refresh_continue()
	t.ok(not m.buttons["continue"].visible and not m.can_continue(), "hidden when the setup cannot start")
	m.settings.last_setup["course"] = "practice_waters/example_wl"
	m._refresh_continue()
	# a setup saved under the old level names reads as the new three (menus.md §1, ai.md §13)
	m.settings.last_setup["ai_level"] = "pro"
	GameSetup.next = null
	m.continue_last()
	t.ok(GameSetup.current().ai_level == "hard", "Continue: a saved Pro level loads as Hard: %s"
		% GameSetup.current().ai_level)
	m.open_page("quick")
	await process_frame
	t.ok(str(m.quick.rows["ai_level"].value) == "hard", "the Race step: a saved Pro level shows Hard: %s"
		% m.quick.rows["ai_level"].value)
	m.quick.load_from({"ai_level": "intermediate"})
	t.ok(str(m.quick.rows["ai_level"].value) == "medium", "a saved Intermediate level shows Medium: %s"
		% m.quick.rows["ai_level"].value)
	m.close_page()
	m.settings.last_setup["ai_level"] = "easy"
	# the sounds on the ui bus
	var snd := m.sounds
	t.ok(snd._players.values().all(func(p: AudioStreamPlayer) -> bool: return p.bus == "ui" and p.stream != null),
		"three sounds, on the ui bus")
	snd.played.clear()
	m.buttons["quick"].grab_focus()
	await process_frame
	_key("ui_down")
	await process_frame
	_key("ui_accept")
	await process_frame
	_key("ui_cancel")
	await process_frame
	t.ok(snd.played.has("focus") and snd.played.has("accept") and snd.played.has("back"),
		"focus, accept and back: %s" % [snd.played])
	# the help line: only where the name does not say it all (menus.md §3), and it follows the focus
	m.close_page()
	m.open_page("settings")
	await process_frame
	var sp := m.settings_panel
	var missing := []
	var shown := []
	for sec in SettingsPanel.SECTIONS:
		sp.show_section(sec)
		for k in sp.rows:
			shown.append(k)
			if (sp.rows[k] as MenuRow).help == "" and k in ["helm_mode", "stick_dead_zone", "keys_toggle",
					"assist", "hud_density", "palette", "capture_preset"]:
				missing.append(k)
	t.ok(missing.is_empty(), "the rows that need it have a help line (missing: %s)" % [missing])
	var long := []
	for k in SettingsPanel.HELP:
		if str(SettingsPanel.HELP[k]).length() > 95:
			long.append(k)
	t.ok(long.is_empty(), "every help line is one short line (too long: %s)" % [long])
	t.ok(not "captions" in shown and not "voice_volume" in shown, "no captions or voice rows")
	sp.show_section("audio")
	t.ok((sp.rows["master_volume"] as MenuRow).help == "", "self-explanatory rows have no help line")
	sp.show_section("advanced")
	await process_frame
	sp.rows["vsync"].grab_focus()
	await process_frame
	await process_frame
	t.ok(sp.help_label.text == SettingsPanel.HELP["vsync"] and sp.help_label.is_visible_in_tree(),
		"help line follows the focus: %s" % sp.help_label.text)
	sp.show_section("advanced")
	await process_frame
	sp.binding_rows["let_fly"].grab_focus()
	await process_frame
	await process_frame
	t.ok(sp.help_label.text.begins_with("Enter or A"), "a binding's help: %s" % sp.help_label.text)
	sp.tabs["audio"].grab_focus()
	await process_frame
	await process_frame
	t.ok(sp.help_label.text == SettingsPanel.HELP["tab"], "a tab's help")
	sp.close()
	m.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	Settings.reset_current()


func _arrow(right: bool, echo: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_RIGHT if right else KEY_LEFT
	e.physical_keycode = e.keycode
	e.pressed = true
	e.echo = echo
	root.push_input(e)


## WM-211, WM-216 (menus.md §1, §3, §4; audio.md §6.1): one name for the helm key mode, the dead zone in %, the
## actions in plain words, Reset section keeps the display and says what it resets, Esc on the menu card, the quiet
## ticks of a held arrow, the menu ambience.
func test_words_keys_ambience() -> void:
	t.begin("settings words, menu keys and sounds, menu ambience")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	Settings.reset_current()
	root.size = Vector2i(1280, 800)
	var m := _menu()
	await process_frame
	await process_frame
	# the same name and help line on the welcome screen and in Settings
	var wr: MenuRow = m.welcome.rows["helm_mode"]
	var w_name := wr._name.text
	var w_help := wr.help
	m.welcome.finish(true)
	await process_frame
	m.open_page("settings")
	await process_frame
	var sp := m.settings_panel
	sp.show_section("controls", false)
	var sr: MenuRow = sp.rows["helm_mode"]
	t.ok(w_name == sr._name.text and sr._name.text.to_lower() == "steering" and w_help == sr.help,
		"one name for the helm key mode: %s / %s" % [w_name, sr._name.text])
	sp.show_section("advanced", false)
	t.ok((sp.rows["stick_dead_zone"] as MenuRow).value_text() == "10 %", "dead zone as %%: %s"
		% (sp.rows["stick_dead_zone"] as MenuRow).value_text())
	# the bindings in plain words (menus.md §3 Action names)
	var raw := []
	for a in Bindings.actions():
		var nm := SettingsPanel.action_name(a)
		if not ActionNames.NAMES.has(a) or nm.contains("_"):
			raw.append(a)
	t.ok(raw.is_empty(), "every action named in the table, in plain words (missing: %s)" % [raw])
	t.ok(SettingsPanel.action_name("camera_orbit_drag") == "Turn the camera (drag)"
		and SettingsPanel.action_name("sail_1") == "Jib or genoa"
		and SettingsPanel.action_name("drop_front") == "Drop the front sail", "camera drag, sail 1, drop front")
	sp.show_section("advanced", false)
	var br: BindingRow = sp.binding_rows["camera_orbit_drag"]
	t.ok(br._name.text == "Turn the camera (drag)", "the row shows the name: %s" % br._name.text)
	# an empty slot is blank until the row has the focus, then a dash to pick (menus.md §3)
	var hl: BindingRow = sp.binding_rows["helm_left"]
	t.ok(hl._slots[hl.pad_slot()].text == "", "an empty slot is blank")
	hl.grab_focus()
	await process_frame
	t.ok(hl._slots[hl.pad_slot()].text == "-", "the focused row shows a dash in its empty slot")
	# Reset section in Bindings puts the defaults back
	Bindings.set_slot("let_fly", 0, ["key", int(KEY_J), ""])
	sp._rebound()
	t.ok(not sp.settings.bindings.is_empty(), "a changed binding is the player's")
	sp._reset.pressed.emit()
	t.ok(sp.settings.bindings.is_empty() and Bindings.slots("let_fly") == Bindings.default_slots("let_fly")
		and sp.binding_rows.has("let_fly"), "Reset section in Bindings: every action back to its defaults")
	# Reset section: what it resets in the help line; Graphics keeps the display (menus.md §3)
	var reset_btn: Button = sp._reset
	for sec in SettingsPanel.SECTIONS:
		sp.show_section(sec, false)
		t.ok(sp.help_for(reset_btn) == SettingsPanel.RESET_HELP[sec] and sp.help_for(reset_btn) != "",
			"Reset section's help in %s" % sec)
	var st := Settings.current()
	var q0: int = Settings.device_defaults().quality
	st.fullscreen = true
	st.quality = (q0 + 1) % 3
	st.vsync = false
	st.fps_limit = 60
	sp.show_section("graphics", false, true)
	reset_btn.pressed.emit()
	t.ok(st.fullscreen and st.quality == q0, "Reset section in Graphics: quality back, fullscreen kept")
	t.ok(not st.vsync and st.fps_limit == 60, "Reset section resets the rows it shows, not the Advanced ones")
	sp.show_section("advanced", false)
	reset_btn.pressed.emit()
	t.ok(st.vsync and st.fps_limit == 0 and sp.rows["vsync"].value == true,
		"Reset section in Advanced: its options back, the rows showing them")
	st.reset("")
	t.ok(not st.fullscreen, "a full reset still puts the display back")
	# a held arrow sweeps a value with quiet ticks (menus.md §4)
	sp.show_section("audio", false)
	var mv: MenuRow = sp.rows["master_volume"]
	mv.set_value(0.8)
	mv.grab_focus()
	await process_frame
	var snd := m.sounds
	snd.played.clear()
	_arrow(true, false)
	await process_frame
	for i in 4:
		_arrow(true, true)
		await process_frame
	t.near(float(mv.value), 1.0, 1e-6, "the press and its repeats step up to the end")
	t.ok(snd.played == ["focus", "focus:quiet", "focus:quiet", "focus:quiet"],
		"a tick, then quiet ticks, none at the end: %s" % [snd.played])
	snd.played.clear()
	for i in 3:
		_arrow(false, true)
		await process_frame
	t.ok(snd.played.size() == 3 and snd.played.all(func(x: String) -> bool: return x == "focus:quiet"),
		"the repeats down tick quietly: %s" % [snd.played])
	t.near(snd._players["focus"].volume_db, MenuSounds.ECHO_DB, 1e-6, "quiet: %.0f dB" % MenuSounds.ECHO_DB)
	st.reset("audio")
	st.apply_audio()
	# Esc on the menu card: the focus to Quit with the back sound; on Quit nothing, silently (menus.md §1)
	sp.close()
	await process_frame
	m.buttons["quick"].grab_focus()
	await process_frame
	snd.played.clear()
	_key("ui_cancel")
	await process_frame
	t.ok(root.gui_get_focus_owner() == m.buttons["quit"] and m.page == "" and snd.played == ["back"],
		"Esc on the card: the focus on Quit, the back sound: %s" % [snd.played])
	snd.played.clear()
	_key("ui_cancel")
	await process_frame
	t.ok(root.gui_get_focus_owner() == m.buttons["quit"] and snd.played.is_empty(), "Esc on Quit: nothing, no sound")
	# the menu ambience (menus.md §4, audio.md §6.1)
	var amb := m.ambience
	var files := amb.beds.map(func(b: Dictionary) -> String: return String(b["file"]).get_file())
	t.ok(amb != null and files.has("moderate.ogg") and files.has("bed_loop.ogg"),
		"the sea bed for 12 kn and the wind bed: %s" % [files])
	t.ok(amb.players().size() == amb.beds.size() and amb.players().all(
		func(p: AudioStreamPlayer) -> bool: return p.bus == "ambience" and p.stream != null), "on the ambience bus")
	t.ok(amb._shot.bus == "ambience", "the one-shots too")
	amb.played.clear()
	for i in 600:
		amb.step(1.0)
	t.ok(amb.fade == 1.0 and amb.played.size() >= 600 / 70 and amb.played.size() <= 600 / 25 + 1
		and amb.played.all(func(x: String) -> bool: return x in MenuAmbience.ONE_SHOTS),
		"a halyard or a gull every 25 to 70 s: %d in 10 min (%s)" % [amb.played.size(), str(amb.played.slice(0, 4))])
	var g0 := amb.players()[0].volume_db
	t.ok(g0 < linear_to_db(0.3) and g0 > linear_to_db(0.1), "quiet: the sea bed at %.1f dB" % g0)
	m.open_page("settings")
	await process_frame
	sp.show_section("audio", false)
	(sp.rows["ambience_volume"] as MenuRow).set_value(0.3, true)
	t.near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("ambience")), linear_to_db(0.3), 1e-3,
		"the ambience volume on it at once")
	(sp.rows["ambience_volume"] as MenuRow).set_value(1.0, true)
	amb.fade_out(SceneFade.OUT_S)
	amb.step(0.4)
	t.ok(amb.fade == 0.0 and amb.players()[0].volume_db <= -79.0, "fades out before a scene change")
	sp.close()
	m.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	Settings.reset_current()


## a stand-in sail scene whose race is on (menus.md §2: Retire shows, Restart and Main menu ask first)
class _RaceHost extends Node:
	func can_retire() -> bool:
		return true

	func retire() -> bool:
		return true


func test_pause_menu() -> void:
	t.begin("pause menu over the sail scene")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	Settings.reset_current()
	var st := Settings.current()
	st.helm_mode = PlayerControls.HelmMode.HOLD_TO_STEER
	st.quality = SeaQuality.Tier.L
	st.heel_follow = 0.5
	var packed := load("res://scenes/sail_test.tscn") as PackedScene
	var sc := packed.instantiate()
	sc.auto_process = false
	sc.sim_kind = sc.SimKind.FAKE
	root.add_child(sc)
	await process_frame
	# the one line the sail scene adds
	sc.add_child(preload("res://scenes/menu/pause_menu.tscn").instantiate())
	var pm := sc.get_node("PauseMenu") as PauseMenu
	pm.act = false
	await process_frame
	t.ok(sc.controls.helm_mode == PlayerControls.HelmMode.HOLD_TO_STEER, "settings applied to the controls")
	t.ok(sc.sea.quality == SeaQuality.Tier.L, "settings applied to the sea tier")
	t.near(sc.rig.onboard.heel_follow, 0.5, 1e-9, "settings applied to the onboard camera")
	t.ok(not pm.is_open, "closed at start")
	# the scene's own pause key opens it
	sc.scripted_input = RawInput.new().press(&"pause_menu")
	sc.step_frame(1.0 / 60.0)
	sc.scripted_input = RawInput.new()
	await process_frame
	t.ok(sc.runner.paused and pm.is_open, "pause key: simulation paused, menu open")
	t.ok(sc.controls.menu_open, "boat controls held while open")
	var paused_label := sc.get_node_or_null("HudLayer/Paused") as CanvasItem
	t.ok(paused_label == null or not paused_label.visible, "the scene's own Paused line hidden")
	var tick: int = sc.sim.tick()
	for i in 10:
		sc.step_frame(1.0 / 60.0)
	t.ok(sc.sim.tick() == tick, "no ticks while paused")
	# the menu has the keys (controls.md §7): Enter on an item is not the chat, a stray capture or reset key waits
	sc.scripted_input = RawInput.new().press(&"chat").press(&"capture_pause").press(&"reset_boat").press(&"hud_hide")
	sc.step_frame(1.0 / 60.0)
	sc.scripted_input = RawInput.new()
	t.ok(not sc.controls.text_focus and not sc.capture.frozen and sc.hud.visible,
		"chat, capture and HUD keys do nothing while the menu is open")
	pm.buttons["resume"].pressed.emit()
	t.ok(not sc.runner.paused and not pm.is_open and not sc.controls.menu_open, "Resume: running again")
	# settings from the pause menu reach the scene when they close
	sc.scripted_input = RawInput.new().press(&"pause_menu")
	sc.step_frame(1.0 / 60.0)
	sc.scripted_input = RawInput.new()
	await process_frame
	pm.buttons["settings"].pressed.emit()
	# menus.md §2: a change applies at once, as on the main menu (WM-211), not only when the settings close
	pm.settings_panel.show_section("advanced")
	pm.settings_panel.rows["stick_dead_zone"].set_value(0.25, true)
	t.near(sc.controls.stick_dead_zone, 0.25, 1e-9, "dead zone applied to the running scene at once")
	pm.settings_panel.show_section("hud")
	pm.settings_panel.rows["assist"].set_value(Hud.Assist.FULL, true)
	t.ok(sc.hud.assist == Hud.Assist.FULL, "assist preset applied to the running scene at once")
	pm.settings_panel.show_section("audio")
	var amb_bus := AudioServer.get_bus_index("ambience")
	pm.settings_panel.rows["ambience_volume"].set_value(0.5, true)
	t.near(AudioServer.get_bus_volume_db(amb_bus), linear_to_db(0.5), 1e-3, "ambience volume on its bus at once")
	pm.settings_panel.rows["master_volume"].set_value(0.4, true)
	t.near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Master")), linear_to_db(0.4), 1e-3,
		"master volume on its bus at once")
	pm.settings_panel.show_section("graphics")
	pm.settings_panel.rows["quality"].set_value(SeaQuality.Tier.H, true)
	t.ok(sc.sea.quality == SeaQuality.Tier.H, "quality on the sea at once")
	pm.settings_panel.rows["quality"].set_value(SeaQuality.Tier.L, true)
	pm.settings_panel.close()
	t.near(sc.controls.stick_dead_zone, 0.25, 1e-9, "dead zone still applied after Done")
	t.ok(sc.hud.assist == Hud.Assist.FULL and sc.sea.quality == SeaQuality.Tier.L, "assist and quality after Done")
	Settings.current().reset("audio")
	Settings.current().apply_audio()
	t.ok(pm.is_open and pm.buttons["settings"].is_visible_in_tree(), "back on the pause menu")
	# the pause key in the settings goes back to the card (menus.md §2), the race stays paused
	pm.buttons["settings"].pressed.emit()
	await process_frame
	t.ok(pm._settings_card.visible, "settings open from the pause menu")
	sc.scripted_input = RawInput.new().press(&"pause_menu")
	sc.step_frame(1.0 / 60.0)
	sc.scripted_input = RawInput.new()
	await process_frame
	t.ok(pm.is_open and sc.runner.paused and not pm._settings_card.visible
		and pm.buttons["settings"].is_visible_in_tree(), "the pause key in the settings: back to the card, still paused")
	# pause key again closes it
	sc.scripted_input = RawInput.new().press(&"pause_menu")
	sc.step_frame(1.0 / 60.0)
	sc.scripted_input = RawInput.new()
	await process_frame
	t.ok(not pm.is_open and not sc.runner.paused, "pause key again resumes")
	var acts: Array[String] = []
	pm.action_requested.connect(func(a: String) -> void: acts.append(a))
	pm.open()
	pm.buttons["restart"].pressed.emit()
	pm.open()
	pm.buttons["quit"].pressed.emit()
	t.ok(acts == ["restart", "quit"] and not pm.is_open, "restart and main menu requested: %s" % [acts])
	# menus.md §2 (WM-212): Restart keeps the running session's seed, whatever GameSetup carries (0 after Continue
	# or Race again would draw a new day)
	t.ok(sc.world_seed != 0 and pm.restart_seed() == sc.world_seed, "Restart's seed is the running one: %d" % pm.restart_seed())
	# menus.md §2: while the player's race is on (the window of Retire) Restart and Main menu ask first
	acts.clear()
	var stub := _RaceHost.new()
	root.add_child(stub)
	pm.host = stub
	pm.open()
	pm.buttons["restart"].pressed.emit()
	t.ok(pm.is_open and acts.is_empty() and pm.buttons["restart"].text == "RESTART? PRESS AGAIN",
		"Restart in a race: the first press asks")
	pm.buttons["quit"].pressed.emit()
	t.ok(pm.is_open and acts.is_empty() and pm.buttons["quit"].text == "LEAVE THE RACE? PRESS AGAIN"
		and pm.buttons["restart"].text == "RESTART", "another item asks instead, the first question dropped")
	pm.buttons["quit"].pressed.emit()
	t.ok(acts == ["quit"] and not pm.is_open, "the second press quits")
	pm.open()
	pm.buttons["restart"].pressed.emit()
	pm._process(3.1)
	t.ok(pm.buttons["restart"].text == "RESTART", "the question expires after 3 s")
	pm.buttons["restart"].pressed.emit()
	t.ok(pm.is_open and acts == ["quit"] and pm.buttons["restart"].text == "RESTART? PRESS AGAIN", "a later press asks again")
	pm.buttons["restart"].pressed.emit()
	t.ok(acts == ["quit", "restart"] and not pm.is_open, "the second press within 3 s restarts")
	pm.host = sc
	stub.queue_free()
	sc.queue_free()
	await process_frame


## menus.md §5 Warm-up (PERFORMANCE.md A8): a copy of every new mesh and shader combination of the sail scene in
## front of the camera that draws it, the hidden ones too, freed by finish().
func test_warmup() -> void:
	t.begin("shader warm-up copies")
	var sc := (load("res://scenes/sail_test.tscn") as PackedScene).instantiate()
	sc.auto_process = false
	sc.sim_kind = sc.SimKind.FAKE
	sc.with_pause_menu = false
	root.add_child(sc)
	await process_frame
	var shaders := {}
	for n in sc.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		var mesh: Mesh = gi.get("mesh") if gi is MeshInstance3D else (gi.multimesh.mesh if gi is MultiMeshInstance3D
				and gi.multimesh != null else null)
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		for m in [gi.material_override] + range(mesh.get_surface_count()).map(func(i: int) -> Material:
				return mesh.surface_get_material(i)):
			if m is ShaderMaterial and m.shader != null:
				shaders[m.shader.resource_path if m.shader.resource_path != "" else str(m.shader.get_rid().get_id())] = true
	var w := ShaderWarmup.start(sc)
	var drawn := {}
	var under_cam := true
	for c in w.copies:
		under_cam = under_cam and c.get_parent() is Camera3D and c.visible
		var mesh: Mesh = c.get("mesh") if c is MeshInstance3D else (c as MultiMeshInstance3D).multimesh.mesh
		for m in [c.material_override] + range(mesh.get_surface_count()).map(func(i: int) -> Material:
				return mesh.surface_get_material(i)):
			if m is ShaderMaterial and m.shader != null:
				drawn[m.shader.resource_path if m.shader.resource_path != "" else str(m.shader.get_rid().get_id())] = true
	t.ok(w.copies.size() > 0 and w.copies.size() <= w.keys.size(), "%d copies for %d combinations" % [w.copies.size(), w.keys.size()])
	t.ok(under_cam, "every copy is shown, a child of the camera that draws its original")
	var missing := shaders.keys().filter(func(k: String) -> bool: return not drawn.has(k))
	t.ok(shaders.size() >= 3 and missing.is_empty(), "every shader of the scene drawn by a copy (%d, missing %s)" % [shaders.size(), missing])
	var near_cam := true
	for c in w.copies:
		var cam := c.get_parent() as Camera3D
		var box: AABB = c.global_transform * c.get_aabb()
		near_cam = near_cam and box.size.length() < 0.1 and cam.is_position_in_frustum(box.get_center())
	t.ok(near_cam, "every copy tiny and inside its camera's view")
	print("  warm-up: %d copies, %d combinations, shaders %s" % [w.copies.size(), w.keys.size(), shaders.keys()])
	var w2 := ShaderWarmup.start(sc)
	t.ok(w2.copies.size() == w.copies.size(), "the copies do not copy themselves")
	w2.finish()
	var kept := w.copies.duplicate()
	w.finish()
	await process_frame
	t.ok(w.copies.is_empty() and kept.all(func(c: Variant) -> bool: return not is_instance_valid(c)), "finish() frees them")
	t.ok(ShaderWarmup.start(null).copies.is_empty(), "nothing to warm without a scene")
	sc.queue_free()
	await process_frame


## menus.md §5 Loading line and Warm-up: the line on the navy before the change when the build is expected to be
## long, the navy held while the new scene warms, then the fade in.
func test_scene_fade() -> void:
	t.begin("scene fade: loading line and warm-up")
	var g := GameSetup.new()
	g.mode = "race"
	g.venue = "practice_waters"
	t.ok(SceneFade.line_for(g) == "Setting up Practice Waters", "a race: %s" % SceneFade.line_for(g))
	g.mode = "free"
	g.venue = "garda"
	MenuData._venue_names.clear()
	t.ok(SceneFade.line_for(g) == "Lake Garda", "free sail: the venue's name from its file (%s)" % SceneFade.line_for(g))
	g.mode = "scenario"
	t.ok(SceneFade.line_for(g) == SceneFade.LINE_SCENARIO and SceneFade.line_for(null) == "", "a scenario, no setup")
	g.mode = "free"
	g.venue = "no_such_venue"
	t.ok(SceneFade.line_for(g) == "no_such_venue", "an unknown venue: its id")
	var lines := [SceneFade.LINE_MENU, SceneFade.LINE_SCENARIO, "Setting up Practice Waters"]
	t.ok(lines.all(func(l: String) -> bool: return not l.contains("\u2014")), "no em dashes in the lines")
	# a small scene with a hidden shader mesh, saved to change to
	var top := Node3D.new()
	top.name = "FadeTarget"
	var cam := Camera3D.new()
	cam.name = "Cam"
	top.add_child(cam)
	cam.owner = top
	var mi := MeshInstance3D.new()
	mi.name = "Hidden"
	mi.mesh = BoxMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/wake.gdshader")
	mi.material_override = mat
	mi.visible = false
	mi.position = Vector3(0, 0, 50)
	top.add_child(mi)
	mi.owner = top
	var ps := PackedScene.new()
	ps.pack(top)
	top.free()
	var path := "user://fade_test_scene.tscn"
	ResourceSaver.save(ps, path)
	SceneFade.build_s.erase(path)
	t.ok(SceneFade.expect_long(path), "a scene not built this session: expected long")
	SceneFade.change(self, path, "Setting up Practice Waters")
	var f := SceneFade.running
	await process_frame
	var line_frames := 0
	var changed_at := -1
	var dark_after := 0
	var copies_seen := 0
	var label_ok := true
	var frames := 0
	while is_instance_valid(f) and frames < 400:
		frames += 1
		var before := current_scene
		await process_frame
		if not is_instance_valid(f):
			break
		if f.label.visible and current_scene == before and changed_at < 0:
			line_frames += 1
			label_ok = label_ok and f.label.text == "Setting up Practice Waters" and f.rect.color.a == 1.0
		if changed_at < 0 and current_scene != null and current_scene.name == "FadeTarget":
			changed_at = frames
		if changed_at >= 0 and f.rect.color.a == 1.0:
			dark_after += 1
			copies_seen = maxi(copies_seen, current_scene.get_node("Cam").get_child_count())
	t.ok(line_frames >= SceneFade.LINE_FRAMES and label_ok, "the line on the opaque navy for %d frames before the change" % line_frames)
	t.ok(changed_at > 0 and SceneFade.last.get("line_shown", false), "then the scene changes (frame %d)" % changed_at)
	t.ok(dark_after >= SceneFade.WARM_MIN_FRAMES, "the navy held %d frames after the change" % dark_after)
	t.ok(copies_seen >= 1 and int(SceneFade.last.get("copies", 0)) >= 1, "the hidden mesh warmed in front of the camera")
	t.ok(current_scene.get_node("Cam").get_child_count() == 0, "the copies gone before the fade in ends")
	t.ok(SceneFade.running == null and SceneFade.build_s.has(path) and SceneFade.last.has("build_ms")
		and SceneFade.last.has("warm_pipelines") and SceneFade.last.has("in_pipelines"),
		"faded in and measured: %s" % JSON.stringify(SceneFade.last))
	print("  fade: line %d frames, navy %d frames after the change, %s" % [line_frames, dark_after,
		JSON.stringify(SceneFade.last)])
	# the same scene again: its build was short, so no line
	SceneFade.change(self, path, "Setting up Practice Waters")
	f = SceneFade.running
	var shown := false
	frames = 0
	while is_instance_valid(f) and frames < 400:
		frames += 1
		shown = shown or f.label.visible
		await process_frame
	t.ok(not shown and not SceneFade.last.get("line_shown", true), "a short build last time: no line (%.0f ms)" % (SceneFade.build_s[path] * 1000.0))
	SceneFade.build_s.erase(path)
	SceneFade.change(self, path)
	f = SceneFade.running
	shown = false
	frames = 0
	while is_instance_valid(f) and frames < 400:
		frames += 1
		shown = shown or f.label.visible
		await process_frame
	t.ok(not shown, "no line given: none shown")
	unload_current_scene()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await process_frame
