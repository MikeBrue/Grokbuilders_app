class_name RunMapView
extends Control
## Branching run map: node buttons per layer with edges drawn in _draw().

signal node_chosen(node: Dictionary)

const KIND_ICON := {"battle": "X", "elite": "!!", "boss": "BOSS", "community": "@"}
const KIND_COLOR := {"battle": Color("#90a4ae"), "elite": Color("#ef5350"), "boss": Color("#ffb74d"), "community": Color("#4fc3f7")}

var run: Dictionary
var _pos: Dictionary = {}
var _sel: Dictionary = {}


func _init(r: Dictionary) -> void:
	run = r
	custom_minimum_size = Vector2(920, 400)
	for n: Dictionary in RunLogic.selectable_nodes(run):
		_sel[n["id"]] = true
	var depth: int = RunLogic.map_depth(run)
	var nodes: Array = run["map"]["nodes"]
	for n: Dictionary in nodes:
		var layer: Array = nodes.filter(func(m: Dictionary) -> bool: return int(m["depth"]) == int(n["depth"]))
		var i: int = layer.find(n)
		_pos[n["id"]] = Vector2(70 + int(n["depth"]) * (920 - 140) / float(maxi(1, depth - 1)), (i + 1) * 400.0 / (layer.size() + 1))
	for n: Dictionary in nodes:
		var b := Button.new()
		var kind: String = n["kind"]
		var rad: float = 34.0 if kind == "boss" else 28.0
		b.size = Vector2(rad * 2, rad * 2)
		b.position = _pos[n["id"]] - Vector2(rad, rad)
		b.text = KIND_ICON.get(kind, "?")
		var state: String = "cleared" if (run["cleared"] as Array).has(n["id"]) else ("selectable" if _sel.has(n["id"]) else "future")
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(int(rad))
		sb.set_border_width_all(3 if state == "selectable" else 2)
		var kc: Color = KIND_COLOR.get(kind, Color.GRAY)
		sb.bg_color = Color(kc, 0.45) if state == "cleared" else (Color(kc, 0.25) if state == "selectable" else Color("#141a22"))
		sb.border_color = Color("#ffd54f") if state == "selectable" else (kc if state == "cleared" else Color("#2f3a47"))
		for s: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(s, sb)
		b.add_theme_color_override("font_color", Color.WHITE if state != "future" else UI.MUTED)
		b.add_theme_color_override("font_disabled_color", UI.MUTED if state == "future" else Color.WHITE)
		b.disabled = state != "selectable"
		b.tooltip_text = "%s - level %d%s" % [kind, int(n["depth"]) + 1, (" - %s by %s" % [n["defense"]["name"], n["defense"]["author"]]) if n.has("defense") else ""]
		b.pressed.connect(func() -> void: node_chosen.emit(n))
		add_child(b)


func _draw() -> void:
	var f: Font = ThemeDB.fallback_font
	for n: Dictionary in run["map"]["nodes"]:
		for nx: Variant in n["next"]:
			var lit: bool = (run["cleared"] as Array).has(n["id"]) and ((run["cleared"] as Array).has(nx) or _sel.has(nx))
			draw_line(_pos[n["id"]], _pos[nx], Color("#ffd54f") if lit else Color("#2f3a47"), 3.0 if lit else 2.0, true)
	for n: Dictionary in run["map"]["nodes"]:
		var p: Vector2 = _pos[n["id"]]
		draw_string(f, p + Vector2(-34, 52), "%s - L%d" % [n["kind"], int(n["depth"]) + 1], HORIZONTAL_ALIGNMENT_CENTER, 68, 12, UI.MUTED)
