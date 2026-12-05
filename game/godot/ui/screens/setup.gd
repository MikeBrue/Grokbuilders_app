extends Screen
## Pre-battle setup: intel preview, composition vs budget, spawn order, per-unit gambit graphs.

static var roster_memory: Dictionary = {}  # race -> {groups: [{unitType, count}], interleave}

var spec: Dictionary
var lo: Loadout
var budget: int
var mem: Dictionary
var current: String
var editor: GambitGraphEditor
var _comp: VBoxContainer
var _order: VBoxContainer
var _issues: VBoxContainer
var _tabs: HBoxContainer
var _editor_host: VBoxContainer
var _launch: Button


static func roster_sequence(groups: Array, interleave: bool) -> Array[String]:
	var out: Array[String] = []
	if not interleave:
		for g: Dictionary in groups:
			for i: int in int(g["count"]):
				out.append(String(g["unitType"]))
		return out
	var left: Array[int] = []
	for g: Dictionary in groups:
		left.append(int(g["count"]))
	while left.any(func(n: int) -> bool: return n > 0):
		for i: int in groups.size():
			if left[i] > 0:
				out.append(String(groups[i]["unitType"]))
				left[i] -= 1
	return out


func setup(_p: Dictionary) -> void:
	spec = Progression.spec
	if spec.is_empty():
		go.call_deferred("home")
		return
	var race: String = spec["race"]
	var level: Dictionary = spec["level"]
	lo = spec["loadout"]
	budget = int(level["budget"]) + lo.budget_bonus
	if not roster_memory.has(race):
		roster_memory[race] = {"groups": [], "interleave": true}
	mem = roster_memory[race]
	mem["groups"] = (mem["groups"] as Array).filter(func(g: Dictionary) -> bool: return lo.unit_types.has(String(g["unitType"])))
	current = lo.unit_types[0]
	var pg: Array = UI.page()
	add_child(pg[0])
	var v: VBoxContainer = pg[1]
	_launch = UI.primary("> Launch wave", launch)
	_launch.add_theme_font_size_override("font_size", 18)
	v.add_child(topbar("Pre-battle setup - %s" % spec["title"], [currency_chip(race), _launch]))
	var top: HBoxContainer = UI.hbox(12)
	v.add_child(top)
	# ---- intel
	var ip: Array = UI.vpanel(6)
	ip[0].custom_minimum_size = Vector2(520, 0)
	ip[1].add_child(UI.label("Intel: %s%s" % [level["name"], " (%s)" % level["kind"] if spec["mode"] == "run" else ""], 17, UI.ACCENT))
	var rules: Dictionary = spec.get("rules", {})
	var rtxt: String = ""
	if not rules.is_empty():
		rtxt = " Rules: your talents apply." if bool(rules.get("talents", false)) else " Rules: normalized (no talent stats; all gambit nodes; %d slots)." % lo.max_actions
	ip[1].add_child(UI.muted("Defender: %s. Scouting shows tower positions, archetypes, tiers and upgrade paths - never the defender's tower gambit graphs.%s" % [spec["defenderLabel"], rtxt]))
	var fh := FieldHost.new(500)
	fh.view.show_level(level)
	ip[1].add_child(fh)
	ip[1].add_child(UI.label("Breach quota: %d units must reach the red breach line. Once launched the battle is fully autonomous." % int(level["quota"]), 14, UI.TEXT, true))
	for t: String in DB.tower_types():
		var xs: Array = (level["towers"] as Array).filter(func(x: Dictionary) -> bool: return x["type"] == t)
		if xs.is_empty():
			continue
		var td: Dictionary = DB.tower(t)
		var tiers: PackedStringArray = []
		for x: Dictionary in xs:
			var ps: String = String(x.get("path", ""))
			tiers.append("T%d%s" % [int(x["level"]), (" " + String(td["paths"][ps]["name"])) if ps != "" else ""])
		var row: HBoxContainer = UI.hbox(6)
		row.add_child(UI.dot(DB.color(td["color"])))
		row.add_child(UI.label("%dx %s (%s) - %s" % [xs.size(), td["name"], td["damageType"], ", ".join(tiers)], 13))
		ip[1].add_child(row)
	top.add_child(ip[0])
	# ---- composition
	var cp: Array = UI.vpanel(6)
	cp[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cp[1].add_child(UI.label("Composition", 17, UI.ACCENT))
	_comp = UI.vbox(6)
	cp[1].add_child(_comp)
	_order = UI.vbox(4)
	cp[1].add_child(_order)
	_issues = UI.vbox(2)
	cp[1].add_child(_issues)
	top.add_child(cp[0])
	if not rules.is_empty() and not bool(rules.get("talents", false)):
		var np: Array = UI.vpanel(4)
		np[0].custom_minimum_size = Vector2(300, 0)
		np[1].add_child(UI.label("Normalized rules", 16, UI.ACCENT))
		np[1].add_child(UI.muted("Talent and boon stats are off for fairness. Every gambit node is available."))
		top.add_child(np[0])
	else:
		var bs: PanelContainer = bonus_summary(race, Progression.run if spec["mode"] == "run" else {})
		bs.custom_minimum_size = Vector2(300, 0)
		top.add_child(bs)
	# ---- gambits
	var gp: Array = UI.vpanel(6)
	var gh: HBoxContainer = UI.hbox(8)
	gh.add_child(UI.label("Gambit graphs", 17, UI.ACCENT))
	gh.add_child(UI.muted("edits are saved to your %s profile" % UI.race_name(race), 12, false))
	gp[1].add_child(gh)
	_tabs = UI.hbox(4)
	gp[1].add_child(_tabs)
	_editor_host = UI.vbox(0)
	gp[1].add_child(_editor_host)
	v.add_child(gp[0])
	render_comp()
	open_editor(current)


func spent() -> int:
	var s: int = 0
	for g: Dictionary in mem["groups"]:
		s += int(g["count"]) * int(DB.unit(g["unitType"])["cost"])
	return s


func add(ut: String, n: int) -> void:
	var cost: int = int(DB.unit(ut)["cost"])
	if n > 0:
		n = mini(n, floori(float(budget - spent()) / float(cost)))
		if n <= 0:
			toast("Not enough budget.", true)
			return
	var grp: Dictionary = {}
	for g: Dictionary in mem["groups"]:
		if g["unitType"] == ut:
			grp = g
	if grp.is_empty():
		grp = {"unitType": ut, "count": 0}
		(mem["groups"] as Array).append(grp)
	grp["count"] = maxi(0, int(grp["count"]) + n)
	if int(grp["count"]) == 0:
		(mem["groups"] as Array).erase(grp)
	render_comp()


## Fill the budget the way a player would: max out the first/cheapest units (used by autoplay).
func auto_fill() -> void:
	mem["groups"] = []
	var types: Array[String] = lo.unit_types.duplicate()
	for ut: String in types:
		if budget - spent() >= int(DB.unit(ut)["cost"]):
			add(ut, maxi(1, floori(float(budget) / float(types.size()) / float(DB.unit(ut)["cost"]))))
	var cheapest: String = types[0]
	for ut: String in types:
		if int(DB.unit(ut)["cost"]) < int(DB.unit(cheapest)["cost"]):
			cheapest = ut
	if budget - spent() >= int(DB.unit(cheapest)["cost"]):
		add(cheapest, 999)


func render_comp() -> void:
	UI.clear(_comp)
	var sp: int = spent()
	var bh: HBoxContainer = UI.hbox(8)
	var bar := ProgressBar.new()
	bar.max_value = budget
	bar.value = sp
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(220, 14)
	bh.add_child(bar)
	bh.add_child(UI.label("Budget %d / %d" % [sp, budget]))
	if lo.budget_bonus != 0:
		bh.add_child(UI.muted("(incl. +%d from talents/boons)" % lo.budget_bonus, 12, false))
	_comp.add_child(bh)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for ut: String in lo.unit_types:
		grid.add_child(_unit_card(ut))
	_comp.add_child(grid)
	# spawn order
	UI.clear(_order)
	var oh: HBoxContainer = UI.hbox(8)
	oh.add_child(UI.label("Spawn order", 15, UI.ACCENT))
	oh.add_child(UI.checkbox("interleave groups", bool(mem["interleave"]), func(on: bool) -> void:
		mem["interleave"] = on
		render_comp.call_deferred()))
	oh.add_child(UI.button("clear", func() -> void:
		mem["groups"] = []
		render_comp()))
	_order.add_child(oh)
	var groups: Array = mem["groups"]
	if groups.is_empty():
		_order.add_child(UI.muted("Add units above. Groups spawn top to bottom."))
	for i: int in groups.size():
		var g: Dictionary = groups[i]
		var r: HBoxContainer = UI.hbox(6)
		r.add_child(UI.dot(DB.color(DB.unit(g["unitType"])["color"])))
		r.add_child(UI.label("%s x %d" % [DB.unit(g["unitType"])["name"], int(g["count"])]))
		var up: Button = UI.button("^", _swap.bind(i, i - 1))
		up.disabled = i == 0
		var dn: Button = UI.button("v", _swap.bind(i, i + 1))
		dn.disabled = i == groups.size() - 1
		r.add_child(up)
		r.add_child(dn)
		_order.add_child(r)
	var seq: Array[String] = roster_sequence(groups, bool(mem["interleave"]))
	var flow := HFlowContainer.new()
	for k: int in mini(60, seq.size()):
		var d: ColorRect = UI.dot(DB.color(DB.unit(seq[k])["color"]), 10)
		d.tooltip_text = DB.unit(seq[k])["name"]
		flow.add_child(d)
	_order.add_child(flow)
	check_issues()


func _swap(i: int, j: int) -> void:
	var g: Array = mem["groups"]
	var t: Variant = g[i]
	g[i] = g[j]
	g[j] = t
	render_comp()


func _unit_card(ut: String) -> Control:
	var def: Dictionary = DB.unit(ut)
	var st: Dictionary = lo.modifiers.resolve_unit_stats(ut)
	var count: int = 0
	for g: Dictionary in mem["groups"]:
		if g["unitType"] == ut:
			count = int(g["count"])
	var pv: Array = UI.vpanel(2)
	pv[0].custom_minimum_size = Vector2(300, 0)
	pv[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col: Color = DB.color(def["color"])
	var hh: HBoxContainer = UI.hbox(6)
	hh.add_child(UI.dot(col))
	hh.add_child(UI.label(String(def["name"]), 15, col))
	hh.add_child(UI.spacer())
	hh.add_child(UI.chip("cost %d" % int(def["cost"]), UI.ACCENT))
	pv[1].add_child(hh)
	pv[1].add_child(UI.muted(String(def["blurb"]), 12))
	pv[1].add_child(UI.label("HP %d - SPD %d - DMG %.1f - RNG %d" % [Util.js_round(st["maxHp"]), Util.js_round(st["speed"]), float(st["damage"]), int(def["range"])], 12))
	var res: PackedStringArray = []
	for k: String in DB.DAMAGE_TYPES:
		var rv: float = float(st["resist"][k])
		if absf(rv) > 0.001:
			res.append("%s %s%d%%" % [k, "+" if rv > 0 else "", Util.js_round(rv * 100.0)])
	pv[1].add_child(UI.muted("Regen %.1f/s - Resist: %s" % [float(st["regen"]), ", ".join(res) if not res.is_empty() else "none"], 12))
	pv[1].add_child(UI.muted("Abilities: %s" % ", ".join(PackedStringArray(def["abilities"])), 12))
	var stp: HBoxContainer = UI.hbox(4)
	var minus: Button = UI.button("-", func() -> void: add(ut, -5 if Input.is_key_pressed(KEY_SHIFT) else -1), "Shift = 5")
	stp.add_child(minus)
	stp.add_child(UI.label(str(count), 16, UI.ACCENT))
	stp.add_child(UI.button("+", func() -> void: add(ut, 5 if Input.is_key_pressed(KEY_SHIFT) else 1), "Shift = 5"))
	stp.add_child(UI.button("max", func() -> void: add(ut, 999), "Spend remaining budget on this unit"))
	pv[1].add_child(stp)
	var sb := StyleBoxFlat.new()
	sb.bg_color = UI.PANEL_2
	sb.border_color = col if count > 0 else UI.BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	pv[0].add_theme_stylebox_override("panel", sb)
	return pv[0]


func graph_ok(ut: String) -> bool:
	return bool(GraphModel.validate(Progression.graph_for(ut), {"abilities": DB.unit(ut)["abilities"], "allowedTypes": lo.allowed_node_types, "maxActions": lo.max_actions})["ok"])


func open_editor(ut: String) -> void:
	current = ut
	UI.clear(_editor_host)
	editor = GambitGraphEditor.new({"graph": Progression.graph_for(ut), "abilities": DB.unit(ut)["abilities"], "allowedTypes": lo.allowed_node_types,
		"maxActions": lo.max_actions, "onReset": func() -> Dictionary: return GambitDefaults.default_graph(ut), "height": 480})
	editor.graph_changed.connect(func(g: Dictionary, _v: Dictionary) -> void:
		Progression.set_graph(ut, g)
		render_tabs()
		check_issues())
	_editor_host.add_child(editor)
	render_tabs()


func render_tabs() -> void:
	UI.clear(_tabs)
	for ut: String in lo.unit_types:
		var b: Button = UI.button("%s%s" % [DB.unit(ut)["name"], "" if graph_ok(ut) else "  (!)"], open_editor.bind(ut))
		b.toggle_mode = true
		b.button_pressed = ut == current
		b.add_theme_color_override("font_color", DB.color(DB.unit(ut)["color"]) if graph_ok(ut) else UI.BAD)
		_tabs.add_child(b)


func check_issues() -> void:
	UI.clear(_issues)
	var groups: Array = mem["groups"]
	if groups.is_empty():
		_issues.add_child(UI.label("No units in the wave.", 13, UI.BAD))
	var seen: Dictionary = {}
	for g: Dictionary in groups:
		var u: String = g["unitType"]
		if seen.has(u):
			continue
		seen[u] = true
		if not graph_ok(u):
			_issues.add_child(UI.label("%s: gambit graph has errors - default brain will be used." % DB.unit(u)["name"], 13, UI.WARN, true))
	_launch.disabled = groups.is_empty()


func launch() -> void:
	if (mem["groups"] as Array).is_empty():
		return
	var roster: Array[String] = roster_sequence(mem["groups"], bool(mem["interleave"]))
	var graphs: Dictionary = {}
	for u: String in roster:
		if not graphs.has(u):
			graphs[u] = GraphModel.clone(Progression.graph_for(u))
	spec["roster"] = roster
	spec["graphs"] = graphs
	go("battle")
