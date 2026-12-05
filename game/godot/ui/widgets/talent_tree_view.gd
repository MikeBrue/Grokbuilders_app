class_name TalentTreeView
extends Control
## Talent tree graph: Button nodes at (col,row) + prerequisite edges drawn with _draw().

signal talent_clicked(id: String)
signal talent_buy(id: String)
signal talent_refund(id: String)

const CW := 210.0
const RH := 130.0
const NW := 170.0
const NH := 82.0

var race: String
var selected: String = ""
var _progress: Dictionary = {}
var _buttons: Dictionary = {}


func _init(r: String) -> void:
	race = r
	var cols: int = 0
	var rows: int = 0
	for t: Dictionary in Talents.tree(race):
		cols = maxi(cols, int(t["col"]) + 1)
		rows = maxi(rows, int(t["row"]) + 1)
	custom_minimum_size = Vector2(cols * CW + 40, rows * RH + 40)
	for t: Dictionary in Talents.tree(race):
		var b := Button.new()
		b.position = _pos(t)
		b.size = Vector2(NW, NH)
		b.custom_minimum_size = Vector2(NW, NH)
		b.clip_text = true
		b.tooltip_text = String(t["description"])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		var id: String = t["id"]
		b.gui_input.connect(_node_input.bind(id))
		b.pressed.connect(func() -> void: talent_clicked.emit(id))
		add_child(b)
		_buttons[id] = b


func _pos(t: Dictionary) -> Vector2:
	return Vector2(20 + float(t["col"]) * CW, 20 + float(t["row"]) * RH)


func _node_input(e: InputEvent, id: String) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
		var mb: InputEventMouseButton = e
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			talent_refund.emit(id)
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click:
			talent_buy.emit(id)


func refresh(progress: Dictionary) -> void:
	_progress = progress
	var ts: Dictionary = {"race": race, "essence": progress["essence"], "talents": progress["talents"]}
	for t: Dictionary in Talents.tree(race):
		var id: String = t["id"]
		var b: Button = _buttons[id]
		var rank: int = Talents.rank_of(ts, id)
		var mx: int = Talents.max_rank(t)
		var prereq: bool = true
		for q: Dictionary in t["requires"]:
			if Talents.rank_of(ts, q["id"]) < int(q["rank"]):
				prereq = false
		var state: String = "maxed" if rank >= mx else ("owned" if rank > 0 else ("available" if prereq else "locked"))
		var afford: bool = bool(Talents.can_purchase(ts, id)["ok"])
		var pips: String = ""
		for i: int in mx:
			pips += "#" if i < rank else "-"
		b.text = "%s\n[%s]  %s" % [t["name"], pips, "MAX" if rank >= mx else "%d %s" % [int(t["cost"][rank]), DB.currency_name(race)]]
		var col: Color = UI.race_color(race)
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(8)
		sb.set_border_width_all(3 if id == selected else 2)
		sb.content_margin_left = 10
		sb.content_margin_top = 6
		match state:
			"maxed":
				sb.bg_color = Color(col, 0.45)
				sb.border_color = col.lightened(0.3)
			"owned":
				sb.bg_color = Color(col, 0.25)
				sb.border_color = col
			"available":
				sb.bg_color = Color("#1e2733")
				sb.border_color = UI.ACCENT if afford else Color("#4a5a6c")
			_:
				sb.bg_color = Color("#12161c")
				sb.border_color = Color("#2a323c")
		if id == selected:
			sb.border_color = Color("#ffd54f")
		for s: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			b.add_theme_stylebox_override(s, sb)
		b.add_theme_color_override("font_color", UI.TEXT if state != "locked" else UI.MUTED)
		b.add_theme_font_size_override("font_size", 13)
	queue_redraw()


func _draw() -> void:
	if _progress.is_empty():
		return
	var ts: Dictionary = {"race": race, "essence": _progress["essence"], "talents": _progress["talents"]}
	var f: Font = ThemeDB.fallback_font
	for t: Dictionary in Talents.tree(race):
		for q: Dictionary in t["requires"]:
			var src: Dictionary = Talents.def(race, q["id"])
			var a: Vector2 = _pos(src) + Vector2(NW / 2.0, NH)
			var b: Vector2 = _pos(t) + Vector2(NW / 2.0, 0)
			var met: bool = Talents.rank_of(ts, q["id"]) >= int(q["rank"])
			var col: Color = UI.race_color(race) if met else Color("#3a4757")
			var pts := PackedVector2Array()
			for i: int in 21:
				var k: float = i / 20.0
				var c1: Vector2 = a + Vector2(0, 30)
				var c2: Vector2 = b - Vector2(0, 30)
				pts.append(a.bezier_interpolate(c1, c2, b, k))
			draw_polyline(pts, col, 3.0 if met else 2.0, true)
			draw_circle(b, 4.0, col)
			if int(q["rank"]) > 1:
				draw_string(f, (a + b) / 2.0 + Vector2(6, 0), "rank %d" % int(q["rank"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.MUTED)
