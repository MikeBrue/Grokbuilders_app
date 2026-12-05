extends Screen
## End-of-run summary: payout credited only to the run race.


func setup(p: Dictionary) -> void:
	var run: Dictionary = p.get("run", {})
	if run.is_empty():
		go.call_deferred("home")
		return
	var race: String = run["race"]
	var pg: Array = UI.page()
	add_child(pg[0])
	var v: VBoxContainer = pg[1]
	v.add_child(topbar("Run complete - Citadel breached!" if bool(run["won"]) else "Run over"))
	var pv: Array = UI.vpanel(10)
	pv[1].add_child(UI.title("VICTORY" if bool(run["won"]) else "DEFEAT", 34, UI.GOOD if bool(run["won"]) else UI.BAD))
	pv[1].add_child(UI.label("Levels cleared: %d" % (run["cleared"] as Array).size()))
	pv[1].add_child(UI.label("+%d %s" % [int(p.get("earned", 0)), DB.currency_name(race)], 28, UI.ACCENT))
	pv[1].add_child(UI.muted("Credited only to %s. Balance: %d.%s" % [DB.race_info(race)["name"], int(Progression.progress(race)["essence"]),
		"" if bool(run["won"]) else " Failure pays 75% plus partial credit for the failed level."]))
	var acts: HBoxContainer = UI.hbox(8)
	acts.add_child(UI.primary("Spend in talent tree", func() -> void: go("talents", {"race": race})))
	acts.add_child(UI.button("Home", func() -> void: go("home")))
	pv[1].add_child(acts)
	v.add_child(pv[0])
