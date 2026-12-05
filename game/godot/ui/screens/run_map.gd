extends Screen
## Run map: choose the next encounter; abandon run.


func setup(_p: Dictionary) -> void:
	var run: Dictionary = Progression.run
	if run.is_empty():
		go.call_deferred("home")
		return
	var race: String = run["race"]
	var pg: Array = UI.page()
	add_child(pg[0])
	var v: VBoxContainer = pg[1]
	v.add_child(topbar("%s Run" % UI.race_name(race), [currency_chip(race), UI.danger("Abandon run", _abandon)]))
	var h: HBoxContainer = UI.hbox(12)
	v.add_child(h)
	var pv: Array = UI.vpanel(6)
	pv[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv[1].add_child(UI.label("Choose your next encounter", 18, UI.ACCENT))
	pv[1].add_child(UI.muted("X battle - !! elite (more towers, +essence) - BOSS citadel - @ community defense. Losing any battle ends the run."))
	var mv := RunMapView.new(run)
	mv.node_chosen.connect(choose)
	pv[1].add_child(mv)
	h.add_child(pv[0])
	var side: VBoxContainer = UI.vbox(10)
	side.custom_minimum_size = Vector2(360, 0)
	var sp: Array = UI.vpanel(4)
	sp[1].add_child(UI.label("Run status", 16, UI.ACCENT))
	sp[1].add_child(UI.label("Cleared %d/%d" % [(run["cleared"] as Array).size(), RunLogic.map_depth(run)]))
	var est: Dictionary = run.duplicate(true)
	est["won"] = false
	est["lastProgress"] = 0.0
	sp[1].add_child(UI.muted("Essence if the run ended now: ~%d %s (more for winning)." % [RunLogic.run_essence(est), DB.currency_name(race)]))
	side.add_child(sp[0])
	side.add_child(bonus_summary(race, run))
	h.add_child(side)


func choose(n: Dictionary) -> void:
	var run: Dictionary = Progression.run
	var race: String = run["race"]
	var level: Dictionary = RunLogic.level_for(n, race)
	Progression.spec = {"mode": "run", "title": level["name"], "race": race, "level": level, "seed": int(n["seed"]),
		"loadout": RunLogic.build_loadout(race, Progression.progress(race), run),
		"defenderLabel": ("community (%s)" % n["defense"]["author"]) if n.has("defense") else "scripted campaign", "nodeId": n["id"]}
	go("setup")


func first_selectable() -> Dictionary:
	var s: Array = RunLogic.selectable_nodes(Progression.run)
	return s[0] if not s.is_empty() else {}


func _abandon() -> void:
	var d := ConfirmationDialog.new()
	d.dialog_text = "Abandon this run? You still bank essence for levels cleared (at the failure rate)."
	d.confirmed.connect(func() -> void:
		var run: Dictionary = Progression.run
		run["status"] = "over"
		run["won"] = false
		run["lastProgress"] = 0.0
		var earned: int = RunLogic.bank_run(run, Progression.progress(run["race"]))
		Progression.run = {}
		Progression.persist()
		go("summary", {"earned": earned, "run": run}))
	add_child(d)
	d.popup_centered()
