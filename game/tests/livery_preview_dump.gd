extends SceneTree
## Offline preview of the liveries, step 1 (headless, no window): sails a fleet on the core, paints every boat with
## BoatLivery as the sail scene does (the fleet rule from a seed, or a chosen livery for the close-ups), bends the
## sails with BoatView and dumps every mesh with its livery uniforms and each boat's text texture to
## generated/livery_preview/<shot>/. Step 2, tests/livery_preview.py, renders them offscreen with the same
## hull_livery, sail_livery, livery_text and sail_cloth shader files.
##   godot --headless --path game -s res://tests/livery_preview_dump.gd [-- shot ...]

## `-- procedural`: the procedural fallback (no baked textures), dumped to generated/livery_preview_procedural
var OUT := "res://generated/livery_preview"
const KNOT := 1852.0 / 3600.0
const SEED := 2026

## n boats of `cls` in a line abreast square to the wind, `gap` LOAs apart with a stagger, sailing at `twa` (deg,
## negative: port tack; kite:
## the spinnaker hoisted); `liveries`: ids for the boats in order, else the fleet rule from SEED. Camera "boat":
## eye and target in boat 0's heading frame (port, up, fwd), m, level with the sea; "line": eye from the starboard
## (east) end of the line ("mid": from the fleet's middle) and target from the fleet's middle, in world east,
## north, up, m. "onboard": the game's onboard camera (cameras.md §3: OnboardCamera on BoatGeometry, look centred,
## its default fov, near plane 0.1 m).
var SHOTS := [
	{"name": "start_wm7", "cls": "wm7", "n": 10, "twa": 42.0, "gap": 1.9, "t": 25.0,
		"cam": {"mode": "mid", "eye": [80.0, 42.0, 3.5], "at": [30.0, 0.0, 3.2], "fov": 38.0}},
	{"name": "start_wm12", "cls": "wm12", "n": 9, "twa": 40.0, "gap": 1.8, "t": 25.0,
		"cam": {"mode": "mid", "eye": [120.0, 62.0, 5.0], "at": [45.0, 0.0, 5.0], "fov": 38.0}},
	{"name": "kites_wm7", "cls": "wm7", "n": 8, "twa": 135.0, "gap": 2.2, "t": 40.0, "kite": true,
		"cam": {"mode": "mid", "eye": [10.0, -62.0, 4.0], "at": [-4.0, 0.0, 4.5], "fov": 44.0}},
	{"name": "kites_wm12", "cls": "wm12", "n": 8, "twa": 120.0, "gap": 2.2, "t": 40.0, "kite": true,
		"cam": {"mode": "mid", "eye": [14.0, -95.0, 6.0], "at": [-6.0, 0.0, 7.0], "fov": 44.0}},
	{"name": "start_wm9", "cls": "wm9", "n": 10, "twa": 40.0, "gap": 1.9, "t": 25.0,
		"cam": {"mode": "mid", "eye": [95.0, 50.0, 4.0], "at": [36.0, 0.0, 3.8], "fov": 38.0}},
	{"name": "kites_wm9", "cls": "wm9", "n": 8, "twa": 160.0, "gap": 2.2, "t": 40.0, "kite": true,
		"cam": {"mode": "mid", "eye": [12.0, -72.0, 4.5], "at": [-5.0, 0.0, 5.0], "fov": 44.0}},
	{"name": "hull_wm9_stbd", "cls": "wm9", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["windflower"],
		"cam": {"mode": "boat", "eye": [-8.0, 1.3, 1.0], "at": [0.0, 0.45, 0.0], "fov": 50.0}},
	{"name": "start_wm16", "cls": "wm16", "n": 8, "twa": 40.0, "gap": 1.8, "t": 25.0,
		"cam": {"mode": "mid", "eye": [160.0, 82.0, 6.5], "at": [60.0, 0.0, 6.5], "fov": 38.0}},
	{"name": "kites_wm16", "cls": "wm16", "n": 6, "twa": 125.0, "gap": 2.2, "t": 40.0, "kite": true,
		"cam": {"mode": "mid", "eye": [18.0, -125.0, 8.0], "at": [-8.0, 0.0, 9.0], "fov": 44.0}},
	{"name": "chase_wm16", "cls": "wm16", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["valkyrie"],
		"cam": {"mode": "boat", "eye": [-14.0, 6.0, -34.0], "at": [0.0, 8.0, 0.0], "fov": 50.0}},
	{"name": "chase_kite_wm16", "cls": "wm16", "n": 1, "twa": 135.0, "t": 40.0, "kite": true, "liveries": ["tempesta"],
		"cam": {"mode": "boat", "eye": [-16.0, 6.0, -36.0], "at": [0.0, 9.0, 2.0], "fov": 50.0}},
	{"name": "hull_wm16_stbd", "cls": "wm16", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["valkyrie"],
		"cam": {"mode": "boat", "eye": [-13.0, 2.0, 1.5], "at": [0.0, 0.8, 0.0], "fov": 50.0}},
	{"name": "deck_wm16_above", "cls": "wm16", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["valkyrie"],
		"cam": {"mode": "boat", "eye": [2.4, 9.5, -6.8], "at": [0.0, 1.1, -2.0], "fov": 50.0}},
	{"name": "helm_wm16", "cls": "wm16", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["valkyrie"],
		"cam": {"mode": "boat", "eye": [0.0, 3.0, -7.6], "at": [0.0, 1.2, -2.0], "fov": 60.0}},
	{"name": "fleet_behind_wm16", "cls": "wm16", "n": 8, "twa": 40.0, "gap": 1.8, "t": 25.0,
		"cam": {"mode": "mid", "eye": [-66.0, -74.0, 6.0], "at": [12.0, 12.0, 3.3], "fov": 40.0}},
	{"name": "deck_wm9_above", "cls": "wm9", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["windflower"],
		"cam": {"mode": "boat", "eye": [1.4, 6.0, -4.2], "at": [0.0, 0.5, -0.6], "fov": 50.0}},
	{"name": "stern_wm9_high", "cls": "wm9", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["windflower"],
		"cam": {"mode": "boat", "eye": [-2.5, 7.5, -10.0], "at": [0.0, 0.4, -2.8], "fov": 45.0}},
	{"name": "kite_wm9_abeam", "cls": "wm9", "n": 1, "twa": 150.0, "t": 40.0, "kite": true, "liveries": ["aurelia"],
		"cam": {"mode": "boat", "eye": [30.0, 4.5, 2.0], "at": [0.0, 4.6, 2.0], "fov": 34.0}},
	{"name": "kite_wm9_abeam_lee", "cls": "wm9", "n": 1, "twa": 150.0, "t": 40.0, "kite": true, "liveries": ["aurelia"],
		"cam": {"mode": "boat", "eye": [-30.0, 4.5, 2.0], "at": [0.0, 4.6, 2.0], "fov": 34.0}},
	{"name": "kite_wm9_ahead", "cls": "wm9", "n": 1, "twa": 175.0, "t": 40.0, "kite": true, "liveries": ["aurelia"],
		"cam": {"mode": "boat", "eye": [2.0, 3.5, 32.0], "at": [0.0, 4.6, 1.0], "fov": 34.0}},
	{"name": "kite_wm9_above", "cls": "wm9", "n": 1, "twa": 165.0, "t": 40.0, "kite": true, "liveries": ["aurelia"],
		"cam": {"mode": "boat", "eye": [2.0, 26.0, 6.0], "at": [0.0, 2.0, 2.0], "fov": 40.0}},
	{"name": "hull_wm7_stbd", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["northern_star"],
		"cam": {"mode": "boat", "eye": [-6.0, 1.1, 0.8], "at": [0.0, 0.35, 0.3], "fov": 50.0}},
	{"name": "hull_wm7_port", "cls": "wm7", "n": 1, "twa": -42.0, "t": 20.0, "liveries": ["sirocco"],
		"cam": {"mode": "boat", "eye": [6.5, 1.4, -0.5], "at": [0.0, 0.5, 0.0], "fov": 50.0}},
	{"name": "hull_wm12_stbd", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["nightjar"],
		"cam": {"mode": "boat", "eye": [-10.0, 1.6, 1.0], "at": [0.0, 0.6, 0.0], "fov": 50.0}},
	{"name": "bow_wm12_waterline", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["nightjar"],
		"cam": {"mode": "boat", "eye": [-3.2, 0.7, 4.6], "at": [0.0, 0.25, 3.6], "fov": 45.0}},
	{"name": "stern_wm7", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [-4.2, 1.6, -6.0], "at": [0.0, 0.4, -2.2], "fov": 50.0}},
	{"name": "stern_wm12", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["seraphine"],
		"cam": {"mode": "boat", "eye": [-6.5, 2.2, -9.5], "at": [0.0, 0.8, -3.5], "fov": 50.0}},
	{"name": "transom_wm7", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["northern_star"],
		"cam": {"mode": "boat", "eye": [-1.6, 1.3, -7.6], "at": [0.0, 0.4, -3.4], "fov": 42.0}},
	{"name": "transom_wm12", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["nightjar"],
		"cam": {"mode": "boat", "eye": [-2.2, 1.9, -11.5], "at": [0.0, 0.7, -5.6], "fov": 42.0}},
	{"name": "deck_wm7_above", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [1.2, 5.2, -3.4], "at": [0.0, 0.5, -1.0], "fov": 50.0}},
	{"name": "deck_wm12_above", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["seraphine"],
		"cam": {"mode": "boat", "eye": [1.8, 7.5, -5.0], "at": [0.0, 0.9, -1.6], "fov": 50.0}},
	{"name": "helm_wm7", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [-0.75, 1.55, -3.0], "at": [0.1, 0.55, -0.3], "fov": 60.0}},
	{"name": "helm_wm12", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["seraphine"],
		"cam": {"mode": "boat", "eye": [0.0, 2.45, -5.6], "at": [0.0, 1.0, -1.6], "fov": 60.0}},
	{"name": "fleet_behind_wm7", "cls": "wm7", "n": 8, "twa": 42.0, "gap": 1.9, "t": 25.0,
		"cam": {"mode": "mid", "eye": [-34.0, -38.0, 3.0], "at": [6.0, 6.0, 1.5], "fov": 40.0}},
	{"name": "fleet_behind_wm12", "cls": "wm12", "n": 8, "twa": 40.0, "gap": 1.8, "t": 25.0,
		"cam": {"mode": "mid", "eye": [-50.0, -56.0, 4.5], "at": [9.0, 9.0, 2.5], "fov": 40.0}},
	{"name": "keel_wm12_dry", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["seraphine"], "sea": false,
		"cam": {"mode": "boat", "eye": [-5.5, -1.4, 3.2], "at": [0.0, -1.4, 0.4], "fov": 50.0}},
	{"name": "main_wm7_stbd", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [-13.0, 6.0, -3.0], "at": [0.0, 6.0, -0.5], "fov": 50.0}},
	{"name": "main_wm7_port", "cls": "wm7", "n": 1, "twa": -42.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [14.0, 6.0, -3.0], "at": [0.0, 6.0, -0.5], "fov": 50.0}},
	{"name": "main_wm12_stbd", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["nightjar"],
		"cam": {"mode": "boat", "eye": [-20.0, 9.0, -4.0], "at": [0.0, 9.0, -1.0], "fov": 50.0}},
	{"name": "main_wm7_close", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["bora"],
		"cam": {"mode": "boat", "eye": [-4.5, 3.4, -2.6], "at": [-0.6, 3.2, -1.2], "fov": 50.0}},
	{"name": "jib_wm12_laminate", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["nightjar"],
		"cam": {"mode": "boat", "eye": [-9.0, 4.0, 7.5], "at": [0.0, 4.5, 2.5], "fov": 50.0}},
	{"name": "kite_wm7", "cls": "wm7", "n": 1, "twa": 135.0, "t": 40.0, "kite": true, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [-6.0, 4.0, 13.0], "at": [-1.5, 4.5, 3.5], "fov": 55.0}},
	{"name": "main_wm7_backlit", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["swift"],
		"cam": {"mode": "boat", "eye": [13.0, 5.0, -3.0], "at": [0.0, 6.0, -0.5], "fov": 50.0, "sun": "back"}},
	# the kite from the standard photo angles (sail_visuals.md §13 references): from the cockpit looking forward
	# to leeward, abeam from leeward, from astern, from a chase boat on the leeward quarter; then backlit and close
	{"name": "kite4_wm7_cockpit", "cls": "wm7", "n": 1, "twa": 135.0, "t": 40.0, "kite": true, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [-0.3, 1.5, -2.2], "at": [3.0, 4.6, 3.5], "fov": 72.0}},
	{"name": "kite4_wm7_abeam", "cls": "wm7", "n": 1, "twa": 135.0, "t": 40.0, "kite": true, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [30.0, 4.5, 1.0], "at": [0.0, 4.6, 1.2], "fov": 34.0}},
	{"name": "kite4_wm7_astern", "cls": "wm7", "n": 1, "twa": 135.0, "t": 40.0, "kite": true, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [1.0, 3.5, -30.0], "at": [1.5, 4.6, 1.0], "fov": 34.0}},
	{"name": "kite4_wm7_chase", "cls": "wm7", "n": 1, "twa": 135.0, "t": 40.0, "kite": true, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [22.0, 4.0, -22.0], "at": [1.0, 4.6, 1.0], "fov": 34.0}},
	{"name": "kite4_wm12_cockpit", "cls": "wm12", "n": 1, "twa": 120.0, "t": 40.0, "kite": true,
		"liveries": ["nightjar"], "cam": {"mode": "boat", "eye": [-0.4, 2.4, -4.0], "at": [5.0, 7.6, 6.0], "fov": 72.0}},
	{"name": "kite4_wm12_abeam", "cls": "wm12", "n": 1, "twa": 120.0, "t": 40.0, "kite": true,
		"liveries": ["nightjar"], "cam": {"mode": "boat", "eye": [50.0, 7.0, 2.0], "at": [0.0, 7.6, 2.5], "fov": 34.0}},
	{"name": "kite4_wm12_astern", "cls": "wm12", "n": 1, "twa": 120.0, "t": 40.0, "kite": true,
		"liveries": ["nightjar"], "cam": {"mode": "boat", "eye": [1.5, 6.0, -50.0], "at": [2.5, 7.6, 2.0], "fov": 34.0}},
	{"name": "kite4_wm12_chase", "cls": "wm12", "n": 1, "twa": 120.0, "t": 40.0, "kite": true,
		"liveries": ["nightjar"], "cam": {"mode": "boat", "eye": [36.0, 6.5, -36.0], "at": [2.0, 7.6, 2.0], "fov": 34.0}},
	{"name": "kite_wm7_backlit", "cls": "wm7", "n": 1, "twa": 135.0, "t": 40.0, "kite": true, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [-0.3, 1.5, -2.2], "at": [3.0, 4.6, 3.5], "fov": 72.0, "sun": "back"}},
	{"name": "kite_wm12_close", "cls": "wm12", "n": 1, "twa": 120.0, "t": 40.0, "kite": true, "liveries": ["nightjar"],
		"cam": {"mode": "boat", "eye": [12.0, 3.0, 4.0], "at": [4.0, 4.5, 6.0], "fov": 50.0}},
	{"name": "main_wm12_close", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["nightjar"],
		"cam": {"mode": "boat", "eye": [-7.0, 5.0, -4.0], "at": [-0.8, 5.0, -1.5], "fov": 50.0}},
	# the running sheets (sail_visuals.md §11.3), the rope colours (data_format.md §8.7) and the levels of detail
	# (§11.4); "ease": the last seconds with auto-trim off and the sheet fully eased
	{"name": "sheets_wm7_reach", "cls": "wm7", "n": 1, "twa": 75.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [2.9, 1.25, -1.9], "at": [0.6, 0.95, -0.2], "fov": 50.0}},
	{"name": "sheets_wm7_eased", "cls": "wm7", "n": 1, "twa": 75.0, "t": 20.0, "ease": 4.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [2.9, 1.25, -1.9], "at": [0.6, 0.95, -0.2], "fov": 50.0}},
	{"name": "sheets_wm7_lazy", "cls": "wm7", "n": 1, "twa": 75.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [-2.4, 3.2, -1.8], "at": [0.2, 0.8, 0.0], "fov": 55.0}},
	{"name": "sheets_wm7_kite", "cls": "wm7", "n": 1, "twa": 120.0, "t": 40.0, "kite": true, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [6.5, 2.0, 1.5], "at": [0.8, 1.2, -1.0], "fov": 55.0}},
	{"name": "sheets_wm7_kite_bow", "cls": "wm7", "n": 1, "twa": 120.0, "t": 40.0, "kite": true,
		"liveries": ["kestrel"], "cam": {"mode": "boat", "eye": [-3.0, 2.2, 9.5], "at": [0.4, 1.2, 3.0], "fov": 52.0}},
	{"name": "sheets_wm12_kite", "cls": "wm12", "n": 1, "twa": 120.0, "t": 40.0, "kite": true,
		"liveries": ["nightjar"], "cam": {"mode": "boat", "eye": [9.5, 3.4, -9.0], "at": [1.2, 2.0, 0.0], "fov": 55.0}},
	{"name": "ropes_wm7_cockpit", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [0.3, 1.9, -4.9], "at": [0.0, 0.6, -1.0], "fov": 55.0}},
	{"name": "ropes_wm12_cockpit", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["nightjar"],
		"cam": {"mode": "boat", "eye": [0.4, 2.7, -7.6], "at": [0.0, 0.9, -1.8], "fov": 55.0}},
	# the chase camera's range (sail_visuals.md §11.4: LOD1 from 15 m) and a close look at the painted fittings
	{"name": "chase_wm7_20", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [-7.0, 5.0, -18.0], "at": [0.0, 2.6, 0.5], "fov": 55.0}},
	{"name": "chase_wm7_30", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [-10.0, 6.5, -27.5], "at": [0.0, 2.6, 0.5], "fov": 45.0}},
	{"name": "chase_wm12_25", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["nightjar"],
		"cam": {"mode": "boat", "eye": [-9.0, 7.0, -22.0], "at": [0.0, 4.0, 0.5], "fov": 55.0}},
	{"name": "chase_wm12_35", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["nightjar"],
		"cam": {"mode": "boat", "eye": [-12.0, 9.0, -31.0], "at": [0.0, 4.0, 0.5], "fov": 45.0}},
	{"name": "chase_wm7_kite_25", "cls": "wm7", "n": 1, "twa": 135.0, "t": 40.0, "kite": true, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [9.0, 5.0, -22.0], "at": [1.0, 3.5, 1.0], "fov": 50.0}},
	{"name": "fittings_wm12_mast", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["seraphine"],
		"cam": {"mode": "boat", "eye": [-1.6, 2.6, -0.2], "at": [0.0, 0.9, 2.2], "fov": 55.0}},
	{"name": "fittings_wm7_coachroof", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [-1.2, 1.9, -1.8], "at": [0.0, 0.5, 0.4], "fov": 55.0}},
	{"name": "boom_wm12", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["nightjar"],
		"cam": {"mode": "boat", "eye": [-4.5, 2.4, -2.6], "at": [0.0, 1.6, -3.0], "fov": 50.0}},
	# the onboard (cockpit) camera as the game computes it: upwind with the jib, downwind with the kite
	{"name": "cockpit_wm7_upwind", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "onboard"}},
	{"name": "cockpit_wm7_kite", "cls": "wm7", "n": 1, "twa": 135.0, "t": 40.0, "kite": true, "liveries": ["kestrel"],
		"cam": {"mode": "onboard"}},
	{"name": "cockpit_wm12_upwind", "cls": "wm12", "n": 1, "twa": 40.0, "t": 20.0, "liveries": ["nightjar"],
		"cam": {"mode": "onboard"}},
	{"name": "cockpit_wm12_kite", "cls": "wm12", "n": 1, "twa": 120.0, "t": 40.0, "kite": true,
		"liveries": ["nightjar"], "cam": {"mode": "onboard"}},
	{"name": "lod_wm7_25", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [-22.50, 7.25, 10.12], "at": [0.00, 3.20, 0.00], "fov": 29.15}},
	{"name": "lod_wm7_35", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [-31.50, 8.87, 14.17], "at": [0.00, 3.20, 0.00], "fov": 21.04}},
	{"name": "lod_wm7_90", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [-80.99, 17.78, 36.45], "at": [0.00, 3.20, 0.00], "fov": 8.26}},
	{"name": "lod_wm7_110", "cls": "wm7", "n": 1, "twa": 42.0, "t": 20.0, "liveries": ["kestrel"],
		"cam": {"mode": "boat", "eye": [-98.99, 21.02, 44.54], "at": [0.00, 3.20, 0.00], "fov": 6.76}},
]


func _init() -> void:
	_main()


func _main() -> void:
	await process_frame
	if not CoreSimSource.available():
		print("livery preview: the GDExtension is not built (game/native/build.sh)")
		quit(1)
		return
	var want := OS.get_cmdline_user_args()
	if want.has("procedural"):
		want.erase("procedural")
		BakedLivery.enabled = false
		OUT = "res://generated/livery_preview_procedural"
	if want.has("classes"):
		# the class character set: every class from the same views, cameras scaled by LOA (to generated/class_preview)
		want.erase("classes")
		OUT = "res://generated/class_preview"
		SHOTS = _class_shots(want)
		want = []
	elif want.has("sails"):
		# the sail cloth set: every class's sails from the chase camera, the main close against the sun, the kite
		# (to generated/sail_cloth_preview)
		want.erase("sails")
		OUT = "res://generated/sail_cloth_preview"
		SHOTS = _sail_shots(want)
		want = []
	elif want.has("midrange"):
		# the sails at the chase camera's distance and at mid range (to generated/sail_mid_preview)
		want.erase("midrange")
		OUT = "res://generated/sail_mid_preview"
		SHOTS = _midrange_shots(want)
		want = []
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var names := []
	for spec in SHOTS:
		if want.is_empty() or want.has(spec["name"]):
			await _shot(spec)
		if FileAccess.file_exists(OUT.path_join(spec["name"]).path_join("scene.json")):
			names.append(spec["name"])
	FileAccess.open(OUT.path_join("index.json"), FileAccess.WRITE).store_string(JSON.stringify(names))
	quit(0)


## The class character shots (`-- classes [wm7 ...]`): one boat of each class, the same views for all, the camera
## scaled by the class LOA (boat frame: port, up, forward): the side profile, the chase camera three-quarter from
## astern, dead astern, the bow quarter, the deck from above and the helm up close.
static func _class_shots(only: Array) -> Array:
	var loa := {"wm7": 7.2, "wm9": 9.2, "wm10": 10.0, "wm12": 12.0, "wm16": 15.85, "wm21": 20.8}
	var views := {
		"profile": {"eye": [-2.1, 0.55, 0.0], "at": [0.0, 0.52, 0.0], "fov": 50.0},
		"hull": {"eye": [-1.35, 0.12, 0.0], "at": [0.0, 0.07, 0.0], "fov": 40.0},
		"chase": {"eye": [-0.75, 0.55, -1.85], "at": [0.0, 0.33, 0.04], "fov": 55.0},
		"astern": {"eye": [-0.16, 0.16, -1.1], "at": [0.0, 0.06, -0.47], "fov": 42.0},
		"bowq": {"eye": [-0.95, 0.28, 1.25], "at": [0.0, 0.08, 0.15], "fov": 45.0},
		"deck": {"eye": [0.15, 0.63, -0.42], "at": [0.0, 0.075, -0.13], "fov": 50.0},
		"helm": {"eye": [0.0, 0.2, -0.47], "at": [0.0, 0.083, -0.13], "fov": 60.0},
	}
	var out := []
	for cls in ["wm7", "wm9", "wm10", "wm12", "wm16", "wm21"]:
		if not only.is_empty() and not only.has(cls):
			continue
		var L: float = loa[cls]
		for v in views:
			var cam: Dictionary = views[v]
			var e: Array = cam["eye"]
			var a: Array = cam["at"]
			out.append({"name": "cls_%s_%s" % [v, cls], "cls": cls, "n": 1, "twa": 42.0, "t": 20.0,
				"cam": {"mode": "boat", "eye": [e[0] * L, e[1] * L, e[2] * L], "at": [a[0] * L, a[1] * L, a[2] * L],
					"fov": cam["fov"]}})
	return out


## The sail cloth shots (`-- sails [wm7 ...]`, sail_visuals.md §11.2): per class the chase camera upwind, the main
## up close from leeward with the sun behind it, and the kite from the chase boat on the leeward quarter, the
## cameras scaled by the class LOA (boat frame: port, up, forward).
static func _sail_shots(only: Array) -> Array:
	var loa := {"wm7": 7.2, "wm9": 9.2, "wm10": 10.0, "wm12": 12.0, "wm16": 15.85, "wm21": 20.8, "wmc": 6.0}
	var views := {
		"chase": {"eye": [-0.5, 0.45, -1.15], "at": [0.0, 0.62, 0.05], "fov": 55.0, "kite": false},
		"mainsun": {"eye": [0.95, 0.6, -0.4], "at": [0.0, 0.62, -0.1], "fov": 36.0, "kite": false, "sun": "back"},
		"kite": {"eye": [0.95, 0.5, -1.7], "at": [0.2, 0.55, 0.3], "fov": 50.0, "kite": true},
	}
	var out := []
	for cls in loa:
		if not only.is_empty() and not only.has(cls):
			continue
		var L: float = loa[cls]
		for v in views:
			var c: Dictionary = views[v]
			var e: Array = c["eye"]
			var a: Array = c["at"]
			var cam := {"mode": "boat", "eye": [e[0] * L, e[1] * L, e[2] * L], "at": [a[0] * L, a[1] * L, a[2] * L],
				"fov": c["fov"]}
			if c.has("sun"):
				cam["sun"] = c["sun"]
			var s := {"name": "cloth_%s_%s" % [cls, v], "cls": cls, "n": 1, "cam": cam}
			if c["kite"]:
				s.merge({"twa": 130.0, "t": 40.0, "kite": true})
			else:
				s.merge({"twa": 42.0, "t": 20.0})
			out.append(s)
	return out


## The mid-range sail shots (`-- midrange [wm7 ...]`): per class the game's chase camera (cameras.md §2: R = LOA +
## 16 m, fov 40) from the windward quarter, the same from leeward against the sun, the boat upwind at 45 m and under
## the kite at 45 m (long lens fov 28). Eye in the boat frame (port, up, forward) from the azimuth off the stern
## (positive to port), the elevation and the distance, aimed at about a third of the rig's height.
static func _midrange_shots(only: Array) -> Array:
	var loa := {"wm7": 7.2, "wm9": 9.2, "wm10": 10.0, "wm12": 12.0, "wm16": 15.85, "wm21": 20.8, "wmc": 6.0}
	var out := []
	for cls in loa:
		if not only.is_empty() and not only.has(cls):
			continue
		var L: float = loa[cls]
		var R0 := L + 16.0
		var views := [
			["chase", R0, -35.0, 10.0, 40.0, false, ""],
			["chasesun", R0, 70.0, 8.0, 40.0, false, "back"],
			["mid", 45.0, -60.0, 5.0, 28.0, false, ""],
			["midkite", 45.0, 120.0, 5.0, 28.0, true, ""],
		]
		for v in views:
			var az := deg_to_rad(float(v[2]))
			var el := deg_to_rad(float(v[3]))
			var r: float = v[1]
			var at := [0.0, 0.55 * L, 0.05 * L]
			var eye := [r * sin(az) * cos(el), at[1] + r * sin(el), -r * cos(az) * cos(el)]
			var cam := {"mode": "boat", "eye": eye, "at": at, "fov": v[4]}
			if v[6] != "":
				cam["sun"] = v[6]
			var s := {"name": "mid_%s_%s" % [cls, v[0]], "cls": cls, "n": 1, "cam": cam}
			if v[5]:
				s.merge({"twa": 130.0, "t": 40.0, "kite": true})
			else:
				s.merge({"twa": 42.0, "t": 20.0})
			out.append(s)
	return out


func _shot(spec: Dictionary) -> void:
	var sim := CoreSimSource.new()
	sim.settings = {"wind_speed": 12.0 * KNOT, "wind_from": 0.0, "shift_preset": 0, "puffs": false, "seed": 11}
	if not sim.create():
		print("create failed: ", sim.last_error())
		return
	var n: int = spec["n"]
	var twa := deg_to_rad(float(spec["twa"]))
	var psi := Frames.wrap_2pi(-twa)
	var boats := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in n:
		var loa := 7.2 if spec["cls"] == "wm7" else 12.0
		var x := (k - 0.5 * (n - 1)) * float(spec.get("gap", 2.0)) * loa
		var y := rng.randf_range(-0.6, 0.6) * loa
		boats.append(sim.add_boat(spec["cls"], x, y, psi))
	var info := sim.class_info(boats[0])
	var list := Livery.load_class(spec["cls"])
	var lvs: Array = []
	if spec.has("liveries"):
		for id in spec["liveries"]:
			for l in list:
				if l.id == id:
					lvs.append(l)
	else:
		var entries := [{"human": true, "choice": ""}]
		for k in n - 1:
			entries.append({"human": false})
		lvs = Livery.assign(list, entries, SEED)
	var views := []
	var holder := Node3D.new()
	root.add_child(holder)
	for k in n:
		var bv := BoatView.create(info, info.rudder_max)
		holder.add_child(bv)
		bv.set_livery(lvs[k % lvs.size()])
		views.append(bv)
	var kite := -1
	for i in info.sails.size():
		if info.sails[i].type.begins_with("spinnaker"):
			kite = i
	var prev := []
	var cur := []
	for b in boats:
		prev.append(sim.sails(b))
		cur.append(sim.sails(b))
	var ticks := int(float(spec["t"]) / SimSource.DT)
	for t in ticks:
		for k in n:
			var b: int = boats[k]
			var s := sim.state(b)
			var f := InputFrame.new()
			f.tick = sim.tick()
			f.h_cmd = clampf(1.5 * Frames.angle_diff(s.twa, twa), -1.0, 1.0)
			var easing := t * SimSource.DT > float(spec["t"]) - float(spec.get("ease", 0.0))
			f.flags = 0 if easing else InputFrame.FLAG_AUTO_TRIM
			f.sheet_cmd = 1.0 if easing else 0.5
			f.sail_req = InputFrame.hoist_req(kite) if spec.get("kite", false) and kite >= 0 and t == 0 else InputFrame.SAIL_NONE
			sim.apply_input(b, f)
		sim.step()
		for k in n:
			prev[k] = cur[k]
			cur[k] = sim.sails(boats[k])
			views[k].apply_sails(prev[k], cur[k], 1.0, SimSource.DT)
	for k in n:
		views[k].apply(sim.render_pose(boats[k], 1.0))
		views[k].apply_sails(prev[k], cur[k], 1.0, 1.0 / 60.0)
	if spec["cam"]["mode"] == "onboard":
		var tg := CamTypes.Target.new()
		tg.pose = sim.render_pose(boats[0], 1.0)
		tg.loa = info.loa
		tg.beam_max = info.beam_max
		tg.geometry = BoatGeometry.onboard(info, (views[0] as BoatView).model)
		var v := OnboardCamera.new().update(tg, CamTypes.Options.new(), 1.0 / 60.0)
		spec["cam"]["view"] = v
		print("  onboard eye (body) x %.3f y %.3f z %.3f, fov %.1f" % [tg.geometry.xh, tg.geometry.yh_abs, tg.geometry.zh, v.fov])
	_dump(spec, views)
	holder.queue_free()
	await process_frame


static func _chain(n: Node, top: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var x := n
	while x != null and x != top:
		if x is Node3D:
			t = (x as Node3D).transform * t
		x = x.get_parent()
	return t


static func _visible_chain(n: Node, top: Node) -> bool:
	var x := n
	while x != null and x != top:
		if x is Node3D and not (x as Node3D).visible:
			return false
		x = x.get_parent()
	return true


func _dump(spec: Dictionary, views: Array) -> void:
	var dir := OUT.path_join(spec["name"])
	var cam: Dictionary = spec["cam"]
	var frame: Transform3D = (views[0] as BoatView).transform
	if cam["mode"] == "fleet" or cam["mode"] == "line":
		var c := Vector3.ZERO
		for v in views:
			c += (v as BoatView).transform.origin
		frame.origin = c / views.size()
	# the boat's heading only (no heel or pitch), level with the sea
	var fwd := frame.basis.z
	frame.basis = Basis.looking_at(-Vector3(fwd.x, 0.0, fwd.z).normalized(), Vector3.UP)
	frame.origin.y = 0.0
	var eye: Vector3
	var target: Vector3
	var fov: float = cam.get("fov", 50.0)
	var near := 0.3
	if cam["mode"] == "onboard":
		var v: CamTypes.View = cam["view"]
		eye = v.xform.origin
		target = eye - 10.0 * v.xform.basis.z
		fov = v.fov
		near = v.near
	else:
		var e: Array = cam["eye"]
		var at: Array = cam["at"]
		eye = frame * Vector3(e[0], e[1], e[2])
		target = frame * Vector3(at[0], at[1], at[2])
	if cam["mode"] == "line" or cam["mode"] == "mid":
		var e: Array = cam["eye"]
		var at: Array = cam["at"]
		var east_end: Vector3 = (views[0] as BoatView).transform.origin
		var mid := Vector3.ZERO
		for v in views:
			var o: Vector3 = (v as BoatView).transform.origin
			mid += o / views.size()
			if o.x > east_end.x:
				east_end = o
		var base := east_end if cam["mode"] == "line" else mid
		eye = Vector3(base.x, 0.0, base.z) + Frames.enu_to_scene(e[0], e[1], e[2])
		target = Vector3(mid.x, 0.0, mid.z) + Frames.enu_to_scene(at[0], at[1], at[2])
	# the level of detail each boat shows from this eye (sail_visuals.md §11.4)
	for v: BoatView in views:
		v.update_lod(eye.distance_to(v.global_position))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var meshes := []
	for bi in views.size():
		var bv: BoatView = views[bi]
		var text_png := "text%d.png" % bi
		var timg := bv.livery_text.image.duplicate() as Image
		timg.clear_mipmaps()
		# the R8 coverage bytes as grey (convert() would weight R as luminance)
		timg = Image.create_from_data(timg.get_width(), timg.get_height(), false, Image.FORMAT_L8, timg.get_data())
		timg.save_png(ProjectSettings.globalize_path(dir.path_join(text_png)))
		var sail_nodes := {}
		for sp in bv.sail_parts:
			sail_nodes[sp.node] = sp
		var stack: Array = [bv]
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			stack.append_array(node.get_children())
			var mi := node as MeshInstance3D
			if mi == null or mi.mesh == null or not _visible_chain(mi, bv):
				continue
			if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				continue  # the shadow proxy (sail_visuals.md §11.4) draws nothing
			var xf := bv.transform * _chain(mi, bv)
			var local := _chain(mi, bv)
			var is_sail := sail_nodes.has(mi) and sail_nodes[mi].shape != null
			var is_sheets := bv.sheets != null and mi == bv.sheets.node
			for si in mi.mesh.get_surface_count():
				var arrays := mi.mesh.surface_get_arrays(si)
				var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var nrm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				if is_sail:
					pos = sail_nodes[mi].shape.positions()
					nrm = sail_nodes[mi].shape.normals()
				if mi == bv.sheet_node():  # the mainsheet as swung with the boom (headless keeps no in-place writes)
					pos = bv.sheet_positions()
				if is_sheets:  # headless keeps no in-place writes: the sheets as last drawn, from their shapes
					var shp: Variant = bv.sheets.surface_shape(si)
					pos = shp.positions()
					nrm = shp.normals()
					arrays[Mesh.ARRAY_TEX_UV] = shp.uvs()
				var ind: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				if ind.is_empty():
					ind.resize(pos.size())
					for k in pos.size():
						ind[k] = k
				var u0: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
				var u1: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2] if arrays[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
				var mat := mi.get_active_material(si)
				# the boat material (sail_visuals.md §11.4): the keel's side view in the mesh frame, as its vertex()
				var keel := Vector4(0, 0, 1, 1)
				if mat is ShaderMaterial and (mat as ShaderMaterial).shader == BoatMaterials.ATLAS_SHADER:
					var r_: Variant = (mat as ShaderMaterial).get_shader_parameter("bk_keel")
					keel = r_ if r_ is Vector4 else keel
				var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
				# position, normal (world), uv0, uv1, port side (model x > 0), slot, AO, keel side view
				var w := PackedFloat32Array()
				w.resize(pos.size() * 15)
				var nb := xf.basis.inverse().transposed()
				for k in pos.size():
					var p := xf * pos[k]
					var q := (nb * nrm[k]).normalized() if nrm.size() == pos.size() else Vector3.UP
					var a := u0[k] if u0.size() == pos.size() else Vector2.ZERO
					var c := u1[k] if u1.size() == pos.size() else Vector2.ZERO
					var o := 15 * k
					w[o] = p.x; w[o + 1] = p.y; w[o + 2] = p.z
					w[o + 3] = q.x; w[o + 4] = q.y; w[o + 5] = q.z
					w[o + 6] = a.x; w[o + 7] = a.y; w[o + 8] = c.x; w[o + 9] = c.y
					w[o + 10] = 1.0 if (local * pos[k]).x > 0.0 else 0.0
					w[o + 11] = float(roundi(cols[k].g * 255.0)) if k < cols.size() else 0.0
					w[o + 12] = cols[k].r if k < cols.size() else 1.0
					w[o + 13] = (pos[k].z - keel.x) / keel.z
					w[o + 14] = (keel.y - pos[k].y) / keel.w
				var nm := "m%d" % meshes.size()
				FileAccess.open(dir.path_join(nm + "_v.bin"), FileAccess.WRITE).store_buffer(w.to_byte_array())
				FileAccess.open(dir.path_join(nm + "_i.bin"), FileAccess.WRITE).store_buffer(ind.to_byte_array())
				var entry := {"name": nm, "node": String(mi.name), "kind": "flat", "albedo": [0.6, 0.6, 0.6], "rough": 0.5,
					"stride": 15}
				if mat is ShaderMaterial:
					var sm := mat as ShaderMaterial
					var u := _uniforms(sm)
					var tex_path: Variant = u.get("albedo_tex", "")
					if sm.resource_name.begins_with("rope") and tex_path is String and (tex_path as String).ends_with(".png"):
						entry["kind"] = "rope"
						entry["uniforms"] = u
					elif sm.shader == BoatLivery.BAKED_SAIL:
						entry["kind"] = "sail_baked"
						entry["uniforms"] = u
						entry["text"] = text_png
					elif sm.shader == BoatMaterials.ATLAS_SHADER:
						entry["kind"] = "boat_atlas"
						entry["uniforms"] = u
						entry["text"] = text_png
					elif is_sail:
						entry["kind"] = "sail"
						entry["uniforms"] = u
						entry["text"] = text_png
					elif sm.get_shader_parameter("hl_on") == 1:
						entry["kind"] = "hull"
						entry["uniforms"] = u
						entry["text"] = text_png
					if sm.get_shader_parameter("albedo_color") is Color:
						var col: Color = (sm.get_shader_parameter("albedo_color") as Color).srgb_to_linear()
						var mean := BoatLivery.texture_mean(sm.get_shader_parameter("albedo_tex")) if not is_sail else 1.0
						entry["albedo"] = [minf(col.r * mean, 0.8), minf(col.g * mean, 0.8), minf(col.b * mean, 0.8)]
					var r: Variant = sm.get_shader_parameter("roughness")
					if r is float:
						entry["rough"] = r
					var me: Variant = sm.get_shader_parameter("metallic")
					if me is float:
						entry["metal"] = me
				meshes.append(entry)
	var scene := {"meshes": meshes, "eye": [eye.x, eye.y, eye.z], "target": [target.x, target.y, target.z],
		"fov": fov, "near": near, "sun": cam.get("sun", "side"), "sea": spec.get("sea", true),
		"note": "%s: %s" % [spec["name"], ", ".join(views.map(func(v: BoatView) -> String: return "%s %s" % [v.livery.boat_name, v.livery.sail_number]))]}
	FileAccess.open(dir.path_join("scene.json"), FileAccess.WRITE).store_string(JSON.stringify(scene, "  "))
	print("  dumped ", spec["name"], " (", meshes.size(), " meshes, LOD ", (views[0] as BoatView).lod, ")")


## A material's uniforms as JSON (vectors and arrays as lists, textures as file paths).
static func _uniforms(m: ShaderMaterial) -> Dictionary:
	var out := {}
	for u in m.shader.get_shader_uniform_list():
		var n: String = u["name"]
		var v: Variant = m.get_shader_parameter(n)
		if v is Vector2:
			out[n] = [v.x, v.y]
		elif v is Vector3:
			out[n] = [v.x, v.y, v.z]
		elif v is Vector4:
			out[n] = [v.x, v.y, v.z, v.w]
		elif v is Color:
			var l := (v as Color).srgb_to_linear()
			out[n] = [l.r, l.g, l.b, l.a]
		elif v is PackedFloat32Array or v is Array:
			out[n] = Array(v)
		elif v is PackedVector4Array:
			out[n] = Array(v).map(func(q: Vector4) -> Array: return [q.x, q.y, q.z, q.w])
		elif v is Texture2D:
			out[n] = ProjectSettings.globalize_path((v as Texture2D).resource_path.get_slice("::", 0))
		elif v is float or v is int or v is bool:
			out[n] = v
	return out
