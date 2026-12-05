class_name BattleView3D
extends Node3D
## HD-2D presentation of a Battle: diorama terrain, billboarded pixel sprites, lights, particles and
## post. Read-only with respect to the sim — it only reads Battle state/fx each frame. Sim map
## coordinates (960x540 px) map to world units via TerrainBuilder.to_world (20 px = 1 unit).

var battle: Battle = null
var level: Dictionary = {}
var preset: EnvironmentPreset
var terrain: TerrainBuilder
var sprites: SpriteLibrary
var debug: bool = false
var selected_unit: int = -1
var selected_tower: int = -1
var quality: int = 2

@onready var rig: HD2DCamera = $CameraRig
@onready var sun: DirectionalLight3D = $Sun
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var terrain_root: Node3D = $Terrain
@onready var actors: Node3D = $Actors
@onready var fx: FxDirector = $Fx

var _units: Dictionary = {}    # id -> actor Dictionary
var _towers: Dictionary = {}   # id -> actor Dictionary
var _corpses: Array = []       # [{node, t, edge}]
var _anim_t: float = 0.0
var _rings: Array[Node3D] = []
var _sel_ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _bar_mesh: QuadMesh
var _bar_mat: ShaderMaterial
var _shield_mesh: SphereMesh
var _shield_mat: ShaderMaterial
var _ring_tex: Texture2D
var _font: Font
var _core_mat: ShaderMaterial


func _ready() -> void:
	sprites = SpriteLibrary.new()
	fx.view = self
	_bar_mesh = QuadMesh.new()
	_bar_mesh.size = Vector2(0.9, 0.11)
	_bar_mat = ShaderMaterial.new()
	_bar_mat.shader = load("res://shaders/hp_bar.gdshader")
	_shield_mesh = SphereMesh.new()
	_shield_mesh.radius = 0.6
	_shield_mesh.height = 1.2
	_shield_mesh.radial_segments = 16
	_shield_mesh.rings = 8
	_shield_mat = ShaderMaterial.new()
	_shield_mat.shader = load("res://shaders/shield_bubble.gdshader")
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = load("res://shaders/range_ring.gdshader")
	_ring_tex = load("res://art/fx/range_ring.png")
	_font = load("res://art/fonts/PixelifySans.ttf")
	_sel_ring = _flat_ring(0.7, Color(1.0, 0.85, 0.35, 1.0))
	_sel_ring.visible = false
	add_child(_sel_ring)
	Graphics.changed.connect(apply_graphics)


# ------------------------------------------------------------------ setup
func show_battle(b: Battle) -> void:
	battle = b
	_build(b.level)
	for t: Battle.SimTower in b.towers:
		_tower_actor(t)
	fx.reset()


## Static preview of a level (no battle): terrain + towers only.
func show_level(l: Dictionary) -> void:
	battle = null
	_build(l)
	var i: int = 0
	for tp: Dictionary in l["towers"]:
		var t := Battle.SimTower.new()
		t.id = 100000 + i
		t.type = tp["type"]
		t.def = DB.tower(t.type)
		t.level = int(tp["level"])
		t.path = String(tp.get("path", ""))
		t.x = float(tp["x"])
		t.y = float(tp["y"])
		t.stats = DB.tower_stats(t.type, t.level, t.path)
		t.hp = 1.0
		t.max_hp = 1.0
		_tower_actor(t)
		i += 1


func _build(l: Dictionary) -> void:
	level = l
	for c: Node in terrain_root.get_children():
		c.queue_free()
	for c: Node in actors.get_children():
		c.queue_free()
	_units.clear()
	_towers.clear()
	_corpses.clear()
	preset = EnvironmentPreset.for_template(int(l.get("template", 0)))
	terrain = TerrainBuilder.new(l, preset)
	terrain.build(terrain_root)
	var core: Node = terrain_root.find_child("Core", true, false)
	if core is MeshInstance3D:
		_core_mat = (core as MeshInstance3D).material_override as ShaderMaterial
	apply_graphics()
	var vp: Viewport = get_viewport()
	var aspect: float = float(vp.get_visible_rect().size.x) / maxf(1.0, float(vp.get_visible_rect().size.y)) if vp != null else 16.0 / 9.0
	rig.fit_board(aspect)
	rig.snap()


func height_at(mx: float, my: float) -> float:
	return terrain.height_at(mx, my) if terrain != null else 0.0


# ------------------------------------------------------------------ graphics settings / environment
func apply_graphics() -> void:
	if preset == null:
		return
	quality = Graphics.QUALITIES.find(Graphics.quality)
	fx.quality = quality
	var env: Environment = world_env.environment
	if env == null:
		env = Environment.new()
		world_env.environment = env
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = preset.sky_top
	sm.sky_horizon_color = preset.sky_horizon
	sm.ground_horizon_color = preset.fog_color
	sm.ground_bottom_color = preset.fog_color.darkened(0.6)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = preset.ambient_color
	env.ambient_light_energy = preset.ambient_energy
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	# glow / bloom
	env.glow_enabled = Graphics.effective("bloom")
	env.glow_intensity = preset.glow_intensity
	env.glow_bloom = preset.glow_bloom
	env.glow_strength = 1.0
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	for i: int in 7:
		env.set_glow_level(i, 1.0 if i in [1, 2, 3, 4] else 0.0)
	# depth / height fog (all renderers) + volumetric fog / light shafts (Forward+)
	env.fog_enabled = true
	env.fog_light_color = preset.fog_color
	env.fog_density = preset.fog_density * 0.3
	env.fog_sky_affect = 0.6
	env.fog_height = -1.2
	env.fog_height_density = 0.25
	env.volumetric_fog_enabled = Graphics.effective("fog")
	env.volumetric_fog_density = preset.volumetric_density * 0.3
	env.volumetric_fog_albedo = preset.fog_color
	env.volumetric_fog_anisotropy = 0.6
	env.volumetric_fog_length = 90.0
	env.volumetric_fog_sky_affect = 0.2
	# ambient occlusion
	env.ssao_enabled = Graphics.effective("ssao")
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.ssao_detail = 0.5
	env.ssil_enabled = Graphics.effective("ssao") and quality >= 2
	env.ssil_intensity = 0.6
	# sun
	sun.light_color = preset.sun_color
	sun.light_energy = preset.sun_energy
	sun.rotation_degrees = Vector3(preset.sun_pitch_deg, preset.sun_yaw_deg, 0)
	sun.shadow_enabled = Graphics.effective("shadows")
	sun.shadow_blur = 1.5 if quality >= 1 else 0.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 110.0
	sun.light_volumetric_fog_energy = 1.0
	sun.shadow_bias = 0.04
	RenderingServer.directional_shadow_atlas_set_size(4096 if quality >= 2 else (2048 if quality == 1 else 1024), true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][quality])
	rig.dof_enabled = Graphics.effective("dof")
	rig.orbit_enabled = Graphics.orbit
	for l: OmniLight3D in terrain.lights if terrain != null else []:
		l.visible = quality >= 1 or l.light_energy > 2.0


## Grade / vignette / grain parameters for the post pass (the host owns the CanvasLayer).
func post_params() -> Dictionary:
	if preset == null:
		return {}
	return {"lift": Vector3(preset.grade_lift.r, preset.grade_lift.g, preset.grade_lift.b), "gain": Vector3(preset.grade_gain.r, preset.grade_gain.g, preset.grade_gain.b),
		"saturation": preset.saturation, "contrast": preset.contrast, "vignette": preset.vignette if Graphics.grain else 0.0,
		"grain": 0.03 if Graphics.effective("grain") else 0.0, "tilt_shift": Graphics.effective("dof_fallback")}


# ------------------------------------------------------------------ actors
func _flat_ring(radius: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	mi.mesh = pm
	var m: ShaderMaterial = _ring_mat.duplicate()
	m.set_shader_parameter("color", col)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _range_marker(radius: float, col: Color) -> Node3D:
	if Graphics.supports("decals"):
		var d := Decal.new()
		d.size = Vector3(radius * 2.0, 6.0, radius * 2.0)
		d.texture_albedo = _ring_tex
		d.modulate = col
		d.albedo_mix = 1.0
		d.upper_fade = 0.05
		d.lower_fade = 0.05
		d.cull_mask = 1  # terrain/props only; sprites live on render layer 2
		return d
	return _flat_ring(radius, col)


func _label(text: String, size: int) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = _font
	l.font_size = size
	l.pixel_size = 0.012
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.outline_size = 6
	l.modulate = Color(1, 1, 1, 0.95)
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return l


func _bar() -> MeshInstance3D:
	var b := MeshInstance3D.new()
	b.mesh = _bar_mesh
	b.material_override = _bar_mat
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.layers = 2
	return b


func _unit_actor(u: Battle.SimUnit) -> Dictionary:
	var root := Node3D.new()
	actors.add_child(root)
	var spr: Sprite3D = sprites.unit_sprite(u.type)
	var radius: float = float(u.def.get("radius", 8))
	var s: float = clampf(0.75 + radius / 22.0, 0.8, 1.3)
	spr.scale = Vector3(s, s, s)
	root.add_child(spr)
	var hover: float = 0.45 if u.type == "drone" else 0.0
	spr.position.y = hover
	var bar: MeshInstance3D = _bar()
	bar.position = Vector3(0, 32.0 * sprites.pixel_size * s + 0.12 + hover, 0)
	root.add_child(bar)
	var sh := MeshInstance3D.new()
	sh.mesh = _shield_mesh
	sh.material_override = _shield_mat
	sh.scale = Vector3.ONE * (0.55 + radius / 30.0)
	sh.position.y = 0.55 + hover
	sh.visible = false
	sh.layers = 2
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sh)
	var lab: Label3D = _label("", 22)
	lab.position.y = bar.position.y + 0.25
	lab.visible = false
	root.add_child(lab)
	root.global_position = _unit_pos(u)
	var race: String = String(u.def.get("race", ""))
	spr.set_instance_shader_parameter("irid", 1.0 if race == "adaptable" else 0.0)
	return {"root": root, "spr": spr, "bar": bar, "shield": sh, "label": lab, "hp": u.hp, "flash": 0.0, "burn": 0.0, "frost": 0.0,
		"prev": root.global_position, "anim": "move", "phase": randf() * 4.0, "flip": false, "max_shield": maxf(1.0, u.shield)}


func _unit_pos(u: Battle.SimUnit) -> Vector3:
	return TerrainBuilder.to_world(u.x, u.y, height_at(u.x, u.y))


func _tower_actor(t: Battle.SimTower) -> Dictionary:
	var root := Node3D.new()
	actors.add_child(root)
	root.global_position = TerrainBuilder.to_world(t.x, t.y, height_at(t.x, t.y))
	var spr: Sprite3D = sprites.tower_sprite(t.type)
	var s: float = 1.0 + 0.08 * (t.level - 1)
	spr.scale = Vector3(s, s, s)
	root.add_child(spr)
	var bar: MeshInstance3D = _bar()
	bar.position.y = 56.0 * sprites.pixel_size * s + 0.15
	bar.set_instance_shader_parameter("bar_color", Color(0.95, 0.75, 0.3, 1.0))
	root.add_child(bar)
	var tier := "T%d%s" % [t.level, t.path]
	var lab: Label3D = _label(tier, 20)
	lab.position = Vector3(0.75, 0.35, 0)
	lab.modulate = Color(1.0, 0.85, 0.5)
	root.add_child(lab)
	var dbg: Label3D = _label("", 20)
	dbg.position.y = bar.position.y + 0.3
	dbg.visible = false
	root.add_child(dbg)
	var col: Color = DB.color(String(t.def["color"]))
	var ring: Node3D = _range_marker(float(t.stats["range"]) / TerrainBuilder.CELL, Color(col.r, col.g, col.b, 0.9))
	ring.visible = false
	add_child(ring)
	ring.global_position = root.global_position + Vector3(0, 0.05, 0)
	var a := {"root": root, "spr": spr, "bar": bar, "label": dbg, "tier": lab, "ring": ring, "attack": 0.0, "hp": t.hp, "flash": 0.0, "dead": 0.0, "phase": randf() * 4.0, "x": t.x, "y": t.y}
	_towers[t.id] = a
	return a


## Called by the FxDirector when a tower's shot event appears: play its attack animation.
func tower_fired(mx: float, my: float) -> void:
	for a: Dictionary in _towers.values():
		if absf(float(a["x"]) - mx) < 1.0 and absf(float(a["y"]) - my) < 1.0:
			a["attack"] = 0.32
			return


# ------------------------------------------------------------------ per-frame sync
func _process(delta: float) -> void:
	_anim_t += delta
	if rig.cam != null:
		sprites.set_camera_right(rig.right_axis())
	if battle == null:
		_sync_towers(delta)
		return
	_sync_units(delta)
	_sync_towers(delta)
	_sync_corpses(delta)
	fx.update(battle, rig.cam)
	if _core_mat != null:
		_core_mat.set_shader_parameter("pressure", clampf(float(battle.breached) / maxf(1.0, float(level["quota"])), 0.0, 1.0))


func _sync_units(delta: float) -> void:
	var seen: Dictionary = {}
	var cam_right: Vector3 = rig.right_axis()
	for u: Battle.SimUnit in battle.units:
		seen[u.id] = true
		var a: Dictionary = _units.get(u.id, {})
		if a.is_empty():
			a = _unit_actor(u)
			_units[u.id] = a
		var root: Node3D = a["root"]
		var target: Vector3 = _unit_pos(u)
		var prev: Vector3 = root.global_position
		root.global_position = prev.lerp(target, 1.0 - exp(-delta * 18.0))
		var vel: Vector3 = (target - Vector3(a["prev"])) / maxf(delta, 0.0001)
		a["prev"] = target
		var spr: Sprite3D = a["spr"]
		var moving: bool = vel.length() > 0.05
		var acting: bool = u.last_action != "advance" and u.last_action != "spawn" and not u.last_action.begins_with("sprint")
		var anim: String = "attack" if acting and not moving else ("move" if moving else "idle")
		a["anim"] = anim
		var fps: float = {"idle": 4.0, "move": 9.0, "attack": 10.0}[anim]
		spr.frame = sprites.unit_row(anim) * 4 + int((_anim_t + float(a["phase"])) * fps) % 4
		if moving:
			var sd: float = vel.dot(cam_right)
			if absf(sd) > 0.05:
				a["flip"] = sd < 0.0
		spr.flip_h = bool(a["flip"])
		# damage reactions
		if u.hp < float(a["hp"]) - 0.5:
			a["flash"] = 1.0
			if u.last_damage == "thermal":
				a["burn"] = 1.0
		a["hp"] = u.hp
		a["flash"] = maxf(0.0, float(a["flash"]) - delta * 7.0)
		a["burn"] = maxf(0.0, float(a["burn"]) - delta * 1.6)
		a["frost"] = lerpf(float(a["frost"]), 1.0 if u.slow_t > 0.0 else 0.0, 1.0 - exp(-delta * 10.0))
		spr.set_instance_shader_parameter("flash", a["flash"])
		spr.set_instance_shader_parameter("burn", a["burn"])
		spr.set_instance_shader_parameter("frost", a["frost"])
		spr.set_instance_shader_parameter("highlight", 1.0 if u.id == selected_unit else 0.0)
		if u.adapt_target != "":
			spr.set_instance_shader_parameter("irid", 1.0)
		var bar: MeshInstance3D = a["bar"]
		var mx: float = maxf(1.0, float(u.stats["maxHp"]))
		bar.set_instance_shader_parameter("hp", clampf(u.hp / mx, 0.0, 1.0))
		a["max_shield"] = maxf(float(a["max_shield"]), u.shield)
		bar.set_instance_shader_parameter("shield", clampf(u.shield / float(a["max_shield"]), 0.0, 1.0) if u.shield > 0.0 else 0.0)
		bar.visible = u.hp < mx - 0.5 or u.shield > 0.0 or debug or u.id == selected_unit
		var sh: MeshInstance3D = a["shield"]
		sh.visible = u.shield > 0.0
		if sh.visible:
			sh.set_instance_shader_parameter("strength", clampf(u.shield / float(a["max_shield"]), 0.2, 1.0) * 0.65)
		var lab: Label3D = a["label"]
		lab.visible = debug
		if debug:
			lab.text = u.last_action
		if u.id == selected_unit:
			_sel_ring.visible = true
			_sel_ring.global_position = root.global_position + Vector3(0, 0.04, 0)
	if selected_unit != -1 and not seen.has(selected_unit):
		_sel_ring.visible = false
	elif selected_unit == -1:
		_sel_ring.visible = false
	for id: int in _units.keys():
		if not seen.has(id):
			var a: Dictionary = _units[id]
			var root: Node3D = a["root"]
			var near_end: bool = root.global_position.distance_to(terrain.gate_pos) < 4.0
			(a["bar"] as Node3D).visible = false
			(a["shield"] as Node3D).visible = false
			(a["label"] as Node3D).visible = false
			_corpses.append({"node": root, "spr": a["spr"], "t": 0.0, "edge": Color(1.0, 0.3, 0.25) if near_end else Color(1.0, 0.65, 0.25)})
			_units.erase(id)


func _sync_towers(delta: float) -> void:
	var by_id: Dictionary = {}
	if battle != null:
		for t: Battle.SimTower in battle.towers:
			by_id[t.id] = t
	for id: int in _towers.keys():
		var a: Dictionary = _towers[id]
		var spr: Sprite3D = a["spr"]
		var t: Battle.SimTower = by_id.get(id)
		a["attack"] = maxf(0.0, float(a["attack"]) - delta)
		var anim: String = "attack" if float(a["attack"]) > 0.0 else "idle"
		var fps: float = 12.0 if anim == "attack" else 4.0
		var f: int = int((_anim_t + float(a["phase"])) * fps) % 4
		if anim == "attack":
			f = clampi(int((0.32 - float(a["attack"])) / 0.08), 0, 3)
		spr.frame = sprites.tower_row(anim) * 4 + f
		var ring: Node3D = a["ring"]
		ring.visible = debug or id == selected_tower
		var lab: Label3D = a["label"]
		lab.visible = debug and t != null
		var bar: MeshInstance3D = a["bar"]
		if t == null:
			bar.visible = false
			continue
		if lab.visible:
			lab.text = t.last_action if t.alive else "destroyed"
		if t.hp < float(a["hp"]) - 0.5:
			a["flash"] = 1.0
		a["hp"] = t.hp
		a["flash"] = maxf(0.0, float(a["flash"]) - delta * 6.0)
		spr.set_instance_shader_parameter("flash", a["flash"])
		spr.set_instance_shader_parameter("highlight", 1.0 if id == selected_tower else (0.6 if t.over_t > 0.0 else 0.0))
		spr.set_instance_shader_parameter("frost", 0.8 if t.stun_t > 0.0 else 0.0)
		bar.set_instance_shader_parameter("hp", clampf(t.hp / maxf(1.0, t.max_hp), 0.0, 1.0))
		bar.visible = t.alive and (t.hp < t.max_hp - 0.5 or debug or id == selected_tower)
		if not t.alive:
			# wreck: darken, slump and sink a little (no dissolve noise on a static wreck)
			a["dead"] = minf(1.0, float(a["dead"]) + delta * 2.0)
			var k: float = float(a["dead"])
			spr.set_instance_shader_parameter("tint", Color(1.0, 1.0, 1.0, 1.0).lerp(Color(0.32, 0.3, 0.3, 1.0), k))
			spr.scale.y = spr.scale.x * lerpf(1.0, 0.62, k)
			spr.position.y = -0.15 * k
			(a["tier"] as Node3D).visible = false


func _sync_corpses(delta: float) -> void:
	for c: Dictionary in _corpses.duplicate():
		c["t"] = float(c["t"]) + delta * 1.8
		var spr: Sprite3D = c["spr"]
		spr.set_instance_shader_parameter("dissolve", clampf(float(c["t"]), 0.0, 1.0))
		spr.set_instance_shader_parameter("dissolve_color", c["edge"])
		(c["node"] as Node3D).position.y += delta * 0.4
		if float(c["t"]) >= 1.0:
			(c["node"] as Node).queue_free()
			_corpses.erase(c)


# ------------------------------------------------------------------ picking / camera helpers
## Nearest unit or tower to a viewport position. -> {kind: "unit"|"tower"|"", id}
func pick(screen_pos: Vector2, max_px: float = 36.0) -> Dictionary:
	var best: Dictionary = {"kind": "", "id": -1}
	var bd: float = max_px
	if rig.cam == null:
		return best
	for id: int in _units.keys():
		var root: Node3D = _units[id]["root"]
		var p: Vector3 = root.global_position + Vector3(0, 0.6, 0)
		if rig.cam.is_position_behind(p):
			continue
		var d: float = rig.cam.unproject_position(p).distance_to(screen_pos)
		if d < bd:
			bd = d
			best = {"kind": "unit", "id": id}
	if best["kind"] == "":
		bd = max_px * 1.3
		for id: int in _towers.keys():
			var root2: Node3D = _towers[id]["root"]
			var p2: Vector3 = root2.global_position + Vector3(0, 1.1, 0)
			var d2: float = rig.cam.unproject_position(p2).distance_to(screen_pos)
			if d2 < bd:
				bd = d2
				best = {"kind": "tower", "id": id}
	return best


func focus_on(kind: String, id: int, dist: float = 16.0) -> void:
	var a: Dictionary = (_units if kind == "unit" else _towers).get(id, {})
	if not a.is_empty():
		rig.look_at_point((a["root"] as Node3D).global_position, dist)


func unit_count() -> int:
	return _units.size()
