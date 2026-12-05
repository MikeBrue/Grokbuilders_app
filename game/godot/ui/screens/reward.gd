extends Screen
## Post-victory reward choice (boon / new unit / gambit node), scoped to this run.


func setup(_p: Dictionary) -> void:
	var run: Dictionary = Progression.run
	if run.is_empty() or run["status"] != "reward":
		go.call_deferred("map")
		return
	var pg: Array = UI.page()
	add_child(pg[0])
	var v: VBoxContainer = pg[1]
	v.add_child(topbar("Victory - choose a reward", [currency_chip(run["race"])]))
	var h: HBoxContainer = UI.hbox(14)
	v.add_child(h)
	for r: Dictionary in run["pendingRewards"]:
		var l: Dictionary = RunLogic.reward_label(r)
		var pv: Array = UI.vpanel(8)
		pv[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var kind: String = {"boon": "BOON", "unit": "NEW UNIT", "node": "GAMBIT NODE"}.get(r["kind"], "?")
		pv[1].add_child(UI.label(kind, 13, UI.INFO))
		pv[1].add_child(UI.label(String(l["title"]), 20, UI.ACCENT, true))
		pv[1].add_child(UI.label(String(l["text"]), 14, UI.TEXT, true))
		pv[1].add_child(UI.primary("Take this", pick.bind(r)))
		h.add_child(pv[0])


func pick(r: Dictionary) -> void:
	RunLogic.apply_reward(Progression.run, r)
	Progression.persist()
	go("map")


func pick_first() -> void:
	pick(Progression.run["pendingRewards"][0])
