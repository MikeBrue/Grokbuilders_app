extends Screen
## Gambit Lab: edit one race's saved graphs outside a run; practice range (mono-unit, full budget).

var race: String
var lo: Loadout
var cur: String
var editor: GambitGraphEditor
var _tabs: HBoxContainer
var _host: VBoxContainer
var _out: VBoxContainer


func setup(p: Dictionary) -> void:
	race = p.get("race", "biological")
	lo = RunLogic.build_loadout(race, Progression.progress(race))
	cur = DB.units_of_race(race)[0]
	var pg: Array = UI.page()
	add_child(pg[0])
	var v: VBoxContainer = pg[1]
	v.add_child(topbar("%s Gambit Lab" % UI.race_name(race), [currency_chip(race)]))
	var pv: Array = UI.vpanel(8)
	pv[1].add_child(UI.muted("Graphs are saved per unit type in your %s profile and used in every run. Locked node types unlock via this race's talents (or temporarily via in-run rewards)." % DB.race_info(race)["name"]))
	_tabs = UI.hbox(4)
	pv[1].add_child(_tabs)
	_host = UI.vbox(0)
	pv[1].add_child(_host)
	var acts: HBoxContainer = UI.hbox(6)
	acts.add_child(UI.label("Practice range:", 14, UI.ACCENT))
	for d: int in 4:
		acts.add_child(UI.button("Test vs difficulty %d" % (d + 1), practice.bind(d)))
	pv[1].add_child(acts)
	_out = UI.vbox(2)
	pv[1].add_child(_out)
	v.add_child(pv[0])
	open(cur)


func open(ut: String) -> void:
	cur = ut
	UI.clear(_host)
	editor = GambitGraphEditor.new({"graph": Progression.graph_for(ut), "abilities": DB.unit(ut)["abilities"], "allowedTypes": lo.allowed_node_types,
		"maxActions": lo.max_actions, "onReset": func() -> Dictionary: return GambitDefaults.default_graph(ut), "height": 520})
	editor.graph_changed.connect(func(g: Dictionary, _v: Dictionary) -> void: Progression.set_graph(ut, g))
	_host.add_child(editor)
	UI.clear(_tabs)
	for id: String in DB.units_of_race(race):
		var b: Button = UI.button("%s%s" % [DB.unit(id)["name"], "" if lo.unit_types.has(id) else " [locked]"], open.bind(id))
		b.toggle_mode = true
		b.button_pressed = id == cur
		b.add_theme_color_override("font_color", DB.color(DB.unit(id)["color"]))
		_tabs.add_child(b)
	UI.clear(_out)


func practice(depth: int) -> void:
	UI.clear(_out)
	_out.add_child(UI.label("Practice range, difficulty %d (mono-unit, full budget)" % (depth + 1), 15, UI.ACCENT))
	for s: int in range(1, 6):
		var lvl: Dictionary = Levels.generate(s * 101, depth, "battle")
		var n: int = maxi(1, floori(float(lvl["budget"]) / float(DB.unit(cur)["cost"])))
		var roster: Array[String] = []
		for i: int in n:
			roster.append(cur)
		var b := Battle.new({"race": race, "level": lvl, "roster": roster, "graphs": {cur: Progression.graph_for(cur)}, "modifiers": lo.modifiers,
			"allowedNodeTypes": lo.allowed_node_types, "maxActions": lo.max_actions})
		var r: Dictionary = b.run_to_end()
		_out.add_child(UI.label("%s range %d: %d/%d breached with %dx %s, %d towers down%s" % ["WIN " if bool(r["won"]) else "LOSS", s, int(r["breached"]), int(r["quota"]), n,
			DB.unit(cur)["name"], int(r["towersDestroyed"]), " (graph invalid -> default used)" if not b.warnings.is_empty() else ""], 13, UI.GOOD if bool(r["won"]) else UI.BAD))
