class_name FieldView
extends Node2D
## Draws a level (preview) or a live Battle with Node2D _draw. Read-only view of sim state.
## Map space is Levels.MAP_W x Levels.MAP_H; the host Control scales this node to fit.

const DMG_COLORS := {"kinetic": Color("#b0bec5"), "thermal": Color("#ff7043"), "energy": Color("#ffee58"), "cold": Color("#80deea")}

var level: Dictionary = {}
var battle: Battle = null
var slots: Array = []
var highlight_slot: int = -1
var selected_unit: int = -1
var selected_tower: int = -1
var debug: bool = false
var anim_t: float = 0.0
var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font


func _process(delta: float) -> void:
	anim_t += delta
	queue_redraw()


func show_level(l: Dictionary, s: Array = [], hl: int = -1) -> void:
	level = l
	battle = null
	slots = s
	highlight_slot = hl
	queue_redraw()


func show_battle(b: Battle) -> void:
	battle = b
	level = b.level
	slots = []
	queue_redraw()


func _draw() -> void:
	if level.is_empty():
		return
	if _font == null:
		_font = ThemeDB.fallback_font
	_draw_ground()
	for sl: Dictionary in slots:
		var hl: bool = int(sl["id"]) == highlight_slot
		_dashed_circle(Vector2(sl["x"], sl["y"]), 17.0, Color("#ffd54f") if hl else Color(1, 1, 1, 0.3), 3.0 if hl else 1.5)
	if battle == null:
		for t: Dictionary in level["towers"]:
			var st: Dictionary = DB.tower_stats(t["type"], int(t["level"]), String(t.get("path", "")))
			var col: Color = Color.html(String(DB.tower(t["type"])["color"]))
			var p := Vector2(t["x"], t["y"])
			draw_arc(p, float(st["range"]), 0, TAU, 64, Color(col, 0.33), 2.0)
			_tower_glyph(String(t["type"]), p, 13.0 + int(t["level"]) * 2.0, col, 0.0, Vector2.RIGHT)
			_text("T%d%s" % [int(t["level"]), String(t.get("path", ""))], p + Vector2(16, -14), 16, Color.WHITE)
		return
	_draw_towers()
	for u: Battle.SimUnit in battle.units:
		_draw_unit(u)
	_draw_fx()


func _draw_ground() -> void:
	draw_rect(Rect2(0, 0, Levels.MAP_W, Levels.MAP_H), Color("#10151c"))
	var g := Color("#1a2230")
	var x: float = 0.0
	while x < Levels.MAP_W:
		draw_line(Vector2(x, 0), Vector2(x, Levels.MAP_H), g, 1.0)
		x += 40.0
	var y: float = 0.0
	while y < Levels.MAP_H:
		draw_line(Vector2(0, y), Vector2(Levels.MAP_W, y), g, 1.0)
		y += 40.0
	var pts := PackedVector2Array()
	for p: Dictionary in level["path"]:
		pts.append(Vector2(p["x"], p["y"]))
	for wc: Array in [[34.0, Color("#2a2f3a")], [26.0, Color("#3a3226")]]:
		draw_polyline(pts, wc[1], wc[0], true)
		for p: Vector2 in pts:
			draw_circle(p, float(wc[0]) / 2.0, wc[1])
	# flow chevrons along the path
	var path: Array = level["path"]
	var l: float = Levels.path_length(path)
	var s: float = fmod(anim_t * 30.0, 60.0)
	while s < l:
		var a: Dictionary = Levels.point_at(path, s)
		var b: Dictionary = Levels.point_at(path, s + 6.0)
		var pa := Vector2(a["x"], a["y"])
		var dir: Vector2 = (Vector2(b["x"], b["y"]) - pa).normalized()
		var n := Vector2(-dir.y, dir.x)
		draw_polyline(PackedVector2Array([pa - dir * 4 + n * 5, pa + dir * 3, pa - dir * 4 - n * 5]), Color(1, 1, 1, 0.08), 2.0)
		s += 60.0
	var st: Vector2 = pts[0]
	var en: Vector2 = pts[pts.size() - 1]
	draw_rect(Rect2(st.x, st.y - 22, 10, 44), Color("#66bb6a"))
	draw_rect(Rect2(en.x - 10, en.y - 22, 10, 44), Color("#ef5350"))
	_text("SPAWN", Vector2(minf(st.x + 14, Levels.MAP_W - 60), st.y - 26), 12, Color("#cccccc"))
	_text("BREACH", Vector2(maxf(0, en.x - 60), en.y - 26), 12, Color("#cccccc"))


func _draw_towers() -> void:
	for t: Battle.SimTower in battle.towers:
		var p := Vector2(t.x, t.y)
		var col: Color = Color.html(String(t.def["color"]))
		if not t.alive:
			draw_circle(p, 9.0, Color("#333333"))
			draw_line(p + Vector2(-7, -7), p + Vector2(7, 7), Color("#555555"), 2.0)
			draw_line(p + Vector2(-7, 7), p + Vector2(7, -7), Color("#555555"), 2.0)
			continue
		var sel: bool = selected_tower == t.id
		if debug or sel:
			draw_arc(p, float(t.stats["range"]), 0, TAU, 72, Color("#ffd54f", 0.55) if sel else Color(col, 0.27), 2.0 if sel else 1.0)
		if t.over_t > 0.0:
			draw_circle(p, 19.0 + sin(anim_t * 20.0) * 2.0, Color(col, 0.25))
		var aim := Vector2.RIGHT
		var tgt: Battle.SimUnit = battle.unit_by_id(t.last_target) if t.last_target > 0 else null
		if tgt != null:
			aim = (Vector2(tgt.x, tgt.y) - p).normalized()
		_tower_glyph(t.type, p, 9.0 + t.level * 2.0, Color.WHITE if t.flash > 0.0 else col, t.over_t, aim)
		if sel:
			draw_rect(Rect2(p - Vector2(18, 18), Vector2(36, 36)), Color("#ffd54f"), false, 2.0)
		_bar(p + Vector2(-14, 15), 28.0, t.hp / t.max_hp, Color("#ef5350"))
		if t.stun_t > 0.0:
			_text("EMP", p + Vector2(-11, -15), 11, Color("#b388ff"))
			draw_arc(p, 14.0, anim_t * 6.0, anim_t * 6.0 + 4.0, 12, Color("#b388ff"), 2.0)
		_text("T%d%s" % [t.level, t.path], p + Vector2(12, -8), 10, Color.WHITE)
		if debug:
			_text(t.last_action, p + Vector2(-20, 30), 10, Color.WHITE)


## Distinct silhouettes per archetype.
func _tower_glyph(type: String, p: Vector2, r: float, col: Color, over: float, aim: Vector2) -> void:
	var dark := Color(0, 0, 0, 0.85)
	match type:
		"gun":
			draw_line(p, p + aim * (r + 8.0), Color("#cfd8dc"), 4.0)
			draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), col)
			draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), dark, false, 2.0)
			draw_circle(p, r * 0.35, dark)
		"flame":
			var tri := PackedVector2Array([p + Vector2(0, -r * 1.25), p + Vector2(r, r), p + Vector2(-r, r)])
			draw_colored_polygon(tri, col)
			draw_polyline(_closed(tri), dark, 2.0)
			var fl: float = 0.5 + 0.2 * sin(anim_t * 18.0 + p.x)
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r * fl), p + Vector2(r * 0.4, r * 0.6), p + Vector2(-r * 0.4, r * 0.6)]), Color("#ffe082"))
		"tesla":
			var hex := PackedVector2Array()
			for i: int in 6:
				hex.append(p + Vector2.from_angle(TAU * i / 6.0) * r * 1.1)
			draw_colored_polygon(hex, col)
			draw_polyline(_closed(hex), dark, 2.0)
			draw_circle(p, r * 0.45, Color("#fffde7"))
			for i: int in 3:
				var a: float = anim_t * 5.0 + TAU * i / 3.0
				draw_line(p + Vector2.from_angle(a) * r * 0.5, p + Vector2.from_angle(a + 0.4) * r * 1.4, Color(col, 0.7), 1.5)
		"frost":
			var dia := PackedVector2Array([p + Vector2(0, -r * 1.2), p + Vector2(r, 0), p + Vector2(0, r * 1.2), p + Vector2(-r, 0)])
			draw_colored_polygon(dia, col)
			draw_polyline(_closed(dia), dark, 2.0)
			for i: int in 3:
				var d: Vector2 = Vector2.from_angle(PI * i / 3.0) * r * 0.7
				draw_line(p - d, p + d, Color.WHITE, 1.5)
		"pulse":
			draw_circle(p, r, col)
			draw_arc(p, r, 0, TAU, 24, dark, 2.0)
			var ph: float = fmod(anim_t * 1.5, 1.0)
			draw_arc(p, r * (0.3 + 0.6 * ph), 0, TAU, 24, Color(1, 1, 1, 1.0 - ph), 2.0)
			draw_circle(p, r * 0.25, Color("#4a148c"))
		"mortar":
			var oct := PackedVector2Array()
			for i: int in 8:
				oct.append(p + Vector2.from_angle(TAU * (i + 0.5) / 8.0) * r * 1.15)
			draw_colored_polygon(oct, col)
			draw_polyline(_closed(oct), dark, 2.0)
			draw_line(p, p + (aim + Vector2(0, -0.8)).normalized() * (r + 4.0), Color("#3e2723"), 7.0)
			draw_circle(p, r * 0.4, Color("#5d4037"))
		_:
			draw_circle(p, r, col)
	if over > 0.0:
		draw_arc(p, r + 5.0, 0, TAU, 24, Color("#fff176"), 2.0)


func _draw_unit(u: Battle.SimUnit) -> void:
	var p := Vector2(u.x, u.y)
	var r: float = float(u.def["radius"])
	var col: Color = Color.WHITE if u.flash > 0.0 else Color.html(String(u.def["color"]))
	var sel: bool = selected_unit == u.id
	if sel:
		draw_arc(p, r + 7.0, 0, TAU, 32, Color("#ffd54f"), 2.0)
		draw_arc(p, float(u.def["range"]), 0, TAU, 48, Color("#ffd54f", 0.27), 1.0)
	match String(u.def["race"]):
		"technological":
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r * 1.2), p + Vector2(r * 1.1, 0), p + Vector2(0, r * 1.2), p + Vector2(-r * 1.1, 0)]), col)
		"adaptable":
			var blob := PackedVector2Array()
			for i: int in 7:
				blob.append(p + Vector2.from_angle(TAU * i / 7.0) * r * (1.0 + 0.15 * sin(anim_t * 4.0 + i * 1.7 + u.id)))
			draw_colored_polygon(blob, col)
		_:
			draw_circle(p, r, col)
			for i: int in 5:
				var a: float = TAU * i / 5.0 + u.s * 0.05
				draw_line(p + Vector2.from_angle(a) * r, p + Vector2.from_angle(a) * (r + 3.0), col.darkened(0.3), 2.0)
	if u.slow_t > 0.0:
		draw_arc(p, r + 1.5, 0, TAU, 20, Color("#80deea"), 2.0)
	if u.shield > 0.0:
		draw_arc(p, r + 4.0, 0, TAU, 24, Color("#40c4ff"), 2.0)
	if u.adapt_target != "":
		draw_rect(Rect2(p - Vector2(2.5, 2.5), Vector2(5, 5)), DMG_COLORS.get(u.adapt_target, Color.WHITE))
	if u.sprint_t > 0.0:
		draw_line(p + Vector2(-r - 6, -2), p + Vector2(-r - 2, -2), Color(1, 1, 1, 0.6), 1.5)
		draw_line(p + Vector2(-r - 8, 2), p + Vector2(-r - 2, 2), Color(1, 1, 1, 0.6), 1.5)
	_bar(p + Vector2(-r, -r - 7), r * 2.0, u.hp / float(u.stats["maxHp"]), Color("#66bb6a"))
	if debug or sel:
		_text(u.last_action, p + Vector2(r + 2, 3), 10, Color.WHITE)


func _draw_fx() -> void:
	for f: Dictionary in battle.fx:
		var a: float = clampf(float(f["t"]) / maxf(0.001, float(f["max_t"])), 0.0, 1.0)  # 1 -> 0
		var c: Color = f["color"]
		var from := Vector2(f["fx"], f["fy"])
		var to := Vector2(f["tx"], f["ty"])
		match String(f["kind"]):
			"shot_gun":
				draw_line(from, to, Color(c, a), 1.5)
				draw_circle(to, 2.0, Color(Color.WHITE, a))
			"shot_flame":
				var d: Vector2 = to - from
				var n := Vector2(-d.y, d.x).normalized() * 12.0
				draw_colored_polygon(PackedVector2Array([from, to + n, to - n]), Color(Color("#ff7043"), 0.45 * a))
				draw_circle(to, 8.0 * a + 3.0, Color(Color("#ffca28"), 0.6 * a))
			"shot_tesla", "chain":
				draw_polyline(_bolt(from, to, int(from.x) * 7 + int(anim_t * 30.0)), Color(Color("#fffde7"), a), 2.0)
				draw_polyline(_bolt(from, to, int(from.y) * 3 + int(anim_t * 30.0)), Color(c, a * 0.7), 1.0)
			"shot_frost":
				draw_line(from, to, Color(Color("#e0f7fa"), a), 3.0)
				draw_line(from, to, Color(c, a), 1.0)
				for i: int in 3:
					draw_circle(to + Vector2.from_angle(i * 2.1 + anim_t * 3.0) * 6.0, 1.5, Color(Color.WHITE, a))
			"shot_pulse":
				draw_line(from, to, Color(c, a * 0.6), 2.0)
				draw_arc(to, 4.0 + 10.0 * (1.0 - a), 0, TAU, 20, Color(c, a), 2.0)
			"shot_mortar":
				var k: float = 1.0 - a
				var pos: Vector2 = from.lerp(to, k) + Vector2(0, -sin(k * PI) * 60.0)
				draw_circle(pos, 4.0, Color("#3e2723"))
				draw_circle(pos, 2.0, c)
			"splash":
				var rad: float = to.x - from.x
				draw_circle(from, rad * (1.1 - 0.5 * a), Color(c, 0.18 * a))
				draw_arc(from, rad * (1.1 - 0.5 * a), 0, TAU, 32, Color(c, a), 2.0)
			"overcharge":
				draw_arc(from, 12.0 + 20.0 * (1.0 - a), 0, TAU, 32, Color(Color("#fff176"), a), 3.0)
			"heal":
				draw_line(from, to, Color(c, a), 3.0)
				draw_circle(to, 5.0, Color(c, 0.5 * a))
			"shot":
				draw_line(from, to, Color(c, a), 1.5)
			"death":
				for i: int in 6:
					var dd: Vector2 = Vector2.from_angle(TAU * i / 6.0 + from.x) * (14.0 * (1.0 - a) + 3.0)
					draw_circle(from + dd, 2.0 * a + 0.5, Color(c, a))
			"tdeath":
				draw_arc(from, 8.0 + 30.0 * (1.0 - a), 0, TAU, 32, Color(c, a), 3.0)
				draw_circle(from, 10.0 * a, Color(Color("#ff8a65"), a))
			"split":
				draw_arc(from, 6.0 + 12.0 * (1.0 - a), 0, TAU, 20, Color(c, a), 2.0)
			"shield":
				draw_arc(from, 75.0, 0, TAU, 48, Color(c, a * 0.8), 2.0)
				draw_circle(from, 75.0, Color(c, 0.06 * a))
			"emp":
				draw_arc(from, maxf(4.0, 95.0 * (1.0 - a)), 0, TAU, 48, Color(c, a), 3.0)
			_:
				draw_arc(from, 14.0, 0, TAU, 16, Color(c, a), 2.0)


func _bolt(a: Vector2, b: Vector2, seed_v: int) -> PackedVector2Array:
	var pts := PackedVector2Array([a])
	var d: Vector2 = b - a
	var n := Vector2(-d.y, d.x).normalized()
	var r := GRng.new(absi(seed_v) + 1)
	for i: int in range(1, 6):
		pts.append(a + d * (i / 6.0) + n * (r.next() - 0.5) * 14.0)
	pts.append(b)
	return pts


func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var q := p.duplicate()
	q.append(p[0])
	return q


func _bar(p: Vector2, w: float, f: float, c: Color) -> void:
	draw_rect(Rect2(p, Vector2(w, 4)), Color(0, 0, 0, 0.65))
	draw_rect(Rect2(p, Vector2(w * clampf(f, 0.0, 1.0), 4)), c)


func _dashed_circle(p: Vector2, r: float, c: Color, w: float) -> void:
	for i: int in 12:
		var a0: float = TAU * i / 12.0
		draw_arc(p, r, a0, a0 + TAU / 24.0, 4, c, w)


func _text(s: String, p: Vector2, size: int, c: Color) -> void:
	draw_string(_font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


# ------------------------------------------------------------------ picking (map space)
func unit_at(p: Vector2) -> Battle.SimUnit:
	if battle == null:
		return null
	var best: Battle.SimUnit = null
	var bd: float = 18.0
	for u: Battle.SimUnit in battle.units:
		var d: float = p.distance_to(Vector2(u.x, u.y)) - float(u.def["radius"])
		if d < bd:
			bd = d
			best = u
	return best


func tower_at(p: Vector2) -> Battle.SimTower:
	if battle == null:
		return null
	var best: Battle.SimTower = null
	var bd: float = 22.0
	for t: Battle.SimTower in battle.towers:
		var d: float = p.distance_to(Vector2(t.x, t.y))
		if d < bd:
			bd = d
			best = t
	return best


func slot_at(p: Vector2) -> int:
	var best: int = -1
	var bd: float = 22.0
	for sl: Dictionary in slots:
		var d: float = p.distance_to(Vector2(sl["x"], sl["y"]))
		if d < bd:
			bd = d
			best = int(sl["id"])
	return best
