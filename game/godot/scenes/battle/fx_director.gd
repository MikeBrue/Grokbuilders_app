class_name FxDirector
extends Node3D
## Turns the sim's presentation events (Battle.fx: {kind, fx, fy, tx, ty, color, t, max_t}) into 3D
## effects. Mostly *stateless*: projectiles, tesla arcs, shockwaves, heat haze and the dynamic light
## pool are rebuilt from the live fx list every frame (so 8x speed / skip never desyncs). One-shot GPU
## particles fire on events that appeared since the previous frame.

const MAX_PROJ := 256
const MAX_SHOCK := 48
const MAX_LIGHTS := 14
const MAX_HEAT := 6
const PARTICLE_BUDGET := 70

var view: Node  # BattleView3D (height lookup, tower attack hooks)
var quality: int = 2
var _proj: MultiMeshInstance3D
var _shock: MultiMeshInstance3D
var _arcs: MeshInstance3D
var _arc_mesh: ImmediateMesh
var _lights: Array[OmniLight3D] = []
var _heat: Array[MeshInstance3D] = []
var _scenes: Dictionary = {}
var _last_time: float = -1.0
var _cam: Camera3D


func _ready() -> void:
	# projectiles: glowing billboard bolts
	var q := QuadMesh.new()
	q.size = Vector2(0.32, 0.32)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pm.vertex_color_use_as_albedo = true
	pm.albedo_texture = load("res://art/fx/soft_dot.png")
	q.material = pm
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = q
	mm.instance_count = MAX_PROJ
	mm.visible_instance_count = 0
	_proj = MultiMeshInstance3D.new()
	_proj.name = "Projectiles"
	_proj.multimesh = mm
	_proj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_proj)
	# shockwaves: flat ground quads with the shockwave shader
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	var sm := MultiMesh.new()
	sm.transform_format = MultiMesh.TRANSFORM_3D
	sm.use_colors = true
	sm.use_custom_data = true
	sm.mesh = plane
	sm.instance_count = MAX_SHOCK
	sm.visible_instance_count = 0
	_shock = MultiMeshInstance3D.new()
	_shock.name = "Shockwaves"
	_shock.multimesh = sm
	var shm := ShaderMaterial.new()
	shm.shader = load("res://shaders/shockwave.gdshader")
	_shock.material_override = shm
	_shock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shock)
	# tesla arcs
	_arc_mesh = ImmediateMesh.new()
	_arcs = MeshInstance3D.new()
	_arcs.name = "TeslaArcs"
	_arcs.mesh = _arc_mesh
	var am := ShaderMaterial.new()
	am.shader = load("res://shaders/tesla_arc.gdshader")
	_arcs.material_override = am
	_arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_arcs)
	# light pool
	for i: int in MAX_LIGHTS:
		var l := OmniLight3D.new()
		l.visible = false
		l.shadow_enabled = false
		l.omni_range = 3.5
		l.omni_attenuation = 1.4
		add_child(l)
		_lights.append(l)
	# heat haze quads
	var hq := QuadMesh.new()
	hq.size = Vector2(2.4, 1.6)
	var hm := ShaderMaterial.new()
	hm.shader = load("res://shaders/heat_distortion.gdshader")
	for i: int in MAX_HEAT:
		var h := MeshInstance3D.new()
		h.mesh = hq
		h.material_override = hm
		h.visible = false
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(h)
		_heat.append(h)
	for k: String in ["muzzle_flash", "explosion", "death_burst", "regen_sparkle", "emp_ring", "frost_hit", "sparks", "flame_stream"]:
		_scenes[k] = load("res://scenes/fx/%s.tscn" % k)


func reset() -> void:
	_last_time = -1.0


func _pos(fx: Dictionary, which: String, lift: float) -> Vector3:
	var mx: float = float(fx[which + "x"])
	var my: float = float(fx[which + "y"])
	return TerrainBuilder.to_world(mx, my, view.call("height_at", mx, my) + lift)


func update(b: Battle, cam: Camera3D) -> void:
	_cam = cam
	var dt_sim: float = b.time - _last_time if _last_time >= 0.0 else 0.0
	var fresh: bool = _last_time >= 0.0 and dt_sim > 0.0
	_last_time = b.time
	var pi: int = 0
	var si: int = 0
	var li: int = 0
	var hi: int = 0
	_arc_mesh.clear_surfaces()
	var arcs_open: bool = false
	var pmm: MultiMesh = _proj.multimesh
	var smm: MultiMesh = _shock.multimesh
	var lightable: Array = []
	for i: int in range(b.fx.size() - 1, -1, -1):  # newest first (light pool priority)
		var f: Dictionary = b.fx[i]
		var kind: String = f["kind"]
		var t: float = float(f["t"])
		var mt: float = maxf(0.0001, float(f["max_t"]))
		var p: float = clampf(1.0 - t / mt, 0.0, 1.0)
		var col: Color = f["color"]
		var is_new: bool = fresh and (mt - t) <= dt_sim + 1e-4
		var from_tower: bool = kind.begins_with("shot_")
		var a: Vector3 = _pos(f, "f", 1.25 if from_tower else 0.55)
		var tgt: Vector3 = _pos(f, "t", 0.55)
		match kind:
			"shot", "shot_gun", "shot_frost", "shot_mortar":
				if pi < MAX_PROJ:
					var pos: Vector3 = a.lerp(tgt, p)
					if kind == "shot_mortar":
						pos.y += sin(p * PI) * 4.0
					var sz: float = 1.0 if kind != "shot" else 0.6
					pmm.set_instance_transform(pi, Transform3D(Basis().scaled(Vector3(sz, sz, sz)), pos))
					pmm.set_instance_color(pi, Color(col.r * 3.0, col.g * 3.0, col.b * 3.0, 1.0))
					pi += 1
				if from_tower:
					lightable.append([a.lerp(tgt, p), col, t / mt])
			"shot_tesla", "chain":
				if not arcs_open:
					_arc_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
					arcs_open = true
				_add_arc(a, tgt, col, t / mt, i)
				lightable.append([a.lerp(tgt, 0.5), col, t / mt])
			"shot_flame":
				if hi < MAX_HEAT and quality >= 1:
					var h: MeshInstance3D = _heat[hi]
					h.visible = true
					h.global_position = a.lerp(tgt, 0.55)
					h.set_instance_shader_parameter("intensity", t / mt)
					hi += 1
				lightable.append([a.lerp(tgt, 0.4), Color(1.0, 0.5, 0.15), t / mt])
			"shot_pulse":
				si = _shock_at(smm, si, _pos(f, "f", 0.08), 3.2, p, col)
				lightable.append([a, col, t / mt])
			"splash":
				var r: float = maxf(0.8, (float(f["tx"]) - float(f["fx"])) / TerrainBuilder.CELL)
				si = _shock_at(smm, si, _pos(f, "f", 0.08), r, p, col)
				lightable.append([_pos(f, "f", 0.6), Color(1.0, 0.6, 0.25), t / mt])
			"emp":
				si = _shock_at(smm, si, _pos(f, "f", 0.08), 2.6, p, col)
				lightable.append([_pos(f, "f", 0.6), col, t / mt])
			"tdeath":
				si = _shock_at(smm, si, _pos(f, "f", 0.6), 2.4, p, Color(1.0, 0.55, 0.25))
				lightable.append([_pos(f, "f", 1.0), Color(1.0, 0.5, 0.2), t / mt])
			"overcharge":
				si = _shock_at(smm, si, _pos(f, "f", 0.7), 1.3, p, col)
		if is_new:
			_on_new(f, kind, a, tgt, col)
	if arcs_open:
		_arc_mesh.surface_end()
	pmm.visible_instance_count = pi
	smm.visible_instance_count = si
	for k: int in range(hi, MAX_HEAT):
		_heat[k].visible = false
	var max_l: int = MAX_LIGHTS if quality >= 2 else (8 if quality == 1 else 4)
	for e: Array in lightable:
		if li >= max_l:
			break
		var l: OmniLight3D = _lights[li]
		l.visible = true
		l.global_position = e[0] + Vector3(0, 0.4, 0)
		l.light_color = e[1]
		l.light_energy = 2.2 * clampf(float(e[2]) * 1.5, 0.15, 1.0)
		li += 1
	for k: int in range(li, MAX_LIGHTS):
		_lights[k].visible = false


func _shock_at(smm: MultiMesh, si: int, pos: Vector3, radius: float, p: float, col: Color) -> int:
	if si >= MAX_SHOCK:
		return si
	smm.set_instance_transform(si, Transform3D(Basis().scaled(Vector3(radius, 1, radius)), pos))
	smm.set_instance_color(si, col)
	smm.set_instance_custom_data(si, Color(p, 0, 0, 0))
	return si + 1


func _add_arc(a: Vector3, b: Vector3, col: Color, life: float, salt: int) -> void:
	var seg: int = 9
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_msec() / 40) * 977 + salt * 131
	var pts: Array[Vector3] = []
	for i: int in seg + 1:
		var k: float = float(i) / seg
		var p: Vector3 = a.lerp(b, k)
		if i > 0 and i < seg:
			p += Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(-0.3, 0.45), rng.randf_range(-0.35, 0.35))
		pts.append(p)
	var to_cam: Vector3 = (_cam.global_position - a.lerp(b, 0.5)).normalized() if _cam != null else Vector3.UP
	var w: float = 0.16
	var c := Color(col.r, col.g, col.b, clampf(life * 1.4, 0.2, 1.0))
	for i: int in seg:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var side: Vector3 = (p1 - p0).cross(to_cam).normalized() * w
		for v: Array in [[p0 - side, 0.0], [p1 - side, 0.0], [p1 + side, 1.0], [p0 - side, 0.0], [p1 + side, 1.0], [p0 + side, 1.0]]:
			_arc_mesh.surface_set_color(c)
			_arc_mesh.surface_set_uv(Vector2(float(i) / seg, v[1]))
			_arc_mesh.surface_add_vertex(v[0])


func _spawn(scene: String, pos: Vector3, col: Color = Color.WHITE, dir: Vector3 = Vector3.ZERO) -> void:
	if FxParticles.live >= PARTICLE_BUDGET * (quality + 1) / 3:
		return
	var n: FxParticles = (_scenes[scene] as PackedScene).instantiate()
	if quality == 0:
		n.amount_ratio = 0.5
	add_child(n)
	n.global_position = pos
	n.fire(col, dir)


func _on_new(f: Dictionary, kind: String, a: Vector3, tgt: Vector3, col: Color) -> void:
	match kind:
		"shot_gun":
			_spawn("muzzle_flash", a, Color(1.0, 0.85, 0.45), (tgt - a))
			view.call("tower_fired", float(f["fx"]), float(f["fy"]))
		"shot_frost":
			_spawn("frost_hit", tgt, Color(0.7, 0.95, 1.0))
			view.call("tower_fired", float(f["fx"]), float(f["fy"]))
		"shot_mortar":
			_spawn("explosion", a + Vector3(0, 0.6, 0), Color(0.8, 0.8, 0.8), Vector3.UP)
			view.call("tower_fired", float(f["fx"]), float(f["fy"]))
		"shot_flame":
			_spawn("flame_stream", a, Color(1.0, 0.55, 0.15), (tgt - a))
			view.call("tower_fired", float(f["fx"]), float(f["fy"]))
		"shot_tesla":
			_spawn("sparks", tgt, Color(1.0, 0.95, 0.6))
			view.call("tower_fired", float(f["fx"]), float(f["fy"]))
		"shot_pulse":
			_spawn("emp_ring", a + Vector3(0, -0.9, 0), col)
			view.call("tower_fired", float(f["fx"]), float(f["fy"]))
		"splash":
			_spawn("explosion", a + Vector3(0, -0.4, 0), Color(1.0, 0.65, 0.3))
		"death", "split":
			_spawn("death_burst", a, col)
		"tdeath":
			_spawn("explosion", a + Vector3(0, 0.4, 0), Color(1.0, 0.55, 0.25))
			_spawn("sparks", a + Vector3(0, 0.8, 0))
		"heal":
			_spawn("regen_sparkle", tgt, Color(0.45, 1.0, 0.65))
		"emp":
			_spawn("emp_ring", a, col)
		"shield":
			_spawn("sparks", a, Color(0.4, 0.85, 1.0))
		"overcharge":
			_spawn("sparks", a + Vector3(0, 0.8, 0), col)
