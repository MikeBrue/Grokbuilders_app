class_name Screen
extends Control
## Base class for router screens (built in code). main.gd calls setup(params) after adding it.

var main: Node  # ui/main.gd (router)
var params: Dictionary = {}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func setup(_p: Dictionary) -> void:
	pass


func go(screen: String, p: Dictionary = {}) -> void:
	main.go(screen, p)


func toast(text: String, error: bool = false) -> void:
	main.toast(text, error)


## Title bar with a Home button and extra controls on the right.
func topbar(title: String, extras: Array = [], home: bool = true) -> HBoxContainer:
	var h: HBoxContainer = UI.hbox(8)
	if home:
		h.add_child(UI.button("< Home", func() -> void: go("home")))
	h.add_child(UI.title(title, 22))
	h.add_child(UI.spacer())
	for c: Control in extras:
		h.add_child(c)
	return h


func currency_chip(race: String) -> Control:
	return UI.chip("%s: %d" % [DB.currency_name(race), int(Progression.progress(race)["essence"])], UI.race_color(race))


## Active talent (+boon) bonuses for a race (mirrors the web bonusSummary).
func bonus_summary(race: String, run: Dictionary = {}) -> PanelContainer:
	var pv: Array = UI.vpanel(4)
	var v: VBoxContainer = pv[1]
	v.add_child(UI.label("Active bonuses (talents + boons)" if not run.is_empty() else "Active talent bonuses", 16, UI.ACCENT))
	var p: Dictionary = Progression.progress(race)
	var ts: Dictionary = {"race": race, "essence": p["essence"], "talents": p["talents"]}
	var agg: Dictionary = {}
	var order: Array = []
	var add := func(stat: String, op: String, val: float) -> void:
		var k: String = "%s|%s" % [stat, op]
		if not agg.has(k):
			order.append(k)
		agg[k] = float(agg.get(k, 0.0)) + val
	for m: Dictionary in Talents.modifiers(ts):
		add.call(String(m["stat"]), String(m["op"]), float(m["value"]))
	for b: Dictionary in run.get("boons", []):
		for m: Dictionary in b["mods"]:
			add.call(String(m["stat"]), String(m["op"]), float(m["value"]))
	if order.is_empty():
		v.add_child(UI.muted("None yet."))
	for k: String in order:
		var parts: PackedStringArray = k.split("|")
		var val: float = agg[k]
		var pct: bool = parts[1] == "mul" or parts[0].begins_with("resist") or parts[0] in ["deathSplitChance", "adaptCap"]
		v.add_child(UI.label("%s %s" % [DB.stat_label(parts[0]), ("+%d%%" % roundi(val * 100.0)) if pct else ("+%s" % str(snappedf(val, 0.01)))], 13))
	var un: Dictionary = Talents.unlocks(ts)
	var nodes: Array = []
	for n: Variant in (un["nodeTypes"] as Array) + (run.get("unlockedNodes", []) as Array):
		var l: String = NodeRegistry.label("unit", String(n))
		if not nodes.has(l):
			nodes.append(l)
	var units: Array = []
	for u: Variant in (un["unitTypes"] as Array) + (run.get("unlockedUnits", []) as Array):
		var l2: String = String(DB.unit(String(u))["name"])
		if not units.has(l2):
			units.append(l2)
	if not nodes.is_empty():
		v.add_child(UI.label("Gambit nodes: " + ", ".join(PackedStringArray(nodes)), 13, UI.TEXT, true))
	if not units.is_empty():
		v.add_child(UI.label("Units: " + ", ".join(PackedStringArray(units)), 13, UI.TEXT, true))
	return pv[0]


## Bank a finished run into its race only, clear it and show the summary (web finishRunAndSummarize).
func finish_run(run: Dictionary) -> void:
	var earned: int = RunLogic.bank_run(run, Progression.progress(run["race"]))
	Progression.run = {}
	Progression.persist()
	go("summary", {"earned": earned, "run": run})


## Copy a share code to the clipboard and also show it in a selectable field (fallback).
func copy_code(code: String, what: String) -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(code)
	var d := AcceptDialog.new()
	d.title = what
	var v: VBoxContainer = UI.vbox(6)
	v.add_child(UI.label("%s copied to clipboard (also selectable below):" % what))
	var le := LineEdit.new()
	le.text = code
	le.editable = false
	le.select_all_on_focus = true
	le.custom_minimum_size = Vector2(620, 0)
	v.add_child(le)
	d.add_child(v)
	add_child(d)
	d.popup_centered()
	toast("%s copied to clipboard." % what)


## A paste-a-code field + Import button. on_code receives Codes.decode() output.
func import_box(placeholder: String, on_code: Callable) -> HBoxContainer:
	var h: HBoxContainer = UI.hbox(6)
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(le)
	h.add_child(UI.button("Import", func() -> void:
		var dc: Dictionary = Codes.decode(le.text)
		if not bool(dc["ok"]):
			toast(String(dc["error"]), true)
			return
		if on_code.call(dc):
			le.text = ""))
	return h


func all_swarms() -> Array:
	return (Progression.save["library"] as Array) + Swarms.samples()
