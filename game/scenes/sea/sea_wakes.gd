class_name SeaWakes
extends Node3D
## Wakes, bow spray and mist (water_render.md §5) for the boats in the scene, drawn on a Sea.
##
## Feed it every frame with update_boat(id, state) (the core binding or the placeholder sim source), where
## state holds the interpolated physics pose and the class dimensions:
##   x, y (m, world ENU), z (heave, m), psi (heading, rad), heel (rad), pitch (rad, + bow up),
##   lwl, bwl, transom_width (m), bow_x, stern_x (body x of the waterline ends, m), own (bool),
##   and for a multihull hulls (each hull's body y, m, port +) and draft (one hull's canoe draft, m)
## and remove_boat(id) when a boat leaves. Each hull lays its own bow and transom ribbons, spray and mist (§5 "Per
## hull"): one on the centreline for a monohull, two for a catamaran. Rows are laid on the render clock of the Sea (render_time_ms).
##
## The per-frame work runs natively when the GDExtension is loaded (game/native/src/sea_wakes.h: SeaSampler,
## WakeRibbon, MistCloud), each ribbon written in place into a fixed-size mesh; else,
## or with use_reference, in the GDScript references (WakeRibbonRef, BowWave, SeaModel.height), the meshes rebuilt
## every frame. Both draw the same (tests/wakes_native_test.gd).

const DT_EMIT := 0.05
## the other boats' ribbons step at most this often (s); the own boat's every frame (water_render.md §5)
const OTHER_STEP := 1.0 / 30.0
const SPRAY_K := 2.5
const KNOT := 0.51444447
const WAKE_SHADER := preload("res://shaders/wake.gdshader")
const WAKE_NORMAL_SHADER := preload("res://shaders/wake_normal.gdshader")
const MIST_SHADER := preload("res://shaders/mist.gdshader")
const BUFFER_SIZE := 512
const BUFFER_EXTENT := 400.0

@export var sea_path: NodePath

var sea: Sea:
	set = set_sea
## Draw with the GDScript references even when the native classes are loaded (tests, previews). Set before the
## first update_boat.
var use_reference := false
## current: Callable(x, y) -> Vector2 (m/s), the surface current (wind.md §7); null = none.
var current = null

## Per boat: {hulls: per hull {y (body y, m), bow, stern: WakeRibbon (native) or WakeRibbonRef, drv: BowWave.Drivers
## (the bow's speed, plunge and impact for the spray), last_bow, last_stern, dist};
## ribbons: every ribbon of the boat [{rib, mesh: MeshInstance3D (the ribbon, drawn on the sea), buf: MeshInstance3D
## in the wake buffer or null}], each hull's bow then stern; state; emission bookkeeping}
var _boats := {}
var _material: ShaderMaterial
var _mist_material: ShaderMaterial
## the mist sprites of every boat (BowWave.mist_sprite), drawn by _mist_mm: a MistCloud (native) or an Array
var _mist: Variant = null
## the native sea height for the spray and the emissions, and the sea data it was last given
var _sampler: Object
var _sampler_comps: Variant = null
var _sampler_expo: Variant = null
var _mist_mm: MultiMeshInstance3D
var _rng := RandomNumberGenerator.new()
## The wake normal buffer (tiers M and H), created only while wakes are drawn on such a tier.
var _buffer: SubViewport
var _buffer_cam: Camera3D
var _buffer_material: ShaderMaterial
var _last_t := -1.0
## the sea's uniforms as last copied (Sea.static_version, the sea's material, the tier's grid)
var _static_version := -1
var _static_material: Material = null
var _static_grid := Vector2.ZERO

const SHARED_UNIFORMS := ["n_comp", "comp", "sum_a", "sea_origin", "expo_tex", "expo_grid", "expo_size",
		"expo_default", "foam_tex", "col_foam", "col_sss"]
## SHARED_UNIFORMS that change every frame, and those that change only with Sea.static_version
const FRAME_UNIFORMS := ["comp", "sea_origin"]
const STATIC_UNIFORMS := ["n_comp", "sum_a", "expo_tex", "expo_grid", "expo_size", "expo_default", "foam_tex",
		"col_foam", "col_sss"]
const RIBBONS := ["bow", "stern"]


func _ready() -> void:
	if sea == null and not sea_path.is_empty():
		sea = get_node_or_null(sea_path) as Sea
	_material = ShaderMaterial.new()
	_material.shader = WAKE_SHADER
	_buffer_material = ShaderMaterial.new()
	_buffer_material.shader = WAKE_NORMAL_SHADER
	_mist_material = ShaderMaterial.new()
	_mist_material.shader = MIST_SHADER
	_mist_mm = MultiMeshInstance3D.new()
	_mist_mm.name = "Mist"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.instance_count = BowWave.MIST_MAX
	mm.visible_instance_count = 0
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	mm.mesh = quad
	_mist_mm.multimesh = mm
	_mist_mm.material_override = _mist_material
	_mist_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the sprites move every frame over the whole scene: never culled
	_mist_mm.custom_aabb = AABB(Vector3(-1e5, -100.0, -1e5), Vector3(2e5, 200.0, 2e5))
	add_child(_mist_mm)


## Whether this node draws natively (the GDExtension is loaded and use_reference is off).
func is_native() -> bool:
	return not use_reference and ClassDB.class_exists("WakeRibbon")


## The Sea the wakes are drawn on (also settable after _ready).
func set_sea(s: Sea) -> void:
	if sea == s:
		return
	if sea and sea.quality_changed.is_connected(_on_quality_changed):
		sea.quality_changed.disconnect(_on_quality_changed)
	_drop_buffer()
	sea = s
	if sea:
		sea.quality_changed.connect(_on_quality_changed)


## Boat pose and dimensions for this frame (see the class comment).
func update_boat(id: int, state: Dictionary) -> void:
	if not _boats.has(id):
		var nat := is_native()
		_ensure_mist(nat)
		var b := {"last_t": -1.0, "pulse_off": randf() * 100.0, "hulls": [], "ribbons": []}
		for hy in hull_offsets(state):
			var hull := {"y": hy, "last_bow": Vector2.ZERO, "last_stern": Vector2.ZERO, "dist": 0.0,
				"drv": BowWave.Drivers.new()}
			for r in RIBBONS:
				var mi := MeshInstance3D.new()
				var mesh := ArrayMesh.new()
				var rib: Variant = WakeRibbonRef.new()
				if nat:
					rib = ClassDB.instantiate("WakeRibbon")
					mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rib.blank_arrays())
					if not rib.attach_mesh(mesh.get_rid()):
						push_error("SeaWakes: the native wake ribbon could not attach to its mesh")
				hull[r] = rib
				rib.set_kind(1 if r == "stern" else 0)   # water_render.md §5: the transom ribbon is the turbulent wake
				mi.mesh = mesh
				mi.material_override = _material
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mi)
				b["ribbons"].append({"rib": rib, "mesh": mi, "buf": null})
			b["hulls"].append(hull)
		_boats[id] = b
		if _buffer:
			_add_buffer_instances(b)
	_boats[id]["state"] = state


func remove_boat(id: int) -> void:
	if not _boats.has(id):
		return
	for e: Dictionary in _boats[id]["ribbons"]:
		for k in ["mesh", "buf"]:
			if e[k]:
				e[k].queue_free()
	_boats.erase(id)


## The boat's ribbons: each hull's bow and transom ribbon, [bow, stern] for a monohull.
func boat_ribbons(id: int) -> Array:
	var out := []
	if _boats.has(id):
		for e: Dictionary in _boats[id]["ribbons"]:
			out.append(e["rib"])
	return out


## The body y of each hull of a wake state (m, port +): its `hulls`, or the centreline for a monohull.
static func hull_offsets(state: Dictionary) -> PackedFloat32Array:
	var hs: Variant = state.get("hulls", null)
	if (hs is Array or hs is PackedFloat32Array or hs is PackedFloat64Array) and hs.size() > 0:
		return PackedFloat32Array(hs)
	return PackedFloat32Array([0.0])


## The wake normal buffer viewport, null while there is none (no wakes drawn, or tier L).
func wake_buffer() -> SubViewport:
	return _buffer


func _on_quality_changed(_tier: int) -> void:
	_drop_buffer()


## Wake normal buffer (tiers M, H): a 512 x 512 viewport of its own world over 400 m around the camera, made when
## the first wake is drawn on such a tier and dropped when none is, or the tier changes.
func _ensure_buffer(want: bool) -> void:
	if want == (_buffer != null):
		return
	if not want:
		_drop_buffer()
		return
	_buffer = SubViewport.new()
	_buffer.name = "WakeBuffer"
	_buffer.size = Vector2i(BUFFER_SIZE, BUFFER_SIZE)
	_buffer.own_world_3d = true
	_buffer.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_buffer.msaa_3d = Viewport.MSAA_DISABLED
	_buffer.positional_shadow_atlas_size = 0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.5, 0.5)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	_buffer.add_child(we)
	_buffer_cam = Camera3D.new()
	_buffer_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_buffer_cam.size = BUFFER_EXTENT
	_buffer_cam.near = 1.0
	_buffer_cam.far = 1000.0
	_buffer.add_child(_buffer_cam)
	add_child(_buffer)
	for id in _boats:
		_add_buffer_instances(_boats[id])
	if sea:
		sea.set_wake_buffer(_buffer.get_texture(), BUFFER_EXTENT, 0.35)


## The boat's bow ribbon meshes drawn a second time into the wake buffer (the meshes are shared): the waves of
## the wake (§5 "Wake waves"). The transom ribbons write nothing there.
func _add_buffer_instances(b: Dictionary) -> void:
	var k := 0
	for e: Dictionary in b["ribbons"]:
		k += 1
		if k % 2 == 0:   # each hull's bow ribbon, then its transom ribbon
			continue
		var bi := MeshInstance3D.new()
		bi.mesh = e["mesh"].mesh
		bi.material_override = _buffer_material
		bi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bi.visible = e["mesh"].visible
		_buffer.add_child(bi)
		e["buf"] = bi


func _drop_buffer() -> void:
	if _buffer == null:
		return
	for id in _boats:
		for e: Dictionary in _boats[id]["ribbons"]:
			e["buf"] = null
	_buffer.queue_free()
	_buffer = null
	_buffer_cam = null
	if sea:
		sea.set_wake_buffer(null, BUFFER_EXTENT, 0.0)


func _height(x: float, y: float) -> float:
	if sea == null:
		return 0.0
	if _sampler:
		return _sampler.height(x, y, sea.render_time_ms)
	return sea.height_at(x, y)


## The mist store for the path in use (kept while it does not change).
func _ensure_mist(nat: bool) -> void:
	if nat and not (_mist is Object):
		_mist = ClassDB.instantiate("MistCloud")
	elif not nat and not (_mist is Array):
		_mist = []


## The native sea height follows the Sea's model (handed over again only when its data changes).
func _sync_sampler() -> void:
	if not is_native():
		_sampler = null
		return
	if _sampler == null:
		_sampler = ClassDB.instantiate("SeaSampler")
		_sampler_comps = null
		_sampler_expo = null
	if not is_same(_sampler_comps, sea.model.components):
		_sampler_comps = sea.model.components
		_sampler.set_components(_sampler_comps)
	if not is_same(_sampler_expo, sea.model.exposure):
		_sampler_expo = sea.model.exposure
		_sampler.set_exposure(_sampler_expo)


func _process(_delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_frame()
	PerfStats.add(&"wakes", Time.get_ticks_usec() - t0)


## The frame's wake ribbons, mist and wake normal buffer.
func _frame() -> void:
	if sea == null or sea.material == null:
		return
	var t_s := sea.render_time_ms * 0.001
	var dt := 0.0 if _last_t < 0.0 else maxf(t_s - _last_t, 0.0)
	_last_t = t_s
	var tier := sea.get_tier()
	var o := sea.origin
	var active := _select(tier, o)
	_ensure_buffer(tier["wake_buffer"] and not active.is_empty())
	if _buffer_cam:
		_buffer_cam.global_transform = Transform3D(Basis.looking_at(Vector3.DOWN, Vector3.FORWARD),
				Vector3(o.x, 500.0, -o.y))
	# the sea's uniforms: the per-frame ones every frame, the rest when the sea sets them again
	var grid := Vector2(sea.grid_ratio(), float(tier["segments"]))
	var fresh := _static_material != sea.material or _static_version != sea.static_version or _static_grid != grid
	if fresh:
		_static_material = sea.material
		_static_version = sea.static_version
		_static_grid = grid
	copy_uniforms(sea.material, _material, FRAME_UNIFORMS)
	if fresh:
		copy_uniforms(sea.material, _material, STATIC_UNIFORMS)
		_material.set_shader_parameter("grid_q", grid.x)
		_material.set_shader_parameter("grid_segments", grid.y)
	if fresh:
		copy_uniforms(sea.material, _mist_material, ["foam_tex"])
	copy_changed(sea.material, _mist_material, ["sky_horizon", "sun_color", "sun_dir"])

	_sync_sampler()
	var h := Callable(self, "_height")
	var t_ms := sea.render_time_ms
	for id in _boats:
		var b: Dictionary = _boats[id]
		var on: bool = active.has(id)
		if b.get("on", -1) != int(on):  # the nodes are touched only when a boat's wake comes or goes
			b["on"] = int(on)
			for e: Dictionary in b["ribbons"]:
				e["mesh"].visible = on
				if e["buf"]:
					e["buf"].visible = on
		if not on:
			continue
		var st: Dictionary = b["state"]
		var spray: bool = tier["spray"] == "all" or (tier["spray"] == "own" and st.get("own", false))
		if b["last_t"] < 0.0 or t_s - b["last_t"] >= DT_EMIT:
			_emit(b, st, t_s, spray)
		# §5: the own boat's ribbons step every frame, the others' at most every OTHER_STEP (the time adds up)
		var sdt: float = float(b.get("step_dt", 0.0)) + dt
		if not st.get("own", false) and sdt + 1e-6 < OTHER_STEP and float(b.get("step_t", -1.0)) >= 0.0:
			b["step_dt"] = sdt
			continue
		b["step_dt"] = 0.0
		b["step_t"] = t_s
		# §5 "Along the hull": each hull's bow ribbon rides with the hull as it is now
		var multi: bool = (b["hulls"] as Array).size() > 1
		for hull: Dictionary in b["hulls"]:
			hull["bow"].set_anchor(_bow_point(st, hull["y"], multi), st.get("psi", 0.0), st.get("lwl", 6.0))
		for e: Dictionary in b["ribbons"]:
			var rib: Variant = e["rib"]
			if rib is WakeRibbonRef:
				rib.step(t_s, sdt, h, current)
				var mesh: ArrayMesh = e["mesh"].mesh
				mesh.clear_surfaces()
				var arrays: Array = rib.build_arrays(t_s)
				if (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
					mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			else:
				rib.step(t_s, sdt, _sampler, t_ms, current)
				rib.write_mesh(t_s)
	_draw_mist(dt)


## Moves the mist sprites and writes them into the MultiMesh (camera-facing in the shader) with one buffer call:
## MIST_MAX instances, the live ones first and only those visible.
func _draw_mist(dt: float) -> void:
	if _mist == null:
		return
	var mm := _mist_mm.multimesh
	if _mist is Object:
		_mist.step(dt)
		_mist.write_multimesh(mm.get_rid())
		return
	var live: Array = []
	for m in _mist:
		if BowWave.mist_step(m, dt):
			live.append(m)
	_mist = live
	RenderingServer.multimesh_set_buffer(mm.get_rid(), mist_buffer(_mist))
	mm.visible_instance_count = _mist.size()


## The MultiMesh buffer of mist sprites (the reference of MistCloud.buffer): MIST_MAX instances of a 3x4
## transform (the sprite's size and scene position) and custom data (alpha, seed), unused ones zero.
static func mist_buffer(sprites: Array) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(BowWave.MIST_MAX * 16)
	for i in mini(sprites.size(), BowWave.MIST_MAX):
		var m: Dictionary = sprites[i]
		var look := BowWave.mist_look(m)
		var p: Vector3 = m["pos"]
		var o := 16 * i
		buf[o] = look.x
		buf[o + 3] = p.x
		buf[o + 5] = look.x
		buf[o + 7] = p.z
		buf[o + 10] = look.x
		buf[o + 11] = -p.y
		buf[o + 12] = look.y
		buf[o + 13] = m["seed"]
		buf[o + 14] = m.get("k", 0.0)
	return buf


## Mist sprites in the scene (tests, previews): [{pos, vel, age, life, s0, s1, seed}].
func mist_sprites() -> Array:
	if _mist is Object:
		return _mist.sprites()
	return _mist if _mist is Array else []


## Boats that get wakes on this tier: own boat only (L), own and the 6 nearest (M), all within 400 m (H). The count
## is of hulls (§5 "Quality"): a catamaran takes two places, so the nearest boats fill what the own boat leaves.
func _select(tier: Dictionary, o: Vector2) -> Dictionary:
	var out := {}
	var ids := PackedInt32Array()
	var dist := PackedFloat32Array()
	var places := int(tier["wake_boats"]) - 1
	for id in _boats:
		var st: Dictionary = _boats[id].get("state", {})
		if st.get("own", false):
			out[id] = true
			places -= (_boats[id]["hulls"] as Array).size() - 1
		else:
			ids.append(id)
			dist.append(Vector2(st.get("x", 0.0), st.get("y", 0.0)).distance_to(o))
	var rmax: float = tier["wake_radius"]
	for i in nearest(dist, places, rmax + 1e-3 if rmax > 0.0 else INF):
		var n := (_boats[ids[i]]["hulls"] as Array).size()
		if n > places:
			break
		places -= n
		out[ids[i]] = true
	return out


## The indices of the n smallest distances under rmax, nearest first (a few picks: no sort of the whole list).
static func nearest(dist: PackedFloat32Array, n: int, rmax: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	if n <= 0:
		return out
	var taken := PackedByteArray()
	taken.resize(dist.size())
	for _k in mini(n, dist.size()):
		var best := -1
		var bd := rmax
		for i in dist.size():
			if taken[i] == 0 and dist[i] < bd:
				bd = dist[i]
				best = i
		if best < 0:
			break
		taken[best] = 1
		out.append(best)
	return out


## Copies the named shader uniforms from one material to another.
static func copy_uniforms(from: ShaderMaterial, to: ShaderMaterial, names: Array) -> void:
	for n in names:
		to.set_shader_parameter(n, from.get_shader_parameter(n))


## Copies the named uniforms whose values differ (cheap values: colours and vectors).
static func copy_changed(from: ShaderMaterial, to: ShaderMaterial, names: Array) -> void:
	for n in names:
		var v: Variant = from.get_shader_parameter(n)
		if v != to.get_shader_parameter(n):
			to.set_shader_parameter(n, v)


## A hull's stem on the water (world x, y): the bow end of the waterline, moved out to the hull's side on a
## multihull (as _emit_hull).
static func _bow_point(st: Dictionary, hull_y: float, multi: bool) -> Vector2:
	var psi: float = st.get("psi", 0.0)
	var fwd := Vector2(sin(psi), cos(psi))
	var pos := Vector2(st.get("x", 0.0), st.get("y", 0.0))
	if multi:
		pos += Vector2(-fwd.y, fwd.x) * hull_y
	return pos + fwd * float(st.get("bow_x", 0.5 * float(st.get("lwl", 6.0))))


func _emit(b: Dictionary, st: Dictionary, t_s: float, spray: bool) -> void:
	var first: bool = b["last_t"] < 0.0
	var dt: float = t_s - b["last_t"]
	b["last_t"] = t_s
	var hulls: Array = b["hulls"]
	for hull: Dictionary in hulls:
		_emit_hull(b, hull, st, t_s, dt, first, spray, hulls.size() > 1)


## One hull's rows (§5 "Per hull"): its stem and transom are the class's, moved out to the hull's body y.
func _emit_hull(b: Dictionary, hull: Dictionary, st: Dictionary, t_s: float, dt: float, first: bool, spray: bool,
		multi: bool) -> void:
	var psi: float = st.get("psi", 0.0)
	var fwd := Vector2(sin(psi), cos(psi))
	var pos := Vector2(st.get("x", 0.0), st.get("y", 0.0))
	var lwl: float = st.get("lwl", 6.0)
	var bwl: float = st.get("bwl", 2.0)
	var bow_x: float = st.get("bow_x", 0.5 * lwl)
	var stern_x: float = st.get("stern_x", -0.5 * lwl)
	var pitch: float = st.get("pitch", 0.0)
	var z: float = st.get("z", 0.0)
	var hy: float = hull["y"]
	if multi:
		# the hull's centreline: out to its side (port +y), riding higher on the windward side when heeled
		pos += Vector2(-fwd.y, fwd.x) * hy
		z += hy * sin(float(st.get("heel", 0.0)))
	var bow := pos + fwd * bow_x
	var stern := pos + fwd * stern_x
	var v := 0.0 if first or dt <= 0.0 else bow.distance_to(hull["last_bow"]) / dt
	var v_s := 0.0 if first or dt <= 0.0 else stern.distance_to(hull["last_stern"]) / dt
	var bow_prev: Vector2 = hull["last_bow"]
	hull["last_bow"] = bow
	hull["last_stern"] = stern
	if first:
		return
	var v_ref := 1.34 * sqrt(lwl / 0.3048) * KNOT
	var ratio := v / v_ref
	hull["dist"] += v * dt
	var sea_bow := _height(bow.x, bow.y)
	var bow_z := z + bow_x * sin(pitch)
	var visible := bow_z - sea_bow <= 1.0
	# a multihull's hull clear of the water (the windward hull flying) lays no foam
	var wet := not multi or z - _height(pos.x, pos.y) <= float(st.get("draft", 0.2))
	visible = visible and wet
	var drv: BowWave.Drivers = hull["drv"]
	drv.advance(dt, v if visible else 0.0, ratio if visible else 0.0, bow_z - sea_bow)
	var w0 := 0.35 * bwl * minf(1.0, ratio + 0.2)
	hull["bow"].emit(t_s, bow, psi, v, w0, ratio, visible, hull["dist"])
	var a: float = hull["dist"] + b["pulse_off"]
	var pulse := maxf(0.01, 1.0 - (0.3 * sin(0.07 * a + 1.0) + 0.4 * sin(0.5 * a) + 0.4 * sin(0.3 * a)))
	if spray and visible:
		# the mist and spray bursts off the bow (drawn), and the spray reach of the ribbon (not drawn)
		var boat_vel := (bow - bow_prev) / dt
		var hst := st
		if multi:
			hst = st.duplicate()
			hst["x"] = pos.x
			hst["y"] = pos.y
		for _k in BowWave.mist_count(drv, pulse, dt):
			var n: int = _mist.count() if _mist is Object else _mist.size()
			if n < BowWave.MIST_MAX:
				if _mist is Object:
					_mist.add(BowWave.mist_sprite(hst, drv, sea_bow, boat_vel, _rng))
				else:
					_mist.append(BowWave.mist_sprite(hst, drv, sea_bow, boat_vel, _rng))
		var e: Array = Array(hull["bow"].last_edges(t_s))
		hull["bow"].launch_last_spray(SPRAY_K * ratio * ratio * pulse, st.get("heel", 0.0),
				_height(e[0].x, e[0].y) + 0.1, _height(e[1].x, e[1].y) + 0.1)
	hull["stern"].emit(t_s, stern, psi, v_s, 0.45 * bwl, v_s / v_ref, wet, hull["dist"])
