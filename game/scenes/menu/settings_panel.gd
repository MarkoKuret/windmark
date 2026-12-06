class_name SettingsPanel
extends VBoxContainer
## The settings screen (menus.md §3): five short everyday sections of rows over a Settings object and Advanced,
## which holds what few players touch: the fine controls and graphics options and the key bindings. A change is written into the
## Settings at once and announced with `changed` (the owner applies it); close() saves the file.

signal changed(key: String)
signal closed

const SECTIONS := ["controls", "cameras", "hud", "graphics", "audio", "advanced"]
## the help line of the rows whose name does not say it all (menus.md §3); the others show none
const HELP := {
	"helm_mode": "Set and hold: a tap moves the helm and it stays. Hold to steer: it centres when you let go.",
	"stick_dead_zone": "Raise it if the boat steers on its own.",
	"keys_toggle": "Let fly, fine helm, rankings and camera boost. Toggle: press once for on, again for off.",
	"weather_helm": "On: the boat turns towards the wind as she heels, like a real boat.",
	"reduced_motion": "No camera shake, a level horizon.",
	"assist": "Laylines, rules hints and start numbers.",
	"hud_density": "How many numbers show.",
	"palette": "Rules colours in the HUD that you can tell apart.",
	"aa": "FXAA is cheaper, SMAA looks best.",
	"vsync": "No tearing.",
	"capture_preset": "A tall window for vertical clips.",
	"signals_volume": "Horns, beeps and penalties.",
	"tab": "LB and RB, or Page Up and Page Down, change the section.",
}
const TITLES := ["Controls", "Cameras", "HUD", "Graphics", "Audio", "Advanced"]
## the Reset section button's help line, by section (menus.md §3): what it puts back
const RESET_HELP := {
	"controls": "Back to the defaults.",
	"cameras": "Back to the defaults.",
	"hud": "Back to the defaults.",
	"graphics": "Back to this computer's defaults. The display stays.",
	"audio": "Back to the defaults.",
	"advanced": "Back to the defaults, the key bindings too.",
}
## the section tabs: SemiBold caps at this size with this side padding, so the six fit a page at 130 %
## UI scale in a 1280 x 800 window (menus.md §3)
const TAB_SIZE := MenuTheme.SMALL_SIZE + 2
const TAB_PAD := 6
## settings the game keeps but offers no row for (menus.md §3): the render scale stays on Auto and the onboard
## camera's heel follow on its default; Reset section in their old section still puts them back
const UNSHOWN := {"advanced": ["render_scale"], "cameras": ["heel_follow"]}
## the Reset section button: small, so the footer reads as Done with a quiet way to undo beside it
const RESET_SIZE := MenuTheme.SMALL_SIZE + 2

var settings: Settings
## inside the pause menu Esc is `pause_menu` (it resumes, menus.md §4); B still goes back
var esc_is_pause := false
var section := "controls"
var rows := {}
## the Bindings list's rows, action -> BindingRow (Controls section)
var binding_rows := {}
var tabs := {}
## the help line for the focused row (menus.md §3)
var help_label: Label
var _body: VBoxContainer
var _scroll: ScrollContainer
var _done: Button
var _reset: Button


func build(s: Settings) -> void:
	settings = s
	name = "Settings"
	add_theme_constant_override("separation", MenuTheme.SECTION_GAP)
	add_child(MenuTheme.heading("Settings"))
	var bar := HBoxContainer.new()
	bar.name = "Sections"
	bar.add_theme_constant_override("separation", MenuTheme.LIST_GAP)
	add_child(bar)
	for i in SECTIONS.size():
		var b := MenuTheme.button(TITLES[i], TAB_SIZE)
		b.name = TITLES[i]
		b.add_theme_font_override("font", MenuTheme.font(600, MenuTheme.LABEL_TRACKING, TAB_SIZE))
		for st in ["normal", "hover", "pressed", "focus", "hover_pressed", "disabled"]:
			var sb := (MenuTheme.theme().get_stylebox(st, "Button") as StyleBoxFlat).duplicate() as StyleBoxFlat
			sb.content_margin_left = TAB_PAD
			sb.content_margin_right = TAB_PAD
			b.add_theme_stylebox_override(st, sb)
		var sec: String = SECTIONS[i]
		b.pressed.connect(func() -> void: show_section(sec))
		b.focus_entered.connect(func() -> void: show_section(sec, false))
		bar.add_child(b)
		tabs[sec] = b
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_scroll)
	_body = MenuTheme.list()
	_body.name = "Rows"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	help_label = MenuTheme.help_label()
	help_label.name = "Help"
	add_child(help_label)
	# quiet at rest (small, muted): it throws something away, so it is red only once it has the focus (menus.md §4)
	_reset = MenuTheme.button("Reset section", RESET_SIZE, true, MenuTheme.ACTION_H)
	_reset.name = "Reset"
	_reset.add_theme_color_override("font_color", MenuTheme.MUTED)
	_reset.pressed.connect(func() -> void:
		reset_shown()
		show_section(section, false, true)  # the rows again, on the values the reset put back
		_reset.grab_focus())
	_done = MenuTheme.button("Done", MenuTheme.ACTION_SIZE)
	MenuTheme.set_primary(_done)
	_done.name = "Done"
	_done.pressed.connect(close)
	add_child(MenuTheme.footer([_reset], [_done]))
	show_section("controls", false)


func first_row() -> Control:
	return tabs[section]


## Shows a section's rows; `focus`: move the focus to its first row; `rebuild`: build the rows again even when the
## section already shows (after a reset).
func show_section(sec: String, focus := true, rebuild := false) -> void:
	if sec == section and _body.get_child_count() > 0 and not focus and not rebuild:
		_tab_style()
		return
	section = sec
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	rows.clear()
	binding_rows.clear()
	match sec:
		"controls":
			_controls()
		"advanced":
			_advanced()
		"cameras":
			_cameras()
		"hud":
			_hud()
		"graphics":
			_graphics()
		"audio":
			_audio()
	_tab_style()
	_scroll.scroll_vertical = 0
	if focus and _body.get_child_count() > 0:
		for c in _body.get_children():
			if c.focus_mode != Control.FOCUS_NONE:
				(c as Control).grab_focus()
				break


## The shown section: navy caps over a yellow underline; the others muted (menus.md §4).
func _tab_style() -> void:
	for sec in tabs:
		var b: Button = tabs[sec]
		var on: bool = sec == section
		var sb := MenuTheme.box(Color(0, 0, 0, 0), 0, 0, Vector2(TAB_PAD, 10))
		if on:
			sb.border_width_bottom = 4
			sb.border_color = MenuTheme.ACCENT
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_color_override("font_color", MenuTheme.NAVY if on else MenuTheme.MUTED)
		b.add_theme_color_override("font_hover_color", MenuTheme.NAVY)
		b.add_theme_color_override("font_focus_color", MenuTheme.NAVY)


func _row(r: MenuRow) -> void:
	r.help = HELP.get(r.key, "")
	rows[r.key] = r
	_body.add_child(r)
	r.changed.connect(func(v: Variant) -> void:
		settings.set(r.key, v)
		settings._clamp()
		changed.emit(r.key))


static func pct(v: float) -> String:
	return "%d %%" % roundi(v * 100.0)


## The Controls section (menus.md §3): the steering keys, the weather helm (a realism option) and the vibration.
## The stick dead zone, the held keys and the bindings are in Advanced.
func _controls() -> void:
	var s := settings
	_row(MenuRow.choice("Steering", "helm_mode", [0, 1], ["Set and hold", "Hold to steer"], s.helm_mode))
	_row(MenuRow.toggle("Weather helm", "weather_helm", s.weather_helm))
	_row(MenuRow.range_row("Vibration", "vibration", 0.0, 1.0, 0.1, s.vibration,
		func(v: float) -> String: return "Off" if v <= 0.0 else pct(v)))


## The Advanced section (menus.md §3): the fine controls and graphics options, then the key bindings.
func _advanced() -> void:
	var s := settings
	_row(MenuRow.range_row("Stick dead zone", "stick_dead_zone", 0.0, 0.30, 0.01, s.stick_dead_zone, pct))
	_row(MenuRow.choice("Held keys", "keys_toggle", [false, true], ["Hold", "Toggle"], s.keys_toggle))
	_row(MenuRow.range_row("Interface scale", "ui_scale", 0.8, 1.3, 0.05, s.ui_scale, pct))
	_row(MenuRow.choice("Colour-blind mode", "palette", ["standard", "deuteranopia", "protanopia", "tritanopia"],
		["Off", "Deuteranopia", "Protanopia", "Tritanopia"], s.palette))
	_row(MenuRow.choice("Anti-aliasing", "aa", Settings.AA_MODES, ["SMAA", "FXAA"], s.aa))
	_row(MenuRow.toggle("Vertical sync", "vsync", s.vsync))
	_row(MenuRow.choice("Frame rate limit", "fps_limit", [0, 30, 60, 90, 120, 144],
		["Off", "30", "60", "90", "120", "144"], s.fps_limit))
	# a developer tool: the row only in a debug build or with --dev (menus.md §1, §3)
	if BuildInfo.dev_tools():
		_row(MenuRow.choice("Capture preset", "capture_preset", Settings.CAPTURE_PRESETS, ["Off", "Portrait 9:16"],
			s.capture_preset))
	_body.add_child(MenuTheme.subheading("Key bindings", BindingRow.PAD.x))
	_bindings()


## Reset section (menus.md §3): the shown rows back to their defaults (this computer's for the graphics options;
## the display stays, Settings.RESET_KEEPS), and in Advanced the bindings too.
func reset_shown() -> void:
	var fresh := Settings.device_defaults()
	var keys: Array = rows.keys() + UNSHOWN.get(section, [])
	for k in keys:
		if not k in Settings.RESET_KEEPS:
			settings.set(k, fresh.get(k))
	for k in keys:
		changed.emit(k)
	if section == "advanced":
		reset_bindings()


## The key bindings (menus.md §3 Rebinding): the column heads, then a row per action of controls.md §3. Reset
## section in the footer puts them back.
func _bindings() -> void:
	# the column heads, laid out as a row's columns (the rows with a Key 3 are a little off, menus.md §3)
	var head := PanelContainer.new()
	head.name = "BindingHeads"
	head.add_theme_stylebox_override("panel", MenuTheme.box(Color(0, 0, 0, 0), 0, 2, Vector2(BindingRow.PAD.x, 2)))
	var hh := HBoxContainer.new()
	hh.add_theme_constant_override("separation", BindingRow.COL_GAP)
	head.add_child(hh)
	var spacer := Control.new()
	BindingRow.name_column(spacer)
	hh.add_child(spacer)
	var heads := []
	for t in ["Key 1", "Key 2", "Pad"]:
		var l := MenuTheme.caps(t, MenuTheme.SMALL_SIZE - 3, MenuTheme.MUTED)
		BindingRow.slot_column(l)
		hh.add_child(l)
		heads.append(l)
	head.resized.connect(func() -> void: BindingRow.fit_slots(head.size.x, heads))
	_body.add_child(head)
	binding_rows.clear()
	var snap := Bindings.snapshot()
	for action in Bindings.actions():
		var r := BindingRow.create(action)
		r.refresh(snap)
		r.rebound.connect(func(_a: String) -> void: _rebound())
		_body.add_child(r)
		binding_rows[action] = r


func _rebound() -> void:
	settings.bindings = Bindings.overrides()
	var snap := Bindings.snapshot()
	for a in binding_rows:
		(binding_rows[a] as BindingRow).refresh(snap)
	changed.emit("bindings")


## Every action back to the defaults of controls.md §3 (menus.md §3).
func reset_bindings() -> void:
	settings.bindings = {}
	settings.apply_bindings()
	_rebound()


## A binding row is listening for a new binding.
func listening() -> bool:
	for a in binding_rows:
		if (binding_rows[a] as BindingRow).listening:
			return true
	return false


func _cameras() -> void:
	var s := settings
	_row(MenuRow.range_row("Camera speed", "camera_speed", 0.25, 3.0, 0.25, s.camera_speed,
		func(v: float) -> String: return "× %.2f" % v))
	_row(MenuRow.toggle("Invert left and right", "invert_x", s.invert_x))
	_row(MenuRow.toggle("Invert up and down", "invert_y", s.invert_y))
	_row(MenuRow.toggle("Reduced motion", "reduced_motion", s.reduced_motion))


func _hud() -> void:
	var s := settings
	_row(MenuRow.choice("Assists", "assist", [0, 1, 2], ["Full", "Standard", "Minimal"], s.assist))
	_row(MenuRow.choice("Instruments", "hud_density", [-1, 0, 1, 2], ["Auto", "Glance", "Race", "Data"],
		s.hud_density))


func _graphics() -> void:
	var s := settings
	_row(MenuRow.choice("Quality", "quality", [0, 1, 2], ["Low", "Medium", "High"], s.quality))
	_row(MenuRow.choice("Display", "fullscreen", [false, true], ["Windowed", "Fullscreen"], s.fullscreen))


func _audio() -> void:
	var s := settings
	for e in [["Master", "master_volume"], ["Effects", "effects_volume"], ["Signals", "signals_volume"],
			["Ambience", "ambience_volume"], ["Interface", "interface_volume"]]:
		_row(MenuRow.range_row(e[0], e[1], 0.0, 1.0, 0.05, s.get(e[1]), pct))


## An action's name in plain words (menus.md §3 Rebinding, ActionNames): "camera_orbit_drag" -> "Turn the camera (drag)".
static func action_name(action: String) -> String:
	return ActionNames.of(action)


## The bindings of an action in the live input map, keys and mouse first, then the gamepad.
static func binding_text(action: String) -> String:
	if not InputMap.has_action(action):
		return "Not bound"
	var all := Bindings.slots(action).filter(func(x: Array) -> bool: return not x.is_empty()).map(
		func(x: Array) -> String: return Bindings.text(x))
	return "Not bound" if all.is_empty() else "  ·  ".join(all)


func _input(e: InputEvent) -> void:
	if not is_visible_in_tree() or listening():
		return
	var dir := 0
	if e is InputEventJoypadButton and e.pressed:
		var b := (e as InputEventJoypadButton).button_index
		dir = -1 if b == JOY_BUTTON_LEFT_SHOULDER else (1 if b == JOY_BUTTON_RIGHT_SHOULDER else 0)
	elif e is InputEventKey and e.pressed and not e.echo:
		var k := (e as InputEventKey).keycode
		dir = -1 if k == KEY_PAGEUP else (1 if k == KEY_PAGEDOWN else 0)
	if dir != 0:
		var i := posmod(SECTIONS.find(section) + dir, SECTIONS.size())
		show_section(SECTIONS[i])
		get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void:
	if is_visible_in_tree() and not listening() and e.is_action_pressed("ui_cancel") and not (esc_is_pause and e.is_action("pause_menu")):
		get_viewport().set_input_as_handled()
		close()


## The help line follows the focus (menus.md §3).
func _process(_dt: float) -> void:
	if help_label == null or not is_visible_in_tree():
		return
	help_label.text = help_for(get_viewport().gui_get_focus_owner())


## The help line of a focused control: a row's or binding's own, a tab's or a button's.
func help_for(c: Control) -> String:
	if c == null or not is_ancestor_of(c):
		return ""
	if c is MenuRow or c is BindingRow:
		return c.help
	if tabs.values().has(c):
		return HELP["tab"]
	if c == _reset:
		return RESET_HELP.get(section, "")
	return HELP.get(str(c.name), "")


## Saves the settings and hands back.
func close() -> void:
	settings.save_file()
	closed.emit()
