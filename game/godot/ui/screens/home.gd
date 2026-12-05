extends Screen
## Home: race cards (per-race silo summary), modes, resume run, reset save.


func setup(_p: Dictionary) -> void:
	var pg: Array = UI.page()
	add_child(pg[0])
	var v: VBoxContainer = pg[1]
	var head: VBoxContainer = UI.vbox(2)
	head.add_child(UI.title("GAMBIT SWARM", 40))
	head.add_child(UI.muted("Reverse tower defense. Program your swarm with node-graph gambits, then watch it break the line.", 15, false))
	v.add_child(head)
	var run: Dictionary = Progression.run
	if not run.is_empty() and run.get("status", "over") != "over":
		var h: HBoxContainer = UI.hbox(10)
		h.add_child(UI.label("Run in progress: %s - %d level(s) cleared." % [UI.race_name(run["race"]), (run["cleared"] as Array).size()], 15, UI.ACCENT))
		h.add_child(UI.primary("Resume run", resume_run))
		v.add_child(UI.panel(h))
	var races: HBoxContainer = UI.hbox(12)
	for r: String in DB.RACES:
		races.add_child(_race_card(r))
	v.add_child(races)
	var modes: HBoxContainer = UI.hbox(12)
	var dp: Dictionary = Progression.save["defender"]
	modes.add_child(_mode_card("Skirmish vs AI", "Single battle against an AI defender (easy / normal / hard) with a chosen budget.", func() -> void: go("skirmish")))
	modes.add_child(_mode_card("Community Challenges", "Attack verified player-built defenses. Attempts and clears are tracked.", func() -> void: go("community")))
	modes.add_child(_mode_card(("Defender Mode" if dp["unlocked"] else "[locked] Defender Mode"),
		"Build, program and verify defenses against recorded swarms, then upload them." if dp["unlocked"] else "Unlocks after you beat the swarm campaign with any race.", func() -> void: go("defender")))
	modes.add_child(_mode_card("Swarm Library", "%d recorded + %d sample swarm builds. Share codes." % [(Progression.save["library"] as Array).size(), Swarms.samples().size()], func() -> void: go("library")))
	v.add_child(modes)
	var foot: HBoxContainer = UI.hbox(10)
	foot.add_child(UI.muted("Save v%d at %s - progression is siloed per race (currency, talents, unlocks, gambits)." % [SaveModel.SAVE_VERSION, ProjectSettings.globalize_path(Save.save_path())], 12, false))
	foot.add_child(UI.spacer())
	foot.add_child(UI.button("Graphics settings", func() -> void: go("settings"), "HD-2D view, quality, DOF / bloom / shadows / SSAO"))
	var reset_btn: Button = UI.danger("Reset save", _confirm_reset)
	foot.add_child(reset_btn)
	v.add_child(foot)


func _race_card(race: String) -> Control:
	var pv: Array = UI.vpanel(6)
	var v: VBoxContainer = pv[1]
	pv[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var p: Dictionary = Progression.progress(race)
	var info: Dictionary = DB.race_info(race)
	var col: Color = UI.race_color(race)
	var sb := StyleBoxFlat.new()
	sb.bg_color = UI.PANEL
	sb.border_color = col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	pv[0].add_theme_stylebox_override("panel", sb)
	v.add_child(UI.label(String(info["icon"]), 13, col))
	v.add_child(UI.label(String(info["name"]), 26, col))
	v.add_child(UI.muted(String(info["flavor"])))
	var lo: Loadout = RunLogic.build_loadout(race, p)
	var units: HFlowContainer = HFlowContainer.new()
	for id: String in DB.units_of_race(race):
		var have: bool = lo.unit_types.has(id)
		units.add_child(UI.chip(("" if have else "[locked] ") + String(DB.unit(id)["name"]), col if have else UI.MUTED))
	v.add_child(units)
	var owned: int = 0
	for k: String in (p["talents"] as Dictionary).keys():
		owned += int(p["talents"][k])
	var total: int = 0
	for t: Dictionary in Talents.tree(race):
		total += Talents.max_rank(t)
	var grid := GridContainer.new()
	grid.columns = 2
	for pair: Array in [[DB.currency_name(race), str(p["essence"])], ["Talent ranks", "%d/%d" % [owned, total]],
			["Runs / wins", "%d / %d" % [int(p["stats"]["runs"]), int(p["stats"]["wins"])]], ["Best depth", str(p["stats"]["bestDepth"])], ["Gambit slots", str(lo.max_actions)]]:
		grid.add_child(UI.muted(pair[0], 13, false))
		grid.add_child(UI.label(pair[1], 13))
	v.add_child(grid)
	var acts: HBoxContainer = UI.hbox(6)
	var busy: bool = not Progression.run.is_empty() and Progression.run.get("status", "over") != "over"
	var start: Button = UI.primary("Start run", start_run.bind(race))
	start.disabled = busy
	start.tooltip_text = "Finish or abandon the current run first" if busy else ""
	acts.add_child(start)
	acts.add_child(UI.button("Talent tree", func() -> void: go("talents", {"race": race})))
	acts.add_child(UI.button("Gambit lab", func() -> void: go("lab", {"race": race})))
	v.add_child(acts)
	return pv[0]


func _mode_card(title: String, text: String, cb: Callable) -> Control:
	var pv: Array = UI.vpanel(4)
	pv[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b: Button = UI.button(title, cb)
	b.add_theme_font_size_override("font_size", 17)
	pv[1].add_child(b)
	pv[1].add_child(UI.muted(text))
	return pv[0]


func start_run(race: String, seed_value: int = -1) -> void:
	var s: int = seed_value if seed_value >= 0 else int(Time.get_unix_time_from_system() * 1000.0) ^ randi()
	var community: Array = []
	for r: Dictionary in Progression.repo.list():
		if not bool(r.get("local", false)):
			community.append(r["defense"])
	Progression.run = RunLogic.new_run(race, s & 0xFFFFFFFF, community)
	Progression.persist()
	go("map")


func resume_run() -> void:
	go("reward" if Progression.run["status"] == "reward" else "map")


func _confirm_reset() -> void:
	var d := ConfirmationDialog.new()
	d.dialog_text = "Reset ALL progression for every race? This cannot be undone."
	d.confirmed.connect(func() -> void:
		Progression.reset_all()
		toast("Save reset.")
		go("home"))
	add_child(d)
	d.popup_centered()
