class_name BoatYard
extends Node3D
## The boatyard of the setup pages (menus.md §4.1): a quay with the chosen boat standing on a cradle, so the whole
## boat shows, keel and rudder included. Built from boxes, no model files: the concrete quay with its slab joints
## and its edge on the water close beside the boat, a painted bay round the cradle, a travel lift, a boat shed,
## containers, bollards and lamp posts, a soft shadow under the boat, and a cradle fitted to the class (a keel
## block and four props for a keelboat, two trestles under the hulls for a catamaran). The stage places it and
## stands the boat on it. Everything is laid out in the boat's frame: x to the bow, z to starboard, the water's
## edge to starboard.

## the quay: its top over the still water (m, clear of the waves) and how far it reaches down
const TOP := 1.4
const SKIRT := 2.5
## the quay in the boat's frame (m): the water's edge to starboard of the boat's centreline, how far it runs
## inland to port, and half its length along the boat
const EDGE := 13.0
const INLAND := 115.0
const HALF_LENGTH := 75.0
## nothing taller than a bollard stands between these distances from the boat (m): the camera's circle
## (menus.md §4.1) passes there
const CLEAR_RING := Vector2(40.0, 60.0)
## the slab joints: one concrete bay this wide (m)
const BAY := 6.0
## the block under the keel (m thick): the boat's waterline stands at TOP + BLOCK + draft
const BLOCK := 0.18
## the cradle's steel sections (m)
const BEAM := 0.12
const PROP := 0.07
const PAD := 0.26
const CONCRETE := Color(0.58, 0.59, 0.60)
const WALL := Color(0.30, 0.31, 0.33)
const STEEL := Color(0.20, 0.27, 0.36)
const TIMBER := Color(0.45, 0.34, 0.22)
const PAINT := Color(0.95, 0.78, 0.20)
const LIFT := Color(0.13, 0.33, 0.62)
const SHED := Color(0.80, 0.82, 0.83)
const ROOF := Color(0.36, 0.40, 0.44)
const DOOR := Color(0.16, 0.20, 0.25)
const CONTAINERS := [Color(0.10, 0.16, 0.23), Color(0.60, 0.22, 0.14), Color(0.86, 0.84, 0.78), Color(0.12, 0.36, 0.40)]

## the boat's frame on the quay's top: the site and the cradle are laid out in it
var _frame: Node3D
var _cradle: Node3D
var _shadow: MeshInstance3D
var _steel: StandardMaterial3D
var _timber: StandardMaterial3D
## the site's parts by name (tests): quay, bay, lift, shed, containers, bollards, lamps
var site := {}


func _init() -> void:
	name = "BoatYard"
	_steel = _flat(STEEL, 0.55)
	_timber = _flat(TIMBER, 0.9)
	_frame = Node3D.new()
	_frame.name = "Frame"
	_frame.position = Vector3(0, TOP, 0)
	add_child(_frame)
	_build_site()
	_shadow = MeshInstance3D.new()
	_shadow.name = "Shadow"
	_shadow.mesh = PlaneMesh.new()
	_shadow.material_override = _shadow_material()
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_frame.add_child(_shadow)


## The quay and what stands on it. Nothing stands in CLEAR_RING, where the camera goes round.
func _build_site() -> void:
	# the quay: concrete bays with dark joints, a darker wall down into the water
	var mid_z := 0.5 * (EDGE - INLAND)
	var deep := EDGE + INLAND
	var quay := _part("Quay", Vector3(0, -0.5 * (TOP + SKIRT), mid_z), Vector3(2.0 * HALF_LENGTH, TOP + SKIRT, deep),
		_concrete())
	site["quay"] = quay
	_part("QuayWall", Vector3(0, -0.5 * (TOP + SKIRT) - 0.02, EDGE + 0.06), Vector3(2.0 * HALF_LENGTH, TOP + SKIRT, 0.12),
		_flat(WALL, 0.9))
	# the painted edge line and the bollards along the water
	var paint := _flat(PAINT, 0.7)
	_part("EdgeLine", Vector3(0, 0.006, EDGE - 0.6), Vector3(2.0 * HALF_LENGTH, 0.012, 0.18), paint)
	var bollards := []
	var x := -HALF_LENGTH + 5.0
	while x <= HALF_LENGTH - 5.0:
		bollards.append(_part("Bollard", Vector3(x, 0.22, EDGE - 0.25), Vector3(0.32, 0.44, 0.32), _flat(WALL, 0.6)))
		x += 10.0
	site["bollards"] = bollards
	# the bay painted round the cradle
	var bay := []
	for sx in [-1.0, 1.0]:
		bay.append(_part("BayLine", Vector3(sx * 9.0, 0.006, 0.0), Vector3(0.14, 0.012, 9.0), paint))
	for sz in [-1.0, 1.0]:
		bay.append(_part("BayLine", Vector3(0.0, 0.006, sz * 4.5), Vector3(18.14, 0.012, 0.14), paint))
	site["bay"] = bay
	# the travel lift astern of the bay: a blue gantry on four legs
	var lift := Node3D.new()
	lift.name = "TravelLift"
	lift.position = Vector3(-26.0, 0.0, 0.0)
	_frame.add_child(lift)
	var lm := _flat(LIFT, 0.5)
	var lh := 10.0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_part("Leg", Vector3(sx * 5.0, 0.5 * lh, sz * 4.2), Vector3(0.5, lh, 0.5), lm, lift)
			_part("Wheel", Vector3(sx * 5.0, 0.45, sz * 4.2), Vector3(1.3, 0.9, 0.7), _flat(DOOR, 0.9), lift)
	for sz in [-1.0, 1.0]:
		_part("TopBeam", Vector3(0.0, lh - 0.35, sz * 4.2), Vector3(10.5, 0.7, 0.6), lm, lift)
		_part("LowBeam", Vector3(0.0, 1.5, sz * 4.2), Vector3(10.0, 0.35, 0.35), lm, lift)
	_part("CrossBeam", Vector3(-5.0, lh - 0.35, 0.0), Vector3(0.6, 0.7, 8.4), lm, lift)
	for sx in [-0.5, 0.5]:
		_part("Sling", Vector3(sx * 5.0, lh - 2.2, 0.0), Vector3(0.25, 0.08, 8.0), _flat(PAINT, 0.8), lift)
	site["lift"] = lift
	# the boat shed inland: walls, a pitched roof, a tall door
	var shed := Node3D.new()
	shed.name = "Shed"
	shed.position = Vector3(8.0, 0.0, -96.0)
	_frame.add_child(shed)
	_part("Walls", Vector3(0, 5.5, 0), Vector3(54.0, 11.0, 24.0), _flat(SHED, 0.85), shed)
	var roof := MeshInstance3D.new()
	roof.name = "Roof"
	var pm := PrismMesh.new()
	pm.size = Vector3(25.0, 4.0, 55.0)
	roof.mesh = pm
	roof.material_override = _flat(ROOF, 0.7)
	roof.transform = Transform3D(Basis(Vector3.UP, 0.5 * PI), Vector3(0, 13.0, 0))
	shed.add_child(roof)
	_part("Door", Vector3(-10.0, 4.5, 12.03), Vector3(12.0, 9.0, 0.1), _flat(DOOR, 0.8), shed)
	_part("Door", Vector3(12.0, 4.5, 12.03), Vector3(12.0, 9.0, 0.1), _flat(DOOR, 0.8), shed)
	site["shed"] = shed
	# containers stacked beside the shed
	var boxes := []
	var at := [Vector3(52.0, 1.3, -52.0), Vector3(52.0, 1.3, -55.2), Vector3(52.0, 3.9, -53.6), Vector3(58.6, 1.3, -52.0),
		Vector3(-56.0, 1.3, -48.0), Vector3(-56.0, 1.3, -51.2)]
	for i in at.size():
		boxes.append(_part("Container", at[i], Vector3(6.1, 2.6, 2.44), _flat(CONTAINERS[i % CONTAINERS.size()], 0.75)))
	site["containers"] = boxes
	# lamp posts along the water
	var lamps := []
	for lx in [-66.0, 66.0]:
		lamps.append(_part("LampPost", Vector3(lx, 5.0, EDGE - 2.0), Vector3(0.18, 10.0, 0.18), _flat(WALL, 0.5)))
		_part("LampHead", Vector3(lx, 10.0, EDGE - 2.6), Vector3(0.3, 0.14, 1.4), _flat(WALL, 0.5))
	site["lamps"] = lamps


## A box of the site in the boat's frame (or under `parent`): its centre and its size (along, up, across).
func _part(n: String, at: Vector3, size: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = n
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.position = at
	(parent if parent != null else _frame).add_child(m, true)
	return m


## The quay's concrete: bays BAY m wide with dark joints and a little grain, laid by world position.
static func _concrete() -> StandardMaterial3D:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2611
	for y in n:
		for x in n:
			var joint := x < 2 or y < 2
			var v := 0.62 if joint else 0.94 + rng.randf_range(-0.05, 0.05)
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	var m := _flat(CONCRETE, 0.95)
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / BAY
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func _flat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = 0.0
	return m


## A soft dark patch (the boat's shade on the concrete on the tiers without sun shadows): black, fading out from
## the middle.
static func _shadow_material() -> StandardMaterial3D:
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.42))
	g.set_color(1, Color(0, 0, 0, 0.0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = t
	m.albedo_color = Color(1, 1, 1, 1)
	return m


## How high a class's waterline stands over the still water (m): the quay, the keel block and its draft.
static func waterline(draft: float) -> float:
	return TOP + BLOCK + draft


## Fits the cradle and the shadow to a class: `info` its dimensions, `doc` its class file (the keel's place and
## length), `draft` its draft (MenuData.class_draft), `psi` the boat's heading (compass, rad). The yard's origin
## is the point under the boat's middle at still-water level.
func fit(info: SimSource.ClassInfo, doc: Dictionary, draft: float, psi: float) -> void:
	if _cradle != null:
		_frame.remove_child(_cradle)
		_cradle.queue_free()
	# the boat's frame on the quay: x forward, y up, z to starboard
	var fwd := Frames.enu_to_scene(sin(psi), cos(psi), 0.0)
	_frame.transform = Transform3D(Basis(fwd, Vector3.UP, fwd.cross(Vector3.UP)), Vector3(0, TOP, 0))
	_cradle = Node3D.new()
	_cradle.name = "Cradle"
	_frame.add_child(_cradle)
	var h := BLOCK + draft  # the waterline over the slab
	var lwl := maxf(info.lwl, 2.0)
	var canoe := maxf(info.draft_canoe, 0.1)
	if info.hull_spacing > 0.0:
		_trestles(lwl, info.hull_spacing, h - canoe)
	else:
		_keel_cradle(info, doc, lwl, h, canoe)
	var spread := Vector3(0.75 * maxf(info.loa, lwl), 1.0, 1.1 * maxf(info.beam_max, 1.0))
	_shadow.transform = Transform3D(Basis.from_scale(spread), Vector3(0, 0.02, 0))


## A keelboat's cradle: a timber block under the keel, a steel frame on the ground round it and four props up to
## pads on the hull's bilge.
func _keel_cradle(info: SimSource.ClassInfo, doc: Dictionary, lwl: float, h: float, canoe: float) -> void:
	var keel: Dictionary = doc.get("keel", {})
	var kx := float(keel.get("x", 0.0))
	var klen := maxf(float(keel.get("bulb_length", 0.0)), float(keel.get("chord_tip", 0.4))) + 0.3
	_box(Vector3(kx, 0.5 * BLOCK, 0.0), Vector3(klen, BLOCK, 0.45), _timber)
	var half_w := 0.5 * maxf(info.beam_max, 1.0) + 0.15
	var half_l := 0.24 * lwl
	for sx in [-1.0, 1.0]:
		_box(Vector3(kx + sx * half_l, 0.5 * BEAM, 0.0), Vector3(BEAM, BEAM, 2.0 * half_w), _steel)
	for sz in [-1.0, 1.0]:
		_box(Vector3(kx, 0.5 * BEAM, sz * half_w), Vector3(2.0 * half_l + BEAM, BEAM, BEAM), _steel)
	# the pads sit on the bilge a third of the waterline beam out, about half the canoe body's depth under the
	# waterline; the hull is narrower and shallower fore and aft, so the pads there sit a little further in
	var out := 0.30 * maxf(info.bwl, 0.6)
	var top := h - 0.55 * canoe
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var foot := Vector3(kx + sx * half_l, BEAM, sz * half_w)
			var head := Vector3(kx + sx * half_l * 0.85, top, sz * out)
			_strut(foot, head)
			_box(head, Vector3(PAD, 0.05, PAD), _timber)


## A catamaran's stand: a trestle under the hulls fore and aft.
func _trestles(lwl: float, spacing: float, top: float) -> void:
	var half := 0.5 * spacing
	for sx in [-1.0, 1.0]:
		var x: float = sx * 0.26 * lwl
		_box(Vector3(x, top - 0.5 * BEAM, 0.0), Vector3(BEAM, BEAM, spacing + 0.7), _steel)
		for sz in [-1.0, 1.0]:
			_strut(Vector3(x - 0.35, 0.0, sz * (half + 0.25)), Vector3(x, top - BEAM, sz * half))
			_strut(Vector3(x + 0.35, 0.0, sz * (half + 0.25)), Vector3(x, top - BEAM, sz * half))
			_box(Vector3(x, top + 0.02, sz * half), Vector3(PAD, 0.05, PAD), _timber)


## A box in the cradle's frame: its centre and its size (along, up, across).
func _box(at: Vector3, size: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.position = at
	_cradle.add_child(m)


## A steel prop from `a` to `b` (the cradle's frame).
func _strut(a: Vector3, b: Vector3) -> void:
	var d := b - a
	var l := d.length()
	if l < 1e-3:
		return
	var y := d / l
	var x := y.cross(Vector3.RIGHT)
	if x.length() < 1e-3:
		x = y.cross(Vector3.BACK)
	x = x.normalized()
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(PROP, l, PROP)
	m.mesh = bm
	m.material_override = _steel
	m.transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)
	_cradle.add_child(m)


## The cradle's parts (tests).
func cradle_parts() -> int:
	return _cradle.get_child_count() if _cradle != null else 0
