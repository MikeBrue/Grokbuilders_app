class_name FxParticles
extends GPUParticles3D
## One-shot (or looping) GPU particle effect configured from code by `kind`. Each scenes/fx/*.tscn
## is this script with a different kind, so effects can also be tweaked in the editor per scene.
## Call fire(color, direction) after adding to the tree; one-shots free themselves.

@export_enum("muzzle", "explosion", "death_burst", "regen", "emp_ring", "frost_hit", "sparks", "flame", "portal_motes", "breach_embers") var kind: String = "muzzle"
@export var looping: bool = false

static var _mats: Dictionary = {}   # kind -> ParticleProcessMaterial (shared base)
static var _passes: Dictionary = {} # texture path -> QuadMesh draw pass
static var live: int = 0            # live one-shot emitters (budget check by the director)

var _ttl: float = -1.0


func _ready() -> void:
	_configure()
	if looping:
		one_shot = false
		emitting = true


func _configure() -> void:
	var cfg: Dictionary = _cfg(kind)
	amount = int(cfg["amount"])
	lifetime = float(cfg["life"])
	one_shot = not looping
	explosiveness = float(cfg.get("explosive", 1.0))
	randomness = 0.4
	fixed_fps = 0
	local_coords = false
	visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8))
	if not _mats.has(kind):
		_mats[kind] = _make_material(cfg)
	process_material = _mats[kind]
	draw_pass_1 = _pass(String(cfg["tex"]), float(cfg["size"]))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Emit once. `color` tints (unit/race colour), `dir` orients directional effects (muzzle, flame).
func fire(color: Color = Color.WHITE, dir: Vector3 = Vector3.ZERO) -> void:
	if color != Color.WHITE or dir != Vector3.ZERO:
		var m: ParticleProcessMaterial = (process_material as ParticleProcessMaterial).duplicate()
		if color != Color.WHITE:
			m.color = color
		if dir != Vector3.ZERO:
			m.direction = dir.normalized()
		process_material = m
	restart()
	emitting = true
	live += 1
	_ttl = lifetime + 0.4


func _process(delta: float) -> void:
	if _ttl > 0.0:
		_ttl -= delta
		if _ttl <= 0.0:
			live -= 1
			queue_free()


static func _cfg(k: String) -> Dictionary:
	match k:
		"muzzle":
			return {"amount": 10, "life": 0.18, "tex": "soft_dot", "size": 0.22, "vel": [4.0, 8.0], "spread": 22.0, "grav": 0.0, "col": Color(1.0, 0.85, 0.4), "fade": true, "dir": Vector3(1, 0, 0), "energy": 4.0}
		"explosion":
			return {"amount": 42, "life": 0.7, "tex": "smoke", "size": 0.5, "vel": [1.5, 4.5], "spread": 180.0, "grav": 2.0, "col": Color(1.0, 0.6, 0.25), "fade": true, "dir": Vector3.UP, "energy": 3.0, "smoke": true, "scale": [0.6, 1.6]}
		"death_burst":
			return {"amount": 26, "life": 0.55, "tex": "pixel_dot", "size": 0.09, "vel": [1.5, 3.8], "spread": 70.0, "grav": -9.0, "col": Color(0.6, 0.95, 0.4), "fade": false, "dir": Vector3.UP, "energy": 1.4}
		"regen":
			return {"amount": 12, "life": 0.9, "tex": "spark", "size": 0.16, "vel": [0.6, 1.4], "spread": 25.0, "grav": 0.4, "col": Color(0.45, 1.0, 0.65), "fade": true, "dir": Vector3.UP, "energy": 2.5, "sphere": 0.45, "explosive": 0.3}
		"emp_ring":
			return {"amount": 56, "life": 0.5, "tex": "soft_dot", "size": 0.14, "vel": [5.0, 7.0], "spread": 0.0, "grav": 0.0, "col": Color(0.72, 0.55, 1.0), "fade": true, "dir": Vector3.UP, "energy": 4.0, "ring": 0.3}
		"frost_hit":
			return {"amount": 14, "life": 0.45, "tex": "spark", "size": 0.14, "vel": [1.0, 2.5], "spread": 180.0, "grav": -3.0, "col": Color(0.7, 0.95, 1.0), "fade": true, "dir": Vector3.UP, "energy": 2.5}
		"sparks":
			return {"amount": 16, "life": 0.3, "tex": "spark", "size": 0.1, "vel": [3.0, 6.0], "spread": 180.0, "grav": -8.0, "col": Color(1.0, 0.95, 0.6), "fade": true, "dir": Vector3.UP, "energy": 5.0}
		"flame":
			return {"amount": 22, "life": 0.38, "tex": "smoke", "size": 0.32, "vel": [5.0, 8.0], "spread": 9.0, "grav": 2.5, "col": Color(1.0, 0.55, 0.15), "fade": true, "dir": Vector3(1, 0, 0), "energy": 4.0, "scale": [0.4, 1.4], "explosive": 0.6}
		"portal_motes":
			return {"amount": 28, "life": 1.6, "tex": "spark", "size": 0.12, "vel": [0.4, 1.0], "spread": 40.0, "grav": 0.8, "col": Color(0.75, 0.45, 1.0), "fade": true, "dir": Vector3.UP, "energy": 3.0, "sphere": 0.9, "explosive": 0.0}
		"breach_embers":
			return {"amount": 20, "life": 1.4, "tex": "spark", "size": 0.1, "vel": [0.5, 1.2], "spread": 30.0, "grav": 0.6, "col": Color(1.0, 0.35, 0.25), "fade": true, "dir": Vector3.UP, "energy": 3.0, "sphere": 0.7, "explosive": 0.0}
	return _cfg("sparks")


static func _make_material(cfg: Dictionary) -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.direction = cfg["dir"]
	m.spread = float(cfg["spread"])
	m.initial_velocity_min = float(cfg["vel"][0])
	m.initial_velocity_max = float(cfg["vel"][1])
	m.gravity = Vector3(0, float(cfg["grav"]), 0)
	m.damping_min = 1.0
	m.damping_max = 3.0
	m.color = cfg["col"]
	if cfg.has("sphere"):
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		m.emission_sphere_radius = float(cfg["sphere"])
	if cfg.has("ring"):
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		m.emission_ring_axis = Vector3.UP
		m.emission_ring_radius = float(cfg["ring"])
		m.emission_ring_inner_radius = float(cfg["ring"]) * 0.9
		m.emission_ring_height = 0.05
		m.radial_velocity_min = float(cfg["vel"][0])
		m.radial_velocity_max = float(cfg["vel"][1])
		m.initial_velocity_min = 0.0
		m.initial_velocity_max = 0.2
	var sc: Array = cfg.get("scale", [0.7, 1.2])
	m.scale_min = float(sc[0])
	m.scale_max = float(sc[1])
	var g := Gradient.new()
	var e: float = float(cfg["energy"])
	if bool(cfg.get("smoke", false)):
		g.set_color(0, Color(e, e * 0.9, e * 0.7, 1.0))
		g.add_point(0.25, Color(e * 0.6, e * 0.3, e * 0.1, 0.9))
		g.set_color(g.get_point_count() - 1, Color(0.25, 0.22, 0.22, 0.0))
		g.set_offset(g.get_point_count() - 1, 1.0)
	else:
		g.set_color(0, Color(e, e, e, 1.0))
		g.set_color(1, Color(e * 0.8, e * 0.8, e * 0.8, 0.0 if bool(cfg["fade"]) else 1.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	if not bool(cfg["fade"]):
		var sc_curve := Curve.new()
		sc_curve.add_point(Vector2(0, 1))
		sc_curve.add_point(Vector2(0.8, 1))
		sc_curve.add_point(Vector2(1, 0))
		var ct := CurveTexture.new()
		ct.curve = sc_curve
		m.scale_curve = ct
	return m


static func _pass(tex: String, size: float) -> QuadMesh:
	var key: String = "%s:%.3f" % [tex, size]
	if _passes.has(key):
		return _passes[key]
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if tex != "smoke" else BaseMaterial3D.BLEND_MODE_MIX
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = load("res://art/fx/%s.png" % tex)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST if tex == "pixel_dot" else BaseMaterial3D.TEXTURE_FILTER_LINEAR
	mat.no_depth_test = false
	q.material = mat
	_passes[key] = q
	return q
