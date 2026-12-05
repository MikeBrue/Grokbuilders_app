class_name UI
extends RefCounted
## Small helpers for building the code-driven UI + the shared dark theme.

const BG := Color("#0e1116")
const PANEL := Color("#161b22")
const PANEL_2 := Color("#1c232d")
const BORDER := Color("#2b3542")
const TEXT := Color("#e6edf3")
const MUTED := Color("#8b98a8")
const ACCENT := Color("#ffb74d")
const GOOD := Color("#66bb6a")
const BAD := Color("#ef5350")
const WARN := Color("#ffca28")
const INFO := Color("#4fc3f7")

static var _theme: Theme


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font_size = 15
	# HD-2D menu skin: OFL pixel fonts (art/fonts) + procedurally drawn 9-slice frames (art/ui)
	var body: Font = load("res://art/fonts/PixelifySans.ttf")
	if body != null:
		t.default_font = body
	var panel: StyleBox = _frame("res://art/ui/frame.png", PANEL, 12, 10)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", _box(PANEL, BORDER, 8, 1))
	var btn: StyleBox = _frame("res://art/ui/button.png", Color("#24303d"), 10, 5)
	t.set_stylebox("normal", "Button", btn)
	var hov: StyleBox = btn.duplicate()
	_tint(hov, Color(1.25, 1.2, 1.1))
	t.set_stylebox("hover", "Button", hov)
	var pr: StyleBox = btn.duplicate()
	_tint(pr, Color(1.5, 1.15, 0.7))
	t.set_stylebox("pressed", "Button", pr)
	t.set_stylebox("hover_pressed", "Button", pr)
	var dis: StyleBox = btn.duplicate()
	_tint(dis, Color(0.6, 0.6, 0.65))
	t.set_stylebox("disabled", "Button", dis)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_disabled_color", "Button", Color("#5c6773"))
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", ACCENT)
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("normal", "LineEdit", _box(Color("#0b0f14"), BORDER, 4, 1))
	t.set_stylebox("normal", "TextEdit", _box(Color("#0b0f14"), BORDER, 4, 1))
	t.set_stylebox("panel", "TabContainer", _box(PANEL, BORDER, 6, 1))
	t.set_stylebox("panel", "GraphEdit", _box(Color("#0b0f14"), BORDER, 4, 1))
	t.set_stylebox("panel", "PopupMenu", _box(PANEL_2, BORDER, 4, 1))
	t.set_stylebox("normal", "OptionButton", btn)
	t.set_stylebox("hover", "OptionButton", hov)
	t.set_stylebox("pressed", "OptionButton", pr)
	t.set_color("font_color", "CheckBox", TEXT)
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(st, "CheckBox", StyleBoxEmpty.new())
	t.set_color("font_pressed_color", "CheckBox", TEXT)
	t.set_color("font_hover_pressed_color", "CheckBox", Color.WHITE)
	# GraphNode
	var gn := _box(Color("#1b222c"), Color("#3a4757"), 6, 1)
	gn.content_margin_left = 8
	gn.content_margin_right = 8
	gn.content_margin_top = 4
	gn.content_margin_bottom = 6
	t.set_stylebox("panel", "GraphNode", gn)
	var gns := gn.duplicate() as StyleBoxFlat
	gns.border_color = ACCENT
	gns.set_border_width_all(2)
	t.set_stylebox("panel_selected", "GraphNode", gns)
	var tb := _box(Color("#26313f"), Color("#3a4757"), 6, 1)
	tb.corner_radius_bottom_left = 0
	tb.corner_radius_bottom_right = 0
	tb.content_margin_left = 8
	tb.content_margin_top = 3
	tb.content_margin_bottom = 3
	t.set_stylebox("titlebar", "GraphNode", tb)
	var tbs := tb.duplicate() as StyleBoxFlat
	tbs.border_color = ACCENT
	t.set_stylebox("titlebar_selected", "GraphNode", tbs)
	t.set_font_size("font_size", "GraphNode", 13)
	_theme = t
	return t


## 9-slice pixel frame (nearest-filtered); falls back to a flat box if the texture is missing.
static func _frame(path: String, fallback: Color, mx: int, my: int) -> StyleBox:
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	if tex == null:
		var b := _box(fallback, BORDER, 6, 1)
		b.content_margin_left = mx
		b.content_margin_right = mx
		b.content_margin_top = my
		b.content_margin_bottom = my
		return b
	var s := StyleBoxTexture.new()
	s.texture = tex
	for side: int in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		s.set_texture_margin(side, 8)
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = my
	s.content_margin_bottom = my
	s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	return s


static func _tint(s: StyleBox, c: Color) -> void:
	if s is StyleBoxTexture:
		(s as StyleBoxTexture).modulate_color = c
	elif s is StyleBoxFlat:
		(s as StyleBoxFlat).bg_color *= c


static func _box(bg: Color, border: Color, radius: int, bw: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	return s


static func label(text: String, size: int = 15, color: Color = TEXT, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 60
	return l


static func muted(text: String, size: int = 13, wrap: bool = true) -> Label:
	return label(text, size, MUTED, wrap)


static var _title_font: Font


static func title(text: String, size: int = 20, color: Color = ACCENT) -> Label:
	var l: Label = label(text, size, color)
	if _title_font == null:
		_title_font = load("res://art/fonts/Silkscreen-Regular.ttf")
	if _title_font != null:
		l.add_theme_font_override("font", _title_font)
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
		l.add_theme_constant_override("shadow_offset_x", 2)
		l.add_theme_constant_override("shadow_offset_y", 2)
	return l


static func button(text: String, cb: Callable = Callable(), tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


static func primary(text: String, cb: Callable = Callable()) -> Button:
	var b: Button = button(text, cb)
	b.add_theme_color_override("font_color", Color("#1b1206"))
	b.add_theme_color_override("font_hover_color", Color.BLACK)
	var s := _box(ACCENT, ACCENT.lightened(0.2), 6, 1)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 5
	s.content_margin_bottom = 5
	b.add_theme_stylebox_override("normal", s)
	var h := s.duplicate() as StyleBoxFlat
	h.bg_color = ACCENT.lightened(0.15)
	b.add_theme_stylebox_override("hover", h)
	return b


static func danger(text: String, cb: Callable = Callable()) -> Button:
	var b: Button = button(text, cb)
	b.add_theme_color_override("font_color", BAD.lightened(0.2))
	return b


static func panel(child: Control = null) -> PanelContainer:
	var p := PanelContainer.new()
	if child != null:
		p.add_child(child)
	return p


static func vbox(sep: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func vpanel(sep: int = 8) -> Array:
	## Returns [PanelContainer, VBoxContainer]
	var v: VBoxContainer = vbox(sep)
	return [panel(v), v]


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func dot(color: Color, size: int = 12) -> ColorRect:
	var c := ColorRect.new()
	c.color = color
	c.custom_minimum_size = Vector2(size, size)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return c


static func chip(text: String, color: Color = MUTED) -> PanelContainer:
	var p := PanelContainer.new()
	var s := _box(Color(color, 0.15), Color(color, 0.6), 10, 1)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 1
	s.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", s)
	p.add_child(label(text, 12, color.lightened(0.3)))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return p


static func option(items: Array, selected: String, on_change: Callable) -> OptionButton:
	## items: [[value, label], ...]
	var o := OptionButton.new()
	var idx: int = 0
	for i: int in items.size():
		o.add_item(String(items[i][1]), i)
		o.set_item_metadata(i, items[i][0])
		if String(items[i][0]) == selected:
			idx = i
	o.select(idx)
	o.item_selected.connect(func(i: int) -> void: on_change.call(o.get_item_metadata(i)))
	return o


static func checkbox(text: String, on: bool, on_toggle: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.toggled.connect(on_toggle)
	return c


static func clear(n: Node) -> void:
	for c: Node in n.get_children():
		n.remove_child(c)
		c.queue_free()


static func race_color(race: String) -> Color:
	return Color.html(String(DB.race_info(race)["color"]))


static func race_name(race: String) -> String:
	return "%s %s" % [DB.race_info(race)["icon"], DB.race_info(race)["name"]]


static func race_options() -> Array:
	var out: Array = []
	for r: String in DB.RACES:
		out.append([r, race_name(r)])
	return out


static func tier_options() -> Array:
	var out: Array = []
	for t: String in Defense.budget_tiers().keys():
		var d: Dictionary = Defense.tier(t)
		out.append([t, "%s (def %d / atk %d, quota %d)" % [d["name"], int(d["defense"]), int(d["attack"]), int(d["quota"])]])
	return out


static func map_options() -> Array:
	var out: Array = []
	for i: int in DB.map_count():
		out.append([str(i), "Map %d" % (i + 1)])
	return out


## Scrollable full-screen page with a vertical layout.
static func page() -> Array:
	var sc := ScrollContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 14)
	sc.add_child(m)
	var v: VBoxContainer = vbox(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(v)
	return [sc, v]
