class_name TerrainBuilder
extends RefCounted
## Builds the HD-2D diorama for a level from the 20 px sim grid: raised blocky ground tiles, the enemy
## path as a recessed trench with an energy-flow ribbon, cliffs dropping into fog at the board edge,
## procedural props per biome (EnvironmentPreset), the spawn hive portal and the breach gate.
## Pure presentation: reads level["path"] / level["template"] / tower + slot positions only.

const CELL := 20.0                 # sim px per tile (and per world unit)
const GROUND_H := 0.6              # top of normal ground
const TRENCH_H := 0.0              # trench floor (units walk here)
const BORDER := 5                  # extra tiles of cliffs/abyss around the 48x27 board
const TRENCH_R := 21.0             # px from the path centreline that is dug out

var cols: int = int(Levels.MAP_W / CELL)
var rows: int = int(Levels.MAP_H / CELL)
var heights: PackedFloat32Array    # board tiles only (cols*rows)
var trench: PackedByteArray
var level: Dictionary
var preset: EnvironmentPreset
var rng: RandomNumberGenerator
var portal_pos: Vector3
var gate_pos: Vector3
var lights: Array[OmniLight3D] = []


static func to_world(mx: float, my: float, h: float = 0.0) -> Vector3:
	return Vector3((mx - Levels.MAP_W * 0.5) / CELL, h, (my - Levels.MAP_H * 0.5) / CELL)


static func to_map(w: Vector3) -> Vector2:
	return Vector2(w.x * CELL + Levels.MAP_W * 0.5, w.z * CELL + Levels.MAP_H * 0.5)


func _init(l: Dictionary, p: EnvironmentPreset) -> void:
	level = l
	preset = p
	rng = RandomNumberGenerator.new()
	rng.seed = int(l.get("template", 0)) * 7919 + 1234
	heights.resize(cols * rows)
	trench.resize(cols * rows)
	var path: Array = level["path"]
	var keep: Array[Vector2] = []  # tower slots / towers: keep flat
	for t: Dictionary in level.get("towers", []):
		keep.append(Vector2(t["x"], t["y"]))
	for sl: Dictionary in Defense.build_slots(int(level.get("template", 0))):
		keep.append(Vector2(sl["x"], sl["y"]))
	var noise := FastNoiseLite.new()
	noise.seed = rng.seed
	noise.frequency = 0.09
	for r: int in rows:
		for c: int in cols:
			var mx: float = (c + 0.5) * CELL
			var my: float = (r + 0.5) * CELL
			var d: float = Levels.dist_to_path(path, mx, my)
			var i: int = r * cols + c
			if d < TRENCH_R:
				trench[i] = 1
				heights[i] = TRENCH_H
				continue
			var h: float = GROUND_H
			var near_keep: bool = false
			for k: Vector2 in keep:
				if k.distance_to(Vector2(mx, my)) < 26.0:
					near_keep = true
					break
			if d > 70.0 and not near_keep:
				var n: float = noise.get_noise_2d(c, r) * 0.5 + 0.5
				h += floorf(n * 3.2 * preset.height_variation) * 0.25 * clampf((d - 70.0) / 60.0, 0.0, 1.0)
			heights[i] = h


## Ground height at a map position (sim px) — used to seat towers, props and effects.
func height_at(mx: float, my: float) -> float:
	var c: int = clampi(int(mx / CELL), 0, cols - 1)
	var r: int = clampi(int(my / CELL), 0, rows - 1)
	return heights[r * cols + c]


func build(parent: Node3D) -> void:
	_build_tiles(parent)
	_build_path_ribbon(parent)
	_build_props(parent)
	_build_portal(parent)
	_build_gate(parent)


func _terrain_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/terrain.gdshader")
	m.set_shader_parameter("top_a", preset.ground_top)
	m.set_shader_parameter("top_b", preset.ground_top_alt)
	m.set_shader_parameter("side_a", preset.ground_side)
	m.set_shader_parameter("side_b", preset.ground_side_dark)
	m.set_shader_parameter("trench", preset.trench_floor)
	m.set_shader_parameter("creep", preset.creep_color)
	return m


func _build_tiles(parent: Node3D) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(1, 1, 1)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = box
	var total_c: int = cols + BORDER * 2
	var total_r: int = rows + BORDER * 2
	mm.instance_count = total_c * total_r
	var start: Vector2 = Vector2(level["path"][0]["x"], level["path"][0]["y"])
	var idx: int = 0
	for r: int in range(-BORDER, rows + BORDER):
		for c: int in range(-BORDER, cols + BORDER):
			var inside: bool = c >= 0 and c < cols and r >= 0 and r < rows
			var top: float
			var kind: float = 0.0
			if inside:
				top = heights[r * cols + c]
				kind = 1.0 if trench[r * cols + c] == 1 else 0.0
			else:
				# outer ring: stepped cliffs falling away into the fog (the diorama's edge)
				var out: int = maxi(maxi(-c, c - cols + 1), maxi(-r, r - rows + 1))
				top = -0.9 - out * 0.7 - rng.randf() * 0.5
				kind = 2.0
				# keep the trench open where the path leaves the board (spawn / breach mouths)
				var mx: float = clampf((c + 0.5) * CELL, 0.0, Levels.MAP_W)
				var my: float = clampf((r + 0.5) * CELL, 0.0, Levels.MAP_H)
				if Levels.dist_to_path(level["path"], mx, my) < TRENCH_R and out <= 3:
					top = TRENCH_H - 0.05
					kind = 1.0
			var bottom: float = -6.0
			var hgt: float = top - bottom
			var center := Vector3(c + 0.5 - cols * 0.5, bottom + hgt * 0.5, r + 0.5 - rows * 0.5)
			mm.set_instance_transform(idx, Transform3D(Basis().scaled(Vector3(1.0, hgt, 1.0)), center))
			var tint: float = 0.94 + rng.randf() * 0.1
			mm.set_instance_color(idx, Color(tint, tint, tint))
			var creep: float = 0.0
			if inside and kind < 0.5:
				var dpx: float = Vector2((c + 0.5) * CELL, (r + 0.5) * CELL).distance_to(start)
				creep = clampf(1.0 - dpx / 150.0, 0.0, 1.0) * (0.6 + rng.randf() * 0.4)
			mm.set_instance_custom_data(idx, Color(kind, float((c + r) % 2), creep, top))
			idx += 1
	var mi := MultiMeshInstance3D.new()
	mi.name = "Tiles"
	mi.multimesh = mm
	mi.material_override = _terrain_material()
	parent.add_child(mi)
	# creep overlay at the hive
	var cq := MeshInstance3D.new()
	cq.name = "CreepDecal"
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 12)
	cq.mesh = pm
	var cm := ShaderMaterial.new()
	cm.shader = load("res://shaders/creep_decal.gdshader")
	cm.set_shader_parameter("creep_color", preset.creep_color)
	cq.material_override = cm
	cq.position = to_world(start.x + 40.0, start.y, TRENCH_H + 0.03)
	cq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(cq)


func _build_path_ribbon(parent: Node3D) -> void:
	var path: Array = level["path"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half: float = 15.0 / CELL
	var acc: float = 0.0
	var pts: Array[Vector3] = []
	# extend the ribbon past the board edges into the spawn / breach mouths
	var p0: Vector3 = to_world(path[0]["x"], path[0]["y"], TRENCH_H + 0.02)
	var p1: Vector3 = to_world(path[1]["x"], path[1]["y"], TRENCH_H + 0.02)
	pts.append(p0 - (p1 - p0).normalized() * 3.0)
	for p: Dictionary in path:
		pts.append(to_world(p["x"], p["y"], TRENCH_H + 0.02))
	var q0: Vector3 = pts[pts.size() - 2]
	var q1: Vector3 = pts[pts.size() - 1]
	pts.append(q1 + (q1 - q0).normalized() * 3.0)
	for i: int in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var dir: Vector3 = (b - a).normalized()
		var n := Vector3(-dir.z, 0, dir.x) * half
		var l: float = a.distance_to(b)
		# extend each segment by half-width so corners are covered
		var a2: Vector3 = a - dir * half
		var b2: Vector3 = b + dir * half
		var u0: float = acc - half
		var u1: float = acc + l + half
		for v: Array in [[a2 - n, Vector2(u0, 0)], [b2 - n, Vector2(u1, 0)], [b2 + n, Vector2(u1, 1)], [a2 - n, Vector2(u0, 0)], [b2 + n, Vector2(u1, 1)], [a2 + n, Vector2(u0, 1)]]:
			st.set_normal(Vector3.UP)
			st.set_uv(v[1])
			st.add_vertex(v[0] + Vector3(0, 0.002 * i, 0))
		acc += l
	var mi := MeshInstance3D.new()
	mi.name = "PathRibbon"
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/path_flow.gdshader")
	m.set_shader_parameter("dirt", preset.trench_floor.lightened(0.08))
	m.set_shader_parameter("flow_color", preset.path_flow)
	m.set_shader_parameter("flow_strength", preset.path_flow_strength)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


# ------------------------------------------------------------------ props
func _prop_material(color: Color, emission: Color = Color.BLACK) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/lowpoly_prop.gdshader")
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("emission_color", emission)
	return m


func _mesh_for(kind: String) -> Array:
	## -> [mesh, base color, emissive?]
	match kind:
		"rock":
			var s := SphereMesh.new()
			s.radius = 0.45
			s.height = 0.7
			s.radial_segments = 6
			s.rings = 3
			return [s, preset.prop_color_a, false]
		"bush":
			var s2 := SphereMesh.new()
			s2.radius = 0.4
			s2.height = 0.6
			s2.radial_segments = 7
			s2.rings = 3
			return [s2, preset.prop_color_b, false]
		"mushroom":
			var c := CylinderMesh.new()
			c.top_radius = 0.05
			c.bottom_radius = 0.42
			c.height = 0.3
			c.radial_segments = 6
			return [c, preset.creep_color.lightened(0.2), true]
		"crystal", "ice":
			var cr := CylinderMesh.new()
			cr.top_radius = 0.0
			cr.bottom_radius = 0.28
			cr.height = 1.3
			cr.radial_segments = 4
			cr.rings = 1
			return [cr, preset.prop_color_b, kind == "crystal"]
		"pipe":
			var p := CylinderMesh.new()
			p.top_radius = 0.2
			p.bottom_radius = 0.2
			p.height = 2.4
			p.radial_segments = 6
			return [p, preset.prop_color_b, false]
		"tank":
			var t := CylinderMesh.new()
			t.top_radius = 0.55
			t.bottom_radius = 0.6
			t.height = 1.1
			t.radial_segments = 8
			return [t, preset.prop_color_a, false]
		"vent":
			var b := BoxMesh.new()
			b.size = Vector3(0.7, 0.35, 0.7)
			return [b, preset.prop_color_a.darkened(0.3), true]
		"bones":
			var bo := CapsuleMesh.new()
			bo.radius = 0.08
			bo.height = 0.9
			bo.radial_segments = 5
			bo.rings = 1
			return [bo, Color("#e8e0d0"), false]
	return _mesh_for("rock")


func _build_props(parent: Node3D) -> void:
	var path: Array = level["path"]
	var spots: Array[Vector3] = []
	var blocked: Array[Vector2] = []
	for t: Dictionary in level.get("towers", []):
		blocked.append(Vector2(t["x"], t["y"]))
	for sl: Dictionary in Defense.build_slots(int(level.get("template", 0))):
		blocked.append(Vector2(sl["x"], sl["y"]))
	var want: int = int(60.0 * preset.prop_density)
	var tries: int = 0
	while spots.size() < want and tries < want * 30:
		tries += 1
		var mx: float = rng.randf_range(-3.0 * CELL, Levels.MAP_W + 3.0 * CELL)
		var my: float = rng.randf_range(-3.0 * CELL, Levels.MAP_H + 3.0 * CELL)
		var inside: bool = mx >= 0 and mx < Levels.MAP_W and my >= 0 and my < Levels.MAP_H
		if inside:
			if Levels.dist_to_path(path, mx, my) < 38.0:
				continue
			var ok: bool = true
			for b: Vector2 in blocked:
				if b.distance_to(Vector2(mx, my)) < 30.0:
					ok = false
					break
			if not ok:
				continue
		var h: float = height_at(mx, my) if inside else -0.9
		if not inside and rng.randf() < 0.6:
			continue
		spots.append(to_world(mx, my, h))
	# group by kind into MultiMeshes (one draw call per prop kind)
	var by_kind: Dictionary = {}
	for p: Vector3 in spots:
		var k: String = preset.props[rng.randi_range(0, preset.props.size() - 1)]
		if not by_kind.has(k):
			by_kind[k] = []
		(by_kind[k] as Array).append(p)
	var emissive_spots: Array[Vector3] = []
	for k: String in by_kind.keys():
		var info: Array = _mesh_for(k)
		var list: Array = by_kind[k]
		var extra: int = 1 if k in ["tree", "pine"] else 0
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = info[0]
		mm.instance_count = list.size()
		for i: int in list.size():
			var p: Vector3 = list[i]
			var s: float = rng.randf_range(0.7, 1.4)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s))
			if k == "pipe":
				basis = Basis(Vector3.FORWARD if rng.randf() < 0.5 else Vector3.RIGHT, PI / 2) * basis if rng.randf() < 0.5 else basis
			if k in ["crystal", "ice"]:
				basis = Basis(Vector3(rng.randf() - 0.5, 0, rng.randf() - 0.5).normalized(), rng.randf() * 0.35) * basis
			var aabb: AABB = (info[0] as Mesh).get_aabb()
			var lift: float = -aabb.position.y * basis.get_scale().y * 0.85
			mm.set_instance_transform(i, Transform3D(basis, p + Vector3(0, lift, 0)))
			var v: float = rng.randf_range(0.85, 1.12)
			mm.set_instance_color(i, Color(v, v, v))
			var em: float = 1.0 if bool(info[2]) else 0.0
			mm.set_instance_custom_data(i, Color(em, 0, 0, 0))
			if em > 0.0 and emissive_spots.size() < 6 and rng.randf() < 0.5:
				emissive_spots.append(p + Vector3(0, 0.8, 0))
		var mi := MultiMeshInstance3D.new()
		mi.name = "Props_" + k
		mi.multimesh = mm
		mi.material_override = _prop_material(info[1], preset.prop_emission if bool(info[2]) else Color.BLACK)
		parent.add_child(mi)
	_build_trees(parent, by_kind)
	for p: Vector3 in emissive_spots:
		var l := OmniLight3D.new()
		l.light_color = preset.prop_emission.lightened(0.2)
		l.light_energy = 0.9
		l.omni_range = 3.0
		l.position = p
		parent.add_child(l)
		lights.append(l)


func _build_trees(parent: Node3D, _by_kind: Dictionary) -> void:
	if not (preset.props.has("tree") or preset.props.has("pine")):
		return
	var pine: bool = preset.props.has("pine")
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.1
	trunk.bottom_radius = 0.14
	trunk.height = 0.7
	trunk.radial_segments = 5
	var crown: Mesh
	if pine:
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = 0.6
		c.height = 1.6
		c.radial_segments = 6
		crown = c
	else:
		var s := SphereMesh.new()
		s.radius = 0.62
		s.height = 1.0
		s.radial_segments = 7
		s.rings = 4
		crown = s
	var n: int = int(14 * preset.prop_density)
	var mt := MultiMesh.new()
	mt.transform_format = MultiMesh.TRANSFORM_3D
	mt.use_colors = true
	mt.use_custom_data = true
	mt.mesh = trunk
	mt.instance_count = n
	var mc := MultiMesh.new()
	mc.transform_format = MultiMesh.TRANSFORM_3D
	mc.use_colors = true
	mc.use_custom_data = true
	mc.mesh = crown
	mc.instance_count = n
	var placed: int = 0
	var tries: int = 0
	while placed < n and tries < 400:
		tries += 1
		var mx: float = rng.randf_range(0, Levels.MAP_W)
		var my: float = rng.randf_range(0, Levels.MAP_H)
		if Levels.dist_to_path(level["path"], mx, my) < 60.0:
			continue
		var blocked: bool = false
		for sl: Dictionary in Defense.build_slots(int(level.get("template", 0))):
			if Vector2(sl["x"], sl["y"]).distance_to(Vector2(mx, my)) < 34.0:
				blocked = true
				break
		if blocked:
			continue
		var p: Vector3 = to_world(mx, my, height_at(mx, my))
		var s: float = rng.randf_range(0.8, 1.3)
		mt.set_instance_transform(placed, Transform3D(Basis().scaled(Vector3(s, s, s)), p + Vector3(0, 0.35 * s, 0)))
		mc.set_instance_transform(placed, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), p + Vector3(0, (0.7 + (0.8 if pine else 0.45)) * s, 0)))
		mt.set_instance_color(placed, Color.WHITE)
		var v: float = rng.randf_range(0.85, 1.1)
		mc.set_instance_color(placed, Color(v, v, v))
		mt.set_instance_custom_data(placed, Color(0, 0, 0, 0))
		mc.set_instance_custom_data(placed, Color(0, 0, 0, 0))
		placed += 1
	mt.visible_instance_count = placed
	mc.visible_instance_count = placed
	for pair: Array in [[mt, Color("#5b4030"), "TreeTrunks"], [mc, preset.prop_color_b if not pine else Color("#2f5d4a"), "TreeCrowns"]]:
		var mi := MultiMeshInstance3D.new()
		mi.name = pair[2]
		mi.multimesh = pair[0]
		mi.material_override = _prop_material(pair[1])
		parent.add_child(mi)


# ------------------------------------------------------------------ spawn hive + breach gate
func _build_portal(parent: Node3D) -> void:
	var p: Dictionary = level["path"][0]
	var base: Vector3 = to_world(p["x"], p["y"], TRENCH_H)
	base.x -= 1.6
	portal_pos = base + Vector3(0, 1.5, 0)
	var root := Node3D.new()
	root.name = "SpawnHive"
	root.position = base
	parent.add_child(root)
	# organic arch: ring of lumpy pods
	var pod := SphereMesh.new()
	pod.radius = 0.45
	pod.height = 0.8
	pod.radial_segments = 6
	pod.rings = 3
	var mat := _prop_material(preset.creep_color.darkened(0.25), preset.creep_color)
	for i: int in 11:
		var a: float = PI * float(i) / 10.0
		var mi := MeshInstance3D.new()
		mi.mesh = pod
		mi.material_override = mat
		mi.position = Vector3(0, sin(a) * 1.7, cos(a) * 1.7)
		var s: float = 0.8 + 0.35 * sin(i * 1.7)
		mi.scale = Vector3(s, s, s)
		root.add_child(mi)
	var disc := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(3.2, 3.2)
	disc.mesh = q
	var pm := ShaderMaterial.new()
	pm.shader = load("res://shaders/portal.gdshader")
	pm.set_shader_parameter("color_a", preset.creep_color.lightened(0.2))
	pm.set_shader_parameter("color_b", Color("#69f0ae"))
	disc.material_override = pm
	disc.rotation = Vector3(0, PI / 2, 0)
	disc.position = Vector3(0, 0.9, 0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(disc)
	var l := OmniLight3D.new()
	l.light_color = preset.creep_color.lightened(0.3)
	l.light_energy = 2.5
	l.omni_range = 6.0
	l.position = Vector3(0.8, 1.2, 0)
	root.add_child(l)
	lights.append(l)
	var motes: Node = load("res://scenes/fx/portal_motes.tscn").instantiate()
	(motes as Node3D).position = Vector3(0.5, 0.9, 0)
	root.add_child(motes)


func _build_gate(parent: Node3D) -> void:
	var path: Array = level["path"]
	var p: Dictionary = path[path.size() - 1]
	var base: Vector3 = to_world(p["x"], p["y"], TRENCH_H)
	base.x += 1.2
	gate_pos = base + Vector3(0, 1.4, 0)
	var root := Node3D.new()
	root.name = "BreachGate"
	root.position = base
	parent.add_child(root)
	var stone := _prop_material(Color("#8a8796"))
	var trim := _prop_material(Color("#b08a3c"), Color("#ffb74d"))
	for side: float in [-1.0, 1.0]:
		var pil := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.9, 3.4, 0.9)
		pil.mesh = b
		pil.material_override = stone
		pil.position = Vector3(0, 1.7, side * 1.55)
		root.add_child(pil)
		var cap := MeshInstance3D.new()
		var cb := BoxMesh.new()
		cb.size = Vector3(1.1, 0.25, 1.1)
		cap.mesh = cb
		cap.material_override = trim
		cap.position = Vector3(0, 3.45, side * 1.55)
		root.add_child(cap)
	var lintel := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(1.0, 0.6, 4.2)
	lintel.mesh = lb
	lintel.material_override = stone
	lintel.position = Vector3(0, 3.8, 0)
	root.add_child(lintel)
	var core := MeshInstance3D.new()
	core.name = "Core"
	var s := SphereMesh.new()
	s.radius = 0.6
	s.height = 1.2
	s.radial_segments = 10
	s.rings = 6
	core.mesh = s
	var cm := ShaderMaterial.new()
	cm.shader = load("res://shaders/breach_core.gdshader")
	core.material_override = cm
	core.position = Vector3(0.3, 1.5, 0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	var l := OmniLight3D.new()
	l.name = "CoreLight"
	l.light_color = Color("#ff5a4a")
	l.light_energy = 2.2
	l.omni_range = 6.0
	l.position = Vector3(-0.5, 1.6, 0)
	root.add_child(l)
	lights.append(l)
	var em: Node = load("res://scenes/fx/breach_embers.tscn").instantiate()
	(em as Node3D).position = Vector3(0, 1.4, 0)
	root.add_child(em)
