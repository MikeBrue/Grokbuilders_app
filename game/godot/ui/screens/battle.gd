extends Screen
## Autonomous battle playback: pause / speed / skip / inspect / debug overlay (both sides).

var spec: Dictionary
var battle: Battle
var speed: int = 1
var paused: bool = false
var finished: bool = false
var acc: float = 0.0
var sel_kind: String = ""
var sel_id: int = -1
var inspect_key: String = ""
var inspector: GambitGraphEditor
var field: FieldHost
var field3d: BattleView3DHost
var _side: Control
var _view_btn: Button
var _wide_btn: Button
var _hud: VBoxContainer
var _insp_info: VBoxContainer
var _insp_graph: VBoxContainer
var _overlay: CenterContainer
var _pause_btn: Button
var _debug_btn: Button
var _speed_btns: Array[Button] = []
var _tick: float = 0.0


static func make_battle(s: Dictionary) -> Battle:
	if s["mode"] == "test" and s.has("swarm"):
		return Swarms.battle(s["level"], s["swarm"], s.get("rules", {"talents": false}), int(s["seed"]))
	var lo: Loadout = s["loadout"]
	return Battle.new({"race": s["race"], "level": s["level"], "roster": s.get("roster", []), "graphs": s.get("graphs", {}), "modifiers": lo.modifiers,
		"allowedNodeTypes": lo.allowed_node_types, "maxActions": lo.max_actions, "seed": int(s["seed"])})


func setup(_p: Dictionary) -> void:
	spec = Progression.spec
	if spec.is_empty():
		go.call_deferred("home")
		return
	battle = make_battle(spec)
	var root: VBoxContainer = UI.vbox(8)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 16
	root.offset_right = -16
	root.offset_top = 12
	root.offset_bottom = -12
	add_child(root)
	_pause_btn = UI.button("|| Pause", toggle_pause, "Space")
	var extras: Array = [_pause_btn]
	for x: int in [1, 2, 4, 8]:
		var b: Button = UI.button("%dx" % x, set_speed.bind(x), "Keys 1-4")
		b.toggle_mode = true
		b.button_pressed = x == 1
		_speed_btns.append(b)
		extras.append(b)
	_view_btn = UI.button("2D view", toggle_view, "Switch between the HD-2D diorama and the classic 2D view (V)")
	extras.append(_view_btn)
	_wide_btn = UI.button("Wide", toggle_wide, "Hide the inspector panel for a wider battlefield (Tab)")
	_wide_btn.toggle_mode = true
	extras.append(_wide_btn)
	_debug_btn = UI.button("Debug overlay", toggle_debug, "D")
	_debug_btn.toggle_mode = true
	extras.append(_debug_btn)
	extras.append(UI.button(">> Skip", skip, "Simulate to the end instantly (S)"))
	root.add_child(topbar("%s - autonomous battle" % spec["title"], extras))
	var h: HBoxContainer = UI.hbox(12)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(h)
	var left: VBoxContainer = UI.vbox(6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.4
	h.add_child(left)
	_hud = UI.vbox(2)
	left.add_child(_hud)
	var stack := Control.new()
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(stack)
	field = FieldHost.new(640)
	field.set_anchors_preset(Control.PRESET_FULL_RECT)
	field.view.show_battle(battle)
	field.map_clicked.connect(_on_click)
	stack.add_child(field)
	field3d = BattleView3DHost.new(640)
	field3d.set_anchors_preset(Control.PRESET_FULL_RECT)
	field3d.picked.connect(_on_pick)
	stack.add_child(field3d)
	field3d.show_battle(battle)
	_set_view_3d(Graphics.view_3d)
	_overlay = CenterContainer.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.visible = false
	stack.add_child(_overlay)
	var side: Array = UI.vpanel(6)
	side[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side[1].add_child(UI.label("Inspector (debug)", 16, UI.ACCENT))
	_insp_info = UI.vbox(2)
	side[1].add_child(_insp_info)
	_insp_graph = UI.vbox(0)
	_insp_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side[1].add_child(_insp_graph)
	h.add_child(side[0])
	_side = side[0]
	_render_hud()
	_render_inspector()


func toggle_pause() -> void:
	paused = not paused
	_pause_btn.text = "> Resume" if paused else "|| Pause"


func set_speed(x: int) -> void:
	speed = x
	for i: int in _speed_btns.size():
		_speed_btns[i].button_pressed = [1, 2, 4, 8][i] == x


func toggle_debug() -> void:
	field.view.debug = not field.view.debug
	field3d.view.debug = field.view.debug
	_debug_btn.button_pressed = field.view.debug


func toggle_view() -> void:
	_set_view_3d(not field3d.visible)
	Graphics.set_option("view_3d", field3d.visible)


func _set_view_3d(on: bool) -> void:
	field3d.visible = on
	field.visible = not on
	_view_btn.text = "2D view" if on else "HD-2D view"


func toggle_wide() -> void:
	_side.visible = not _side.visible
	_wide_btn.button_pressed = not _side.visible


func skip() -> void:
	battle.run_to_end()
	finish()


func _unhandled_key_input(e: InputEvent) -> void:
	var k: InputEventKey = e as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_SPACE:
			toggle_pause()
		KEY_D:
			toggle_debug()
		KEY_V:
			toggle_view()
		KEY_TAB:
			toggle_wide()
		KEY_S:
			skip()
		KEY_1:
			set_speed(1)
		KEY_2:
			set_speed(2)
		KEY_3:
			set_speed(4)
		KEY_4:
			set_speed(8)


func _process(delta: float) -> void:
	if battle == null:
		return
	if not paused and not battle.done:
		acc += minf(0.1, delta) * speed
		while acc >= battle.dt and not battle.done:
			battle.step()
			acc -= battle.dt
		if battle.done:
			finish()
	field.view.selected_unit = sel_id if sel_kind == "unit" else -1
	field.view.selected_tower = sel_id if sel_kind == "tower" else -1
	field3d.view.selected_unit = field.view.selected_unit
	field3d.view.selected_tower = field.view.selected_tower
	_tick += delta
	if _tick > 0.15:
		_tick = 0.0
		_render_hud()
		_render_inspector()


func _on_click(p: Vector2) -> void:
	var u: Battle.SimUnit = field.view.unit_at(p)
	var t: Battle.SimTower = null if u != null else field.view.tower_at(p)
	if u != null:
		select("unit", u.id)
	elif t != null:
		select("tower", t.id)
	else:
		sel_kind = ""
		sel_id = -1
	_render_inspector()


func _on_pick(kind: String, id: int) -> void:
	if kind == "":
		sel_kind = ""
		sel_id = -1
	else:
		select(kind, id)
	_render_inspector()


func select(kind: String, id: int) -> void:
	sel_kind = kind
	sel_id = id
	var key: String = ""
	if kind == "unit":
		var u: Battle.SimUnit = battle.unit_by_id(id)
		if u != null:
			key = "u:" + u.type
	else:
		var t: Battle.SimTower = battle.tower_by_id(id)
		if t != null:
			key = "t:" + t.type
	if key == "" or key == inspect_key:
		return
	inspect_key = key
	UI.clear(_insp_graph)
	var parts: PackedStringArray = key.split(":")
	if parts[0] == "u":
		var allowed: Dictionary = spec["loadout"].allowed_node_types if spec.has("loadout") else {}
		inspector = GambitGraphEditor.new({"graph": battle.brain(parts[1]).graph, "abilities": DB.unit(parts[1])["abilities"], "allowedTypes": allowed, "maxActions": 99, "readOnly": true, "height": 380})
	else:
		var ta: Dictionary = {}
		for x: String in NodeRegistry.base_types("tower"):
			ta[x] = true
		inspector = GambitGraphEditor.new({"graph": battle.tower_brain(parts[1]).graph, "abilities": DB.tower(parts[1])["abilities"], "allowedTypes": ta, "maxActions": 99, "readOnly": true, "height": 380})
	_insp_graph.add_child(inspector)


func _render_hud() -> void:
	UI.clear(_hud)
	var lv: Dictionary = battle.level
	var rules: Dictionary = spec.get("rules", {})
	var rl: String = "" if rules.is_empty() else (" - talents ON" if bool(rules.get("talents", false)) else " - normalized")
	var row: HBoxContainer = UI.hbox(8)
	row.add_child(UI.label("Breached %d/%d" % [battle.breached, int(lv["quota"])], 16, UI.ACCENT))
	row.add_child(UI.label("alive %d - queued %d - lost %d - towers down %d/%d - t=%.1fs" % [battle.units.size(), battle.queued(), battle.killed, battle.towers_destroyed, battle.towers.size(), battle.time], 13))
	row.add_child(UI.muted("defender: %s%s" % [spec["defenderLabel"], rl], 12, false))
	if paused:
		row.add_child(UI.chip("PAUSED", UI.WARN))
	row.add_child(UI.chip("%dx" % speed, UI.INFO))
	_hud.add_child(row)
	var bar := ProgressBar.new()
	bar.max_value = int(lv["quota"])
	bar.value = battle.breached
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	_hud.add_child(bar)
	for w: String in battle.warnings:
		_hud.add_child(UI.label(w, 12, UI.WARN, true))


func _render_inspector() -> void:
	UI.clear(_insp_info)
	var legend: Label = UI.muted("Gold = winning branch this tick - green = true - red = false - orange = rejected (infeasible) - grey = skipped", 12)
	if sel_kind == "":
		_insp_info.add_child(UI.muted("Click a unit or a tower to inspect its live gambit path."))
		if inspector != null:
			inspector.set_highlight({})
		return
	if sel_kind == "unit":
		var u: Battle.SimUnit = battle.unit_by_id(sel_id)
		if u == null:
			_insp_info.add_child(UI.muted("Selected unit is gone (breached or destroyed)."))
			return
		var res: PackedStringArray = []
		for k: String in DB.DAMAGE_TYPES:
			res.append("%s %d%%" % [k, Util.js_round((float(u.stats["resist"][k]) + float(u.resist_bonus[k])) * 100.0)])
		_insp_info.add_child(UI.label("%s #%d - %s" % [u.def["name"], u.id, u.last_action], 15))
		_insp_info.add_child(UI.label("HP %d/%d%s - progress %d%%" % [ceili(u.hp), Util.js_round(u.stats["maxHp"]), (" - shield %d" % ceili(u.shield)) if u.shield > 0 else "", Util.js_round(100.0 * u.s / battle.path_len)], 13))
		_insp_info.add_child(UI.muted("Resist: %s%s" % [" - ".join(res), (" - adapting -> " + u.adapt_target) if u.adapt_target != "" else ""], 12))
		_insp_info.add_child(legend)
		if inspector != null:
			inspector.set_highlight(u.last_eval)
	else:
		var t: Battle.SimTower = battle.tower_by_id(sel_id)
		var pth: String = (" (%s)" % t.def["paths"][t.path]["name"]) if t.path != "" else ""
		_insp_info.add_child(UI.label("%s T%d%s - %s" % [t.def["name"], t.level, pth, t.last_action if t.alive else "destroyed"], 15))
		_insp_info.add_child(UI.label("HP %d/%d - dmg %.1f %s - range %s%s" % [maxi(0, ceili(t.hp)), Util.js_round(t.max_hp), float(t.stats["damage"]), t.stats["damageType"], str(t.stats["range"]), " - OVERCHARGED" if t.over_t > 0 else ""], 13))
		_insp_info.add_child(legend)
		if inspector != null:
			inspector.set_highlight(t.last_eval)


func finish() -> void:
	if finished:
		return
	finished = true
	var r: Dictionary = battle.result
	_overlay.visible = true
	var pv: Array = UI.vpanel(8)
	pv[0].custom_minimum_size = Vector2(460, 0)
	var won: bool = bool(r["won"])
	pv[1].add_child(UI.title("Line breached!" if won else "Wave repelled", 28, UI.GOOD if won else UI.BAD))
	pv[1].add_child(UI.label("Breached %d/%d - spawned %d - lost %d - towers destroyed %d - %.1fs" % [int(r["breached"]), int(r["quota"]), int(r["spawned"]), int(r["killed"]), int(r["towersDestroyed"]), float(r["time"])], 14, UI.TEXT, true))
	var actions: HBoxContainer = UI.hbox(8)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	if won and spec["mode"] != "test":
		var sb: Button = UI.button("Save swarm to library")
		sb.pressed.connect(func() -> void:
			Progression.save_swarm_to_library(spec["race"], spec.get("roster", []), spec.get("graphs", {}), "%s: %s" % [UI.race_name(spec["race"]), battle.level["name"]])
			sb.disabled = true
			toast("Swarm saved to your library (usable as a defender-mode test enemy)."))
		actions.add_child(sb)
	var note: Label = UI.muted("")
	pv[1].add_child(note)
	pv[1].add_child(actions)
	_overlay.add_child(pv[0])
	on_finish(r, note, actions)
	EventBus.battle_finished.emit(r)


func on_finish(r: Dictionary, note: Label, actions: HBoxContainer) -> void:
	var won: bool = bool(r["won"])
	match String(spec["mode"]):
		"run":
			var run: Dictionary = Progression.run
			var node: Dictionary = RunLogic.node_of(run, spec["nodeId"])
			note.text = ("The Citadel falls. Run complete!" if node["kind"] == "boss" else "Choose a reward next.") if won else "The run ends here - you still earn currency scaled by progress."
			actions.add_child(UI.primary("Continue", continue_run))
		"challenge":
			note.text = "Challenge cleared! The clear has been recorded." if won else "The defense held. Attempt recorded."
			var res: Dictionary = Progression.repo.record_result(spec["challengeId"], {"cleared": won, "race": spec["race"], "talents": bool(spec.get("rules", {}).get("talents", false))})
			if not bool(res.get("ok", true)):
				toast("Could not record result: %s" % res.get("error", "?"), true)
			actions.add_child(UI.primary("Back to Community Challenges", func() -> void: go("community")))
		"skirmish":
			actions.add_child(UI.primary("Back to Skirmish", func() -> void: go("skirmish")))
		_:
			note.text = "This swarm broke your defense." if won else "Your defense held against this swarm."
			actions.add_child(UI.primary("Back to Defender Mode", func() -> void: go("defender")))


func continue_run() -> void:
	var r: Dictionary = battle.result
	var run: Dictionary = Progression.run
	var node: Dictionary = RunLogic.node_of(run, spec["nodeId"])
	RunLogic.record_battle(run, node["id"], bool(r["won"]), float(r["progress"]), Progression.progress(run["race"]), GRng.new((int(node["seed"]) ^ 0x5eed) & 0xFFFFFFFF))
	if node.has("defenseId"):
		Progression.repo.record_result(node["defenseId"], {"cleared": bool(r["won"]), "race": run["race"], "talents": true})
	var out: Dictionary = Campaign.on_battle(Progression.save, run, node["id"], bool(r["won"]), spec.get("roster", []), spec.get("graphs", {}), Progression.now_ms())
	if bool(out.get("unlockedNow", false)):
		toast("Defender Mode unlocked! Your winning swarm was saved as a test enemy.")
	Progression.persist()
	if run["status"] == "reward":
		go("reward")
	else:
		finish_run(run)
