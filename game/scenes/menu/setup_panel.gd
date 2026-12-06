class_name SetupPanel
extends VBoxContainer
## The race and free sail setup (menus.md §1.1): one page walked in steps, Boat, Venue, Race, Start (free sail:
## Boat, Venue, Set sail), with a step bar as its header, the step's rows in a body that scrolls (the race card,
## briefing and course map or venue chart, beside them on the wide steps), and Back and the step's one primary
## action (Next, or Start race / Set sail on the last step) in a footer that does not. write() fills a GameSetup.
## The Weather row offers the venue's modes (Typical, Surprise, Custom: `local`, `random`, `custom`); the Custom
## rows (wind speed, wind from, shifts, gusts) show in Custom only. The Time of day and Sky rows (the light) follow
## them and always show a real value, the venue's own until the player picks another; a Surprise hides them (the
## seed draws the light).

signal start_pressed
## Back on the first step: the page closes to the menu
signal closed
signal step_changed(step: int)
## the class or the sail number changed (the showcase boat of menus.md §4.1 follows)
signal boat_changed(class_id: String, livery: String)

## the preview goes under the rows when the page is narrower than this, logical px (menus.md §1.1)
const TWO_COLUMNS_MIN := 760.0
## the page's width on the Boat step (narrow, menus.md §1) and the most a wide page takes, logical px
const NARROW_W := 540.0
const WIDE_MAX := 980.0
## the steps of a race and of a free sail (menus.md §1.1), and their names on the step bar
const STEPS_RACE := ["boat", "venue", "race", "start"]
const STEPS_FREE := ["boat", "venue", "sail"]
const STEP_NAMES := {"boat": "Boat", "venue": "Venue", "race": "Race", "start": "Start", "sail": "Set sail"}
## the Custom weather rows, shown in Custom only (menus.md §1)
const CUSTOM_ROWS := ["wind_kn", "wind_from_deg", "shift", "gusts"]
## the light rows (menus.md §1): GameSetup.light_time (-1: the venue's) and light_conditions ("": the venue's)
const LIGHT_ROWS := ["light_time", "light_conditions"]
const SKY_CHOICES := ["clear", "fair", "hazy", "overcast"]
## the chart's height as a share of its width, the same on every step (menus.md §1.1.1)
const CHART_ASPECT := 0.8
## the preview column's width against the rows' (menus.md §1.1): the chart leads the page
const PREVIEW_SHARE := 1.35
## the rows of each step, in order (menus.md §1.1); the Custom rows follow the Weather row
const STEP_ROWS := {
	"boat": ["class_id", "livery"],
	"venue": ["venue", "course"],
	"race": ["fleet_size", "ai_level", "weather", "wind_kn", "wind_from_deg", "shift", "gusts", "light_time",
		"light_conditions"],
	"start": [],
	"sail": ["weather", "wind_kn", "wind_from_deg", "shift", "gusts", "light_time", "light_conditions"],
}

var mode := "race"
var rows := {}
## the steps of this mode and the one shown
var steps: Array = STEPS_RACE
var step := 0
## the footer: Back, Next (every step but the last) and Start race / Set sail (the last step)
var back_button: Button
var next_button: Button
var start_button: Button
## the step bar's buttons, one per step
var step_buttons: Array[Button] = []

## the race card's briefing (a race only, menus.md §1.3): its box and the [label, value] lines
var briefing: PanelContainer
var briefing_grid: GridContainer
## the race card's preview: the course map (the venue chart on the Venue step) with its caption (laps and legs)
var course_map: CourseMap
## the Boat step's character line and key numbers, the Venue step's character line, the Start step's summary
## the fleet line-up (menus.md §1.1): every class at one scale, the chosen one marked
var lineup: ClassLineup
var facts: GridContainer
## the Boat step's character line under the picker (menus.md §1.1, key class.character.<id>)
var character: Label
var summary: GridContainer
var body: BoxContainer
var scroll: ScrollContainer
var _note: Label
var _course_head: Label
var _rows_box: VBoxContainer
var _preview: VBoxContainer
var _classes := []
var _venues := []
## the race seed the setup shows the briefing for and Start passes on (menus.md §1): drawn when it is built
var race_seed := 0
var _tide_cache := {}
## the light picks (remembered; kept while a Surprise hides the rows): light_time (-1: the venue's own hour) and
## light_conditions ("": the venue's own)
var _light_keep := {"light_time": -1.0, "light_conditions": ""}
var _looks := {}
var _fact_values := {}


## `last`: the last setup (GameSetup fields) to start from.
func build(race: bool, last: Dictionary) -> void:
	mode = "race" if race else "free"
	steps = STEPS_RACE if race else STEPS_FREE
	name = "QuickRace" if race else "FreeSail"
	race_seed = draw_seed()
	add_theme_constant_override("separation", MenuTheme.LIST_GAP)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_step_bar()
	add_child(MenuTheme.gap(MenuTheme.SECTION_GAP - 2))
	scroll = ScrollContainer.new()
	scroll.name = "Body"
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	body = BoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL  # the chart grows into the room a tall window gives
	body.add_theme_constant_override("separation", 24)
	scroll.add_child(body)
	_rows_box = MenuTheme.list()
	_rows_box.name = "Rows"
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.size_flags_stretch_ratio = 1.0
	body.add_child(_rows_box)
	var g := GameSetup.new()
	_classes = MenuData.classes()
	_venues = MenuData.venues()
	var cls: String = last.get("class_id", g.class_id)
	var ven: String = last.get("venue", g.venue)
	# the Boat step: the class picker, its character and key numbers, the sail number (menus.md §1.1)
	_add(MenuRow.picker("class_id", MenuData.ids(_classes), MenuData.names(_classes),
		_pick(MenuData.ids(_classes), cls)))
	character = MenuTheme.label("", MenuTheme.ROW_SIZE - 2, MenuTheme.MUTED, 500)
	character.name = "Character"
	character.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	character.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows_box.add_child(_padded(character, 2, 0))
	lineup = ClassLineup.new()
	lineup.name = "Lineup"
	lineup.set_classes(MenuData.ids(_classes), str(rows["class_id"].value))
	lineup.picked.connect(func(id: String) -> void: rows["class_id"].set_value(id, true))
	_rows_box.add_child(_padded(lineup, 0, 2))
	facts = GridContainer.new()
	facts.name = "Facts"
	facts.columns = 2
	facts.add_theme_constant_override("h_separation", 24)
	facts.add_theme_constant_override("v_separation", 10)
	for f in [["length", "Length"], ["sail_area", "Sail area"], ["crew", "Crew"], ["kite", "Kite"]]:
		var v := VBoxContainer.new()
		v.name = "Fact_" + f[0]
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 0)
		v.add_child(MenuTheme.caps(f[1], MenuTheme.SMALL_SIZE - 2, MenuTheme.MUTED))
		var val := MenuTheme.label("", MenuTheme.ROW_SIZE + 4, MenuTheme.NAVY, 600)
		val.name = "Value"
		v.add_child(val)
		_fact_values[f[0]] = val
		facts.add_child(v)
	_rows_box.add_child(_padded(facts, 4, 14))
	var lv := MenuData.liveries(str(rows["class_id"].value))
	# the player's boat: sail number and name (menus.md §1; every boat wears the class livery)
	_add(MenuRow.choice("Sail number", "livery", MenuData.ids(lv), MenuData.names(lv),
		_pick(MenuData.ids(lv), str(last.get("livery", g.livery)))))
	# the Venue step: the venue picker, its character, the course (menus.md §1.1)
	_add(MenuRow.picker("venue", MenuData.ids(_venues), MenuData.names(_venues), _pick(MenuData.ids(_venues), ven)))
	if race:
		# the Course row: its name as a small heading over it, so a long course name has the row's whole width
		_course_head = MenuTheme.subheading("Course", MenuTheme.ROW_PAD.x)
		_course_head.name = "CourseHead"
		_rows_box.add_child(_course_head)
		# left-aligned under its heading (menus.md §1.1)
		_add(MenuRow.left_choice("course", [], [], last.get("course", g.course)))
		rows["course"]._value.add_theme_font_size_override("font_size", MenuTheme.ROW_SIZE - 2)
		_add(MenuRow.range_row("Fleet", "fleet_size", 2, 40, 1, float(last.get("fleet_size", g.fleet_size)),
			func(v: float) -> String: return "%d boats" % int(v)))
		_add(MenuRow.choice("AI level", "ai_level", MenuData.AI_LEVELS, MenuData.AI_NAMES,
			CoreSimSource.ai_level_name(last.get("ai_level", g.ai_level))))
	var vi := MenuData.venue_info(str(rows["venue"].value))
	var modes := VenueWeather.modes(vi)
	var cd := VenueWeather.custom_defaults(vi)
	_add(MenuRow.choice(Strings.t("weather.label"), "weather", modes, _mode_names(modes),
		_pick(modes, str(last.get("weather", g.weather)))))
	_add(MenuRow.range_row(Strings.t("weather.wind_speed"), "wind_kn", 4, 25, 1,
		float(last.get("wind_kn", cd["kn"])), func(v: float) -> String: return "%d kn" % int(v)))
	_add(MenuRow.range_row(Strings.t("weather.wind_from"), "wind_from_deg", 0, 355, 5,
		float(last.get("wind_from_deg", cd["from_deg"])),
		func(v: float) -> String: return "%03d°  %s" % [int(v), _compass(v)]))
	_add(MenuRow.choice(Strings.t("weather.shifts"), "shift", VenueWeather.SHIFTS,
		VenueWeather.SHIFTS.map(func(s: String) -> String: return Strings.t("weather.shifts." + s)),
		_pick(VenueWeather.SHIFTS, str(last.get("shift", cd["shift"])))))
	_add(MenuRow.choice(Strings.t("weather.gusts"), "gusts", VenueWeather.GUSTS,
		VenueWeather.GUSTS.map(func(s: String) -> String: return Strings.t(VenueWeather.GUST_NAMES[s])),
		_pick(VenueWeather.GUSTS, str(last.get("gusts", cd["gusts"])))))
	_light_keep = light_from(last, str(rows["venue"].value), "local")
	var tv := time_choices(str(rows["venue"].value))
	var li := light_resolved()
	_add(MenuRow.choice(Strings.t("light.time"), "light_time", tv, time_names(tv), _time_in(tv, li["hour"])))
	_add(MenuRow.choice(Strings.t("light.sky"), "light_conditions", SKY_CHOICES, sky_names(), li["conditions"]))
	for k in LIGHT_ROWS:
		var key: String = k
		rows[key].changed.connect(func(v: Variant) -> void: _light_keep[key] = _light_pick(key, v))
	# the Start step's summary (menus.md §1.1)
	summary = GridContainer.new()
	summary.name = "Summary"
	# each line a small caps label over its value, as the Boat step's key numbers: the value has the column's
	# whole width, so none wraps (menus.md §1.1)
	summary.columns = 1
	summary.add_theme_constant_override("v_separation", 0)
	var sp := _padded(summary, 4, 8)
	sp.add_theme_constant_override("margin_right", 0)  # the value may run to the column's edge
	_rows_box.add_child(sp)
	rows["class_id"].changed.connect(func(_v: Variant) -> void: _class_changed())
	rows["livery"].changed.connect(func(_v: Variant) -> void:
		boat_changed.emit(str(rows["class_id"].value), str(rows["livery"].value)))
	rows["venue"].changed.connect(func(_v: Variant) -> void: _venue_changed())
	rows["weather"].changed.connect(func(_v: Variant) -> void: _refresh_weather())
	for k in ["class_id", "venue"]:
		rows[k].accepted.connect(next)
	_build_preview(race)
	for k in rows:
		rows[k].changed.connect(func(_v: Variant) -> void: refresh_preview())
	# the footer (menus.md §1.1, §4): Back on the left, Next or the start on the right, and under it the reason
	# the player cannot go on
	add_child(MenuTheme.gap())
	back_button = MenuTheme.button("Back", MenuTheme.ACTION_SIZE)
	back_button.name = "Back"
	back_button.custom_minimum_size = Vector2(130, MenuTheme.ITEM_H)
	back_button.pressed.connect(back)
	next_button = MenuTheme.button("Next", MenuTheme.ITEM_SIZE)
	next_button.name = "Next"
	next_button.custom_minimum_size = Vector2(220, MenuTheme.ITEM_H)
	next_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuTheme.set_primary(next_button)
	next_button.pressed.connect(next)
	start_button = MenuTheme.button("Start race" if race else "Set sail", MenuTheme.ITEM_SIZE)
	start_button.name = "Start"
	start_button.custom_minimum_size = Vector2(280, MenuTheme.ITEM_H)
	start_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuTheme.set_primary(start_button)
	start_button.pressed.connect(func() -> void: start_pressed.emit())
	add_child(MenuTheme.footer([back_button], [next_button, start_button]))
	_note = MenuTheme.label("", MenuTheme.SMALL_SIZE, MenuTheme.SIGNAL)
	_note.name = "Note"
	add_child(_note)
	for b in [next_button, start_button]:
		b.focus_neighbor_bottom = b.get_path_to(b)
		b.focus_neighbor_left = b.get_path_to(back_button)
		b.focus_neighbor_right = b.get_path_to(b)
	back_button.focus_neighbor_bottom = back_button.get_path_to(back_button)
	back_button.focus_neighbor_left = back_button.get_path_to(back_button)
	_refresh_class()
	_refresh_weather()
	_refresh_courses()
	resized.connect(_layout)
	_rows_box.minimum_size_changed.connect(_fit_height)
	_layout()
	go(0)


## The step bar (menus.md §1.1): `1 BOAT  2 VENUE  3 RACE  4 START`, the current step on a yellow bar, the steps done
## navy (a click goes back to one), the steps ahead muted.
func _build_step_bar() -> void:
	var bar := HBoxContainer.new()
	bar.name = "Steps"
	bar.add_theme_constant_override("separation", 6)
	add_child(bar)
	for i in steps.size():
		var b := Button.new()
		b.name = "Step_" + steps[i]
		b.text = "%d  %s" % [i + 1, String(STEP_NAMES[steps[i]]).to_upper()]
		b.add_theme_font_override("font", MenuTheme.font(600, MenuTheme.LABEL_TRACKING, MenuTheme.SMALL_SIZE + 2))
		b.add_theme_font_size_override("font_size", MenuTheme.SMALL_SIZE + 2)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 34)
		var at := i
		b.pressed.connect(func() -> void:
			if at < step:
				go(at)
				first_row().grab_focus())
		bar.add_child(b)
		step_buttons.append(b)


func _style_steps() -> void:
	for i in step_buttons.size():
		var b := step_buttons[i]
		var pad := Vector2(12, 4)
		var on := i == step
		var done := i < step
		var fill := MenuTheme.ACCENT if on else Color(0, 0, 0, 0)
		b.add_theme_stylebox_override("normal", MenuTheme.box(fill, 0, 2, pad))
		b.add_theme_stylebox_override("hover", MenuTheme.box(fill if on else (MenuTheme.HOVER_FILL if done
			else Color(0, 0, 0, 0)), 0, 2, pad))
		b.add_theme_stylebox_override("pressed", MenuTheme.box(fill, 0, 2, pad))
		b.add_theme_stylebox_override("disabled", MenuTheme.box(fill, 0, 2, pad))
		var col := MenuTheme.NAVY if (on or done) else Color(MenuTheme.MUTED, 0.8)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color",
				"font_disabled_color"]:
			b.add_theme_color_override(c, col)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if done else Control.CURSOR_ARROW


## The step shown: its id (menus.md §1.1).
func step_id() -> String:
	return steps[step]


func is_last_step() -> bool:
	return step == steps.size() - 1


## The page's width on this step: narrow on the Boat step (the stage shows the boat), wide otherwise (menus.md §1).
func narrow_page() -> bool:
	return step_id() == "boat"


## Shows a step: its rows, the preview beside them, the footer's primary action.
func go(i: int) -> void:
	step = clampi(i, 0, steps.size() - 1)
	var id := step_id()
	var shown: Array = STEP_ROWS[id]
	for k in rows:
		rows[k].visible = shown.has(k)
	lineup.get_parent().visible = id == "boat"
	character.get_parent().visible = id == "boat"
	facts.get_parent().visible = id == "boat"
	if _course_head != null:
		_course_head.visible = id == "venue"
	summary.get_parent().visible = id in ["start", "sail"]
	_preview.visible = id != "boat"
	# the chart keeps one size and one framing on every step; the Boat step's page hugs its content
	scroll.custom_minimum_size = Vector2.ZERO
	scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if narrow_page() else Control.SIZE_EXPAND_FILL
	size_flags_vertical = scroll.size_flags_vertical
	_fit_height()
	next_button.visible = not is_last_step()
	start_button.visible = is_last_step()
	_style_steps()
	_refresh_weather()
	_refresh_courses()
	refresh_preview()
	refresh_summary()
	scroll.scroll_vertical = 0
	step_changed.emit(step)


## On the narrow Boat step the body is as tall as its rows (the page hugs its content, menus.md §1); the other
## steps fill the page and scroll.
func _fit_height() -> void:
	if not narrow_page() or scroll == null:
		return
	var h := _rows_box.get_combined_minimum_size().y
	if absf(scroll.custom_minimum_size.y - h) > 0.5:
		scroll.custom_minimum_size = Vector2(0, h)


## The focus for the step: the picker, the first row, or the primary action when the step has no row (Start).
func first_row() -> Control:
	for r in _rows_box.get_children():
		if r is MenuRow and r.visible:
			return r
	return primary()


## The step's primary action: Next, or Start race / Set sail on the last step.
func primary() -> Button:
	return start_button if is_last_step() else next_button


## Next (menus.md §1.1): the next step, when the player can go on.
func next() -> void:
	if is_last_step():
		if can_start():
			start_pressed.emit()
		return
	if next_button.disabled:
		return
	go(step + 1)
	first_row().grab_focus()


## Back (menus.md §1.1): the step before, or the menu from the first.
func back() -> void:
	if step == 0:
		closed.emit()
		return
	go(step - 1)
	first_row().grab_focus()


## Rows beside the preview, or the preview under the rows on a narrow page (menus.md §1.1).
func _layout() -> void:
	if body == null:
		return
	var narrow := size.x > 0.0 and size.x < TWO_COLUMNS_MIN
	if body.vertical != narrow:
		body.vertical = narrow


func _build_preview(race: bool) -> void:
	_preview = VBoxContainer.new()
	_preview.name = "Preview"
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.add_theme_constant_override("separation", 10)
	_preview.size_flags_stretch_ratio = PREVIEW_SHARE  # the chart is the larger half of the page
	body.add_child(_preview)
	course_map = CourseMap.new()
	course_map.name = "CourseMap"
	course_map.custom_minimum_size = Vector2(300, 300 * CHART_ASPECT)
	course_map.resized.connect(_fit_chart)
	_preview.add_child(course_map)
	if race:
		_build_briefing(_preview)


## The preview column's parts in order, by node name (the chart over the briefing, menus.md §1.1).
func preview_order() -> Array:
	var out := []
	for c in _preview.get_children():
		out.append(str(c.name))
	return out


## The chart keeps its shape: its height follows its width (menus.md §1.1.1), whatever the column gives it.
func _fit_chart() -> void:
	var h := roundf(course_map.size.x * CHART_ASPECT)
	if absf(course_map.custom_minimum_size.y - h) > 0.5:
		course_map.custom_minimum_size = Vector2(300, h)


## The briefing under the chart (menus.md §1.3): plain lines on the cloth, no box and no header (the picker names
## the venue), the labels muted and the values navy, one line each; the Tip may wrap.
func _build_briefing(parent: Control) -> void:
	briefing = PanelContainer.new()
	briefing.name = "Briefing"
	briefing.add_theme_stylebox_override("panel", MenuTheme.box(Color(0, 0, 0, 0), 0, 0, Vector2(2, 0)))
	parent.add_child(briefing)
	briefing_grid = GridContainer.new()
	briefing_grid.name = "BriefingLines"
	briefing_grid.columns = 2
	briefing_grid.add_theme_constant_override("h_separation", 14)
	briefing_grid.add_theme_constant_override("v_separation", 2)
	briefing.add_child(briefing_grid)


## The Time of day row's values for a venue (menus.md §1): its race window in 30 min steps, with the venue's own
## hour among them (added in its place when it is off the steps).
static func time_choices(venue: String) -> Array:
	var look := VenueLook.load_venue(venue)
	var w := look.race_window
	var out: Array = []
	var n := int(floor((w.y - w.x) / VenueLook.RANDOM_STEP_H + 1e-6))
	for i in n + 1:
		out.append(w.x + VenueLook.RANDOM_STEP_H * i)
	if _time_at(out, look.time) < 0:
		out.append(look.time)
		out.sort()
	return out


## The index of hour `h` in `vals`, -1 when it is not there.
static func _time_at(vals: Array, h: float) -> int:
	for i in vals.size():
		if absf(float(vals[i]) - h) < 1e-4:
			return i
	return -1


## The entry of `vals` that is hour `h` (the row's value must be the list's own), `h` when it is not there.
static func _time_in(vals: Array, h: float) -> float:
	var i := _time_at(vals, h)
	return float(vals[i]) if i >= 0 else h


static func time_names(vals: Array) -> Array:
	return vals.map(func(h: float) -> String: return Daylight.hour_text(h))


static func sky_names() -> Array:
	return SKY_CHOICES.map(func(c: String) -> String: return Strings.t("light.sky." + c))


## The light picks of a remembered setup on a venue, as {light_time, light_conditions}: a time the venue's window
## lacks, or unknown conditions, give the venue's (-1, ""); Random weather always the venue's (the seed decides).
static func light_from(last: Dictionary, venue: String, weather: String) -> Dictionary:
	var out := {"light_time": -1.0, "light_conditions": ""}
	if weather == "random":
		return out
	var lt: Variant = last.get("light_time", -1.0)
	if typeof(lt) in [TYPE_INT, TYPE_FLOAT]:
		var i := _time_at(time_choices(venue), float(lt))
		if i >= 0:
			out["light_time"] = float(lt)
	var lc := str(last.get("light_conditions", ""))
	if SKY_CHOICES.has(lc):
		out["light_conditions"] = lc
	return out


func _look() -> VenueLook:
	var venue := str(rows["venue"].value)
	if not _looks.has(venue):
		_looks[venue] = VenueLook.load_venue(venue)
	return _looks[venue]


## What a light row's value is kept as: the venue's own hour or sky is kept as -1 or "" (the venue's, so it
## follows the venue when the player moves on), anything else as picked.
func _light_pick(key: String, v: Variant) -> Variant:
	var look := _look()
	if key == "light_time":
		return -1.0 if absf(float(v) - look.time) < 1e-4 else float(v)
	return "" if str(v) == look.conditions else str(v)


## The light the race will have (the rows' values, the summary's Light line): {hour, conditions}, the venue's own
## where the player has not picked.
func light_resolved() -> Dictionary:
	var look := _look()
	var h := float(_light_keep["light_time"])
	var c := str(_light_keep["light_conditions"])
	return {"hour": h if h >= 0.0 else look.time, "conditions": c if c != "" else look.conditions}


## The Time of day and Sky rows: hidden in a Surprise (the seed draws the light), else the venue's list on the kept
## picks, the venue's own hour and sky where there is none (a kept time the venue's window lacks: the venue's own).
func _refresh_light() -> void:
	if not rows.has("light_time"):
		return
	var shown: Array = STEP_ROWS[step_id()]
	var random := str(rows["weather"].value) == "random"
	for k in LIGHT_ROWS:
		rows[k].visible = not random and shown.has(k)
	var tv := time_choices(str(rows["venue"].value))
	_light_keep = light_from(_light_keep, str(rows["venue"].value), "local")
	var li := light_resolved()
	rows["light_time"].set_choices(tv, time_names(tv))
	rows["light_time"].set_value(_time_in(tv, li["hour"]))
	rows["light_conditions"].set_choices(SKY_CHOICES, sky_names())
	rows["light_conditions"].set_value(li["conditions"])


## The current Custom picks: {kn, from_deg, shift, gusts}.
func custom_picks() -> Dictionary:
	return {"kn": float(rows["wind_kn"].value), "from_deg": float(rows["wind_from_deg"].value),
		"shift": str(rows["shift"].value), "gusts": str(rows["gusts"].value)}


## A new non-zero race seed from the clock (menus.md §1).
static func draw_seed() -> int:
	return 1 + (Time.get_ticks_usec() ^ int(Time.get_unix_time_from_system() * 1000.0)) % 2000000000


## The briefing for the rows (menus.md §1.3): the venue, the weather mode, the Custom picks, the course's timing and,
## at a tidal venue, the tide the setup's race seed gives at the start signal.
func briefing_lines() -> Array:
	var vi := MenuData.venue_info(str(rows["venue"].value))
	if vi.is_empty():
		return []
	return VenueWeather.lines(vi, str(rows["weather"].value), custom_picks(), _timing(vi))


## The briefing as text, one line per entry, label and value separated by a tab (tests).
func briefing_text() -> String:
	var vi := MenuData.venue_info(str(rows["venue"].value))
	if vi.is_empty():
		return ""
	var parts := PackedStringArray()
	for l in briefing_lines():
		parts.append("%s\t%s" % [l[0], l[1]])
	return "\n".join(parts)


func _timing(vi: Dictionary) -> Dictionary:
	var tm := VenueWeather.timing(_course_doc() if mode == "race" else {})
	if vi.get("conditions", {}).get("tide", {}).is_empty():
		return tm
	var venue := str(rows["venue"].value)
	var course := str(rows["course"].value) if mode == "race" and not _course_doc().is_empty() else ""
	var key := "%s|%s|%d" % [venue, course, race_seed]
	if not _tide_cache.has(key):
		# the tide's phase is the same in Local and Custom (race.md §2.1): resolve Local for the setup's seed
		var r := CoreSimSource.resolve_settings({"race_seed": race_seed, "weather": 0}, venue, course)
		_tide_cache[key] = null if r.is_empty() else VenueWeather.tide_at_gun(r, float(tm["t_gun"]))
	if _tide_cache[key] != null:
		tm["tide_factor"] = _tide_cache[key]
	return tm


func _course_doc() -> Dictionary:
	if mode == "free":
		return MenuData.course_file(free_course())
	if not rows.has("course") or rows["course"].value == null:
		return {}
	var cid := str(rows["course"].value)
	return MenuData.course_file(cid) if rows["course"].choices.has(cid) else {}


func refresh_briefing() -> void:
	if briefing == null:
		return
	for c in briefing_grid.get_children():
		briefing_grid.remove_child(c)
		c.queue_free()
	for l in briefing_lines():
		var k := MenuTheme.label(str(l[0]), MenuTheme.SMALL_SIZE, MenuTheme.MUTED, 500)
		k.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		briefing_grid.add_child(k)
		var val := MenuTheme.label(str(l[1]), MenuTheme.SMALL_SIZE, MenuTheme.NAVY, 600)
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		val.custom_minimum_size = Vector2(120, 0)
		briefing_grid.add_child(val)


## The wind the course map shows (menus.md §1.1.1): Local the venue's typical direction and the middle of its
## range, Custom the chosen values, Random the typical direction with no arrow; [from_deg, kn, shown].
func map_wind() -> Array:
	var vi := MenuData.venue_info(str(rows["venue"].value))
	var wmode := str(rows["weather"].value)
	if wmode == "custom" or vi.is_empty() or not vi.get("has_conditions", false):
		return [float(rows["wind_from_deg"].value), float(rows["wind_kn"].value), true]
	var c: Dictionary = vi["conditions"]
	var mid: float = 0.5 * (c["speed"][0] + c["speed"][1]) / VenueWeather.KNOT
	return [rad_to_deg(c["from"]), mid, wmode == "local"]


## The chart, its caption and the briefing from the rows (menus.md §1.1.1): the course in its surroundings, the
## same framing on every step (the venue's whole extent when there is no course).
func refresh_preview() -> void:
	if course_map == null:
		return
	var c := _course_doc()
	var mw := map_wind()
	var shapes := MenuData.venue_shapes(str(rows["venue"].value))
	var frame := CourseMap.course_frame(CourseMap.resolve(c, deg_to_rad(mw[0])), shapes["bounds"])
	course_map.caption = course_caption()
	course_map.show_course(c, mw[0], mw[1], mw[2], shapes["land"], frame)
	refresh_briefing()


## The map's caption: the course's laps and legs (`2 laps, 6 legs`), the legs alone when the course's name already
## says the laps (`Windward-leeward, 2 laps`: `6 legs`, menus.md §1.1.1); "" without a course.
func course_caption() -> String:
	var c := _course_doc()
	if c.is_empty():
		return ""
	return caption_for(c)


static func caption_for(c: Dictionary) -> String:
	var ll := CourseMap.laps_legs(c)
	var laps := "%d %s" % [ll.x, "lap" if ll.x == 1 else "laps"]
	var legs := "%d %s" % [ll.y, "leg" if ll.y == 1 else "legs"]
	if str(c.get("name", "")).to_lower().contains(laps):
		return legs
	return "%s, %s" % [laps, legs]


## The course free sail lays (menus.md §1.1): the venue's first course for the class (the first the race's Course
## row offers), "" when the venue has none for it (free sail on empty water).
func free_course() -> String:
	var list := MenuData.courses(str(rows["venue"].value), str(rows["class_id"].value))
	return str(list[0]["id"]) if not list.is_empty() else ""


## The Duration line (menus.md §1.1): the winner's expected time on the course for the class, over the venue's wind
## range (Typical and Surprise) or at the Custom speed; "" without a course.
func duration_text() -> String:
	var c := _course_doc()
	if c.is_empty():
		return ""
	var cls := str(rows["class_id"].value)
	var vi := MenuData.venue_info(str(rows["venue"].value))
	if str(rows["weather"].value) == "custom" or vi.is_empty() or not vi.get("has_conditions", false):
		var kn := float(rows["wind_kn"].value)
		return RaceEstimate.text(c, cls, kn, kn, deg_to_rad(float(rows["wind_from_deg"].value)))
	var cd: Dictionary = vi["conditions"]
	return RaceEstimate.text(c, cls, float(cd["speed"][0]) / VenueWeather.KNOT, float(cd["speed"][1]) / VenueWeather.KNOT,
		float(cd["from"]))


## The Start step's summary lines (menus.md §1.1), [label, value].
func summary_lines() -> Array:
	var out := []
	out.append(["Boat", MenuData.name_of(_classes, str(rows["class_id"].value))])
	out.append(["Venue", MenuData.name_of(_venues, str(rows["venue"].value))])
	if mode == "race":
		out.append(["Course", rows["course"].value_text() if not _course_doc().is_empty() else "None"])
		var dur := duration_text()
		if dur != "":
			out.append([Strings.t("summary.duration"), dur])
		out.append(["Fleet", "%s · %s" % [rows["fleet_size"].value_text(), rows["ai_level"].value_text()]])
	else:
		var fc := free_course()
		var list := MenuData.courses(str(rows["venue"].value), str(rows["class_id"].value))
		out.append(["Course", MenuData.name_of(list, fc) if fc != "" else "None, open water"])
	var wmode := str(rows["weather"].value)
	out.append([Strings.t("weather.label"), rows["weather"].value_text()])
	if wmode == "custom":
		# the Custom picks on their own lines, with the rows' names (menus.md §1.1)
		out.append([Strings.t("summary.wind"), Strings.t("briefing.line.wind_one", {"v": int(rows["wind_kn"].value),
			"point": _compass(float(rows["wind_from_deg"].value))})])
		out.append([Strings.t("weather.shifts"), rows["shift"].value_text()])
		out.append([Strings.t("weather.gusts"), rows["gusts"].value_text()])
	# the light the session will have; a Surprise does not say
	if wmode != "random":
		var li := light_resolved()
		out.append([Strings.t("light.label"), Strings.t("light.line",
			{"time": Daylight.hour_text(li["hour"]), "sky": Strings.t("light.sky_word." + str(li["conditions"]))})])
	return out


func refresh_summary() -> void:
	if summary == null or not summary.get_parent().visible:
		return
	for c in summary.get_children():
		summary.remove_child(c)
		c.queue_free()
	var first := true
	for l in summary_lines():
		var k := MenuTheme.caps(str(l[0]), MenuTheme.SMALL_SIZE - 2, MenuTheme.MUTED)
		if not first:
			k.custom_minimum_size = Vector2(0, 26)
			k.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		first = false
		summary.add_child(k)
		var v := MenuTheme.label(str(l[1]), MenuTheme.ROW_SIZE - 2, MenuTheme.NAVY, 600)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		summary.add_child(v)


## `c` with a margin above and below (and the row's side padding).
static func _padded(c: Control, top: float, bottom: float) -> MarginContainer:
	var m := MarginContainer.new()
	m.name = c.name + "Pad"
	m.add_theme_constant_override("margin_top", int(top))
	m.add_theme_constant_override("margin_bottom", int(bottom))
	m.add_theme_constant_override("margin_left", int(MenuTheme.ROW_PAD.x))
	m.add_theme_constant_override("margin_right", int(MenuTheme.ROW_PAD.x))
	m.add_child(c)
	return m


## `want` when the list has it, else the GameSetup default when the list has that (a remembered setup that no longer
## fits falls back to the defaults, menus.md §1), else the first.
static func _pick(ids: Array, want: String) -> String:
	if ids.has(want) or ids.is_empty():
		return want
	var d := GameSetup.new()
	for k in ["venue", "class_id", "weather", "shift", "gusts", "ai_level"]:
		if ids.has(str(d.get(k))):
			return str(d.get(k))
	return ids[0]


static func _mode_names(modes: Array) -> Array:
	return modes.map(func(m: String) -> String: return Strings.t("weather.mode." + m))


## The briefing's 8 compass points (menus.md §1, §1.3: one compass in the menus and the results).
static func _compass(deg: float) -> String:
	return VenueWeather.point(deg_to_rad(deg))


func _add(r: MenuRow) -> void:
	rows[r.key] = r
	_rows_box.add_child(r)


## A new class (menus.md §1.1): its character and numbers, its boats, its courses; the showcase boat follows.
func _class_changed() -> void:
	_refresh_class()
	_refresh_liveries()
	_refresh_courses()
	boat_changed.emit(str(rows["class_id"].value), str(rows["livery"].value))


## The Boat step's character line and key numbers (menus.md §1.1) for the chosen class.
func _refresh_class() -> void:
	var id := str(rows["class_id"].value)
	lineup.set_chosen(id)
	character.text = Strings.t("class.character." + id) if Strings.has("class.character." + id) else ""
	var f := MenuData.class_facts(id)
	_fact_values["length"].text = "%.1f m" % f["loa"]
	_fact_values["sail_area"].text = "%d m²" % roundi(f["sail_area"])
	_fact_values["crew"].text = str(f["crew"])
	if f["kite"] == "":
		_fact_values["kite"].text = "None"
	else:
		_fact_values["kite"].text = "%s %d m²" % ["Asymmetric" if f["kite"] == "asym" else "Symmetric",
			roundi(f["kite_area"])]


## A new venue: its character, its weather modes, and the Custom rows on its defaults (menus.md §1).
func _venue_changed() -> void:
	var vi := MenuData.venue_info(str(rows["venue"].value))
	var modes := VenueWeather.modes(vi)
	rows["weather"].set_choices(modes, _mode_names(modes))
	var cd := VenueWeather.custom_defaults(vi)
	rows["wind_kn"].set_value(cd["kn"])
	rows["wind_from_deg"].set_value(cd["from_deg"])
	rows["shift"].set_value(cd["shift"])
	rows["gusts"].set_value(cd["gusts"])
	_refresh_weather()
	_refresh_courses()


## The Custom rows show in Custom (on the steps that have them); down from the last shown row is the primary
## action, up from it that row (menus.md §1.1).
func _refresh_weather() -> void:
	var custom := str(rows["weather"].value) == "custom"
	var shown: Array = STEP_ROWS[step_id()]
	for k in CUSTOM_ROWS:
		rows[k].visible = custom and shown.has(k)
	_refresh_light()
	if start_button == null:
		return
	var first: MenuRow = null
	var last_r: MenuRow = null
	for r in _rows_box.get_children():
		if r is MenuRow and r.visible:
			r.focus_neighbor_bottom = NodePath()
			r.focus_neighbor_top = NodePath()
			if first == null:
				first = r
			last_r = r
	var p := primary()
	if first != null:
		first.focus_neighbor_top = first.get_path_to(first)
	if last_r != null:
		last_r.focus_neighbor_bottom = last_r.get_path_to(p)
		p.focus_neighbor_top = p.get_path_to(last_r)
		back_button.focus_neighbor_top = back_button.get_path_to(last_r)
	else:
		p.focus_neighbor_top = p.get_path_to(p)
		back_button.focus_neighbor_top = back_button.get_path_to(back_button)
	back_button.focus_neighbor_right = back_button.get_path_to(p)


## The last row shown above the footer.
func last_row() -> MenuRow:
	var out: MenuRow = null
	for r in _rows_box.get_children():
		if r is MenuRow and r.visible:
			out = r
	return out


## The sail number list (the class's boats) follows the class (menus.md §1).
func _refresh_liveries() -> void:
	var lv := MenuData.liveries(str(rows["class_id"].value))
	rows["livery"].set_choices(MenuData.ids(lv), MenuData.names(lv))


func _refresh_courses() -> void:
	if not rows.has("course"):
		refresh_preview()  # free sail: the course it lays follows the venue and the class
		refresh_summary()
		return
	var list := MenuData.courses(str(rows["venue"].value), str(rows["class_id"].value))
	rows["course"].set_choices(MenuData.ids(list), MenuData.names(list))
	if list.is_empty():
		rows["course"].set_value("", false)
		rows["course"]._value.text = "No course for this boat"
	if start_button != null:
		var blocked := list.is_empty()
		start_button.disabled = blocked
		start_button.focus_mode = Control.FOCUS_NONE if blocked else Control.FOCUS_ALL
		# Next stops on the Venue step until a course fits (menus.md §1.1)
		var stop := blocked and step_id() == "venue"
		next_button.disabled = stop
		next_button.focus_mode = Control.FOCUS_NONE if stop else Control.FOCUS_ALL
		_note.text = "This venue has no course for this boat yet." if blocked and step_id() != "boat" else ""
	refresh_preview()


## Takes the remembered choices that fit (menus.md §1).
func load_from(last: Dictionary) -> void:
	if last.has("venue") and rows["venue"].choices.has(last["venue"]):
		rows["venue"].set_value(last["venue"])
		_venue_changed()
	_light_keep = light_from(last, str(rows["venue"].value), "local")
	for k in last:
		if rows.has(k) and k != "course" and k != "venue" and not LIGHT_ROWS.has(k):
			var r: MenuRow = rows[k]
			# a level saved under the old names reads as the new three (menus.md §1)
			var v: Variant = CoreSimSource.ai_level_name(last[k]) if k == "ai_level" else last[k]
			if r.kind != MenuRow.Kind.CHOICE or r.choices.has(v):
				r.set_value(v)
	_refresh_class()
	_refresh_liveries()
	if last.has("livery") and rows["livery"].choices.has(last["livery"]):
		rows["livery"].set_value(last["livery"])
	_refresh_weather()
	_refresh_courses()
	if rows.has("course") and rows["course"].choices.has(last.get("course", "")):
		rows["course"].set_value(last["course"])
	refresh_preview()


func can_start() -> bool:
	return start_button != null and not start_button.disabled


## The chosen setup into `g` (menus.md §1).
func write(g: GameSetup) -> void:
	g.mode = mode
	g.class_id = str(rows["class_id"].value)
	g.livery = str(rows["livery"].value) if rows["livery"].value != null else ""
	g.venue = str(rows["venue"].value)
	if mode == "race":
		g.course = str(rows["course"].value)
		g.fleet_size = int(rows["fleet_size"].value)
		g.ai_level = str(rows["ai_level"].value)
	else:
		g.course = free_course()  # menus.md §1.1: free sail lays it, "" for open water
	g.weather = str(rows["weather"].value)
	g.wind_kn = float(rows["wind_kn"].value)
	g.wind_from_deg = float(rows["wind_from_deg"].value)
	g.shift = str(rows["shift"].value)
	g.gusts = str(rows["gusts"].value)
	# the light: the picks, or the venue's own (-1, "") where there is none and in a Surprise (the seed decides)
	var random := g.weather == "random"
	g.light_time = -1.0 if random else float(_light_keep["light_time"])
	g.light_conditions = "" if random else str(_light_keep["light_conditions"])
	g.seed = race_seed  # the seed the briefing was computed for
	race_seed = draw_seed()  # the next start from this setup is another race
	_tide_cache.clear()


## The rows as GameSetup fields (remembered for the next visit).
func to_dict() -> Dictionary:
	var d := {}
	for k in rows:
		d[k] = rows[k].value
	for k in LIGHT_ROWS:
		d[k] = _light_keep[k]  # the picks (-1, "": the venue's own), not the rows' shown values
	return d
