extends Screen
## Defender Mode: build a defense on build slots, program tower gambits, verify against test
## swarms (threaded), watch replays, upload to the (local) repository, share codes, AI suggest.

static var last_report: Dictionary = {}  # {draftJson, report}
static var selected_tests: Dictionary = {}  # swarm id -> true

var dp: Dictionary
var draft: Dictionary
var un: Dictionary
var selected_slot: int = -1
var edit_type: String = ""
var editor: GambitGraphEditor
var field: FieldHost
var _budget: VBoxContainer
var _errs: VBoxContainer
var _side: VBoxContainer
var _tabs: HBoxContainer
var _host: VBoxContainer
var _tests: VBoxContainer
var _result: VBoxContainer
var _thread: Thread
var verifying: bool = false
var _rank_chip: PanelContainer


static func blank_draft() -> Dictionary:
	var now: int = Progression.now_ms()
	return {"kind": "defense", "version": 1, "id": "def-" + GraphModel._base36(now), "name": "My defense", "author": String(Progression.save["settings"]["author"]),
		"template": 0, "tier": "standard", "seed": randi() & 0x3fffffff, "towers": [], "graphs": {}, "createdAt": now}


func setup(_p: Dictionary) -> void:
	dp = Progression.save["defender"]
	var pg: Array = UI.page()
	add_child(pg[0])
	var v: VBoxContainer = pg[1]
	if not bool(dp["unlocked"]):
		v.add_child(topbar("Defender Mode"))
		var lp: Array = UI.vpanel(8)
		lp[1].add_child(UI.title("[locked] Defender Mode", 26))
		lp[1].add_child(UI.label("Beat the swarm campaign (clear a run's Citadel boss with any race) to unlock Defender Mode."))
		lp[1].add_child(UI.muted("Then build defenses, test them against recorded winning swarms, and upload verified ones as Community Challenges."))
		v.add_child(lp[0])
		return
	if (dp["drafts"] as Array).is_empty():
		(dp["drafts"] as Array).append(blank_draft())
	draft = dp["drafts"][0]
	un = DefenderProgress.unlocks(dp)
	if selected_tests.is_empty():
		for s: Dictionary in Swarms.samples().slice(0, 3):
			selected_tests[s["id"]] = true
	var rk: Dictionary = DefenderProgress.rank_of(dp)
	_rank_chip = UI.chip("Rank %d %s - %d XP" % [int(rk["rank"]), rk["label"], int(dp["xp"])], UI.ACCENT)
	v.add_child(topbar("Defender Mode", [_rank_chip,
		UI.button("New", _confirm_new), UI.button("AI suggest", ai_suggest, "Apply a hard-AI layout + tower gambits (within your rank)")]))
	# form
	var fp: Array = UI.vpanel(6)
	var row: HBoxContainer = UI.hbox(10)
	row.add_child(UI.label("Name"))
	var name_in := LineEdit.new()
	name_in.text = draft["name"]
	name_in.custom_minimum_size = Vector2(260, 0)
	name_in.text_submitted.connect(func(t: String) -> void: _rename(t))
	name_in.focus_exited.connect(func() -> void: _rename(name_in.text))
	row.add_child(name_in)
	row.add_child(UI.label("Map"))
	row.add_child(UI.option(UI.map_options(), str(draft["template"]), func(x: String) -> void:
		draft["template"] = int(x)
		draft["towers"] = []
		selected_slot = -1
		changed()))
	row.add_child(UI.label("Budget tier"))
	row.add_child(UI.option(UI.tier_options(), draft["tier"], func(x: String) -> void:
		draft["tier"] = x
		changed()))
	fp[1].add_child(row)
	var nx: Dictionary = DefenderProgress.next_rank(dp)
	var nxt: String = "max rank"
	if not nx.is_empty():
		var names: PackedStringArray = []
		for a: Variant in nx["archetypes"]:
			names.append(String(DB.tower(String(a))["name"]))
		nxt = "%d XP -> %s" % [int(nx["xp"]), ", ".join(names)]
	fp[1].add_child(UI.muted("Defender progression (separate from race trees): rank %d. Next: %s. XP comes from verifying new defenses." % [int(rk["rank"]), nxt], 12))
	v.add_child(fp[0])
	# map + side
	var top: HBoxContainer = UI.hbox(12)
	v.add_child(top)
	var mp: Array = UI.vpanel(6)
	mp[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_budget = UI.vbox(2)
	mp[1].add_child(_budget)
	field = FieldHost.new(760)
	field.map_clicked.connect(func(p: Vector2) -> void:
		selected_slot = field.view.slot_at(p)
		render_map()
		render_side())
	mp[1].add_child(field)
	_errs = UI.vbox(2)
	mp[1].add_child(_errs)
	top.add_child(mp[0])
	var sp: Array = UI.vpanel(6)
	sp[0].custom_minimum_size = Vector2(420, 0)
	_side = sp[1]
	top.add_child(sp[0])
	# tower graphs
	var gp: Array = UI.vpanel(6)
	var gh: HBoxContainer = UI.hbox(8)
	gh.add_child(UI.label("Tower gambit graphs", 17, UI.ACCENT))
	gh.add_child(UI.muted("targeting modes, healer/shield focus, overcharge triggers", 12, false))
	gp[1].add_child(gh)
	_tabs = UI.hbox(4)
	gp[1].add_child(_tabs)
	_host = UI.vbox(0)
	gp[1].add_child(_host)
	v.add_child(gp[0])
	# tests + results
	var bottom: HBoxContainer = UI.hbox(12)
	var tp: Array = UI.vpanel(4)
	tp[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tests = tp[1]
	bottom.add_child(tp[0])
	var rp: Array = UI.vpanel(4)
	rp[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_result = rp[1]
	bottom.add_child(rp[0])
	v.add_child(bottom)
	render_tests()
	render_all()
	if not (draft["towers"] as Array).is_empty():
		open_editor(String(draft["towers"][0]["type"]))


func _exit_tree() -> void:
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()


func _rename(t: String) -> void:
	var n: String = t.strip_edges().left(60)
	if n == "":
		n = "My defense"
	if n != draft["name"]:
		draft["name"] = n
		changed()


func persist() -> void:
	Progression.persist()


func changed() -> void:
	last_report = {}
	persist()
	render_all()


func render_all() -> void:
	render_map()
	render_budget()
	render_side()
	render_tabs()
	render_verify_state()


func render_map() -> void:
	field.view.show_level(Defense.to_level(draft), Defense.build_slots(int(draft["template"])), selected_slot)


func render_budget() -> void:
	UI.clear(_budget)
	var c: int = Defense.cost(draft)
	var b: int = int(Defense.tier(draft["tier"])["defense"])
	var h: HBoxContainer = UI.hbox(8)
	var bar := ProgressBar.new()
	bar.max_value = b
	bar.value = mini(c, b)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(260, 14)
	if c > b:
		bar.modulate = UI.BAD
	h.add_child(bar)
	h.add_child(UI.label("Defense budget %d / %d" % [c, b], 14, UI.BAD if c > b else UI.TEXT))
	h.add_child(UI.muted("click a dashed build slot to place / upgrade a tower", 12, false))
	_budget.add_child(h)
	UI.clear(_errs)
	for e: String in Defense.validate(draft, un):
		_errs.add_child(UI.label(e, 13, UI.BAD, true))


func _tower_on(slot: int) -> Dictionary:
	for t: Dictionary in draft["towers"]:
		if int(t["slot"]) == slot:
			return t
	return {}


func render_side() -> void:
	UI.clear(_side)
	if selected_slot < 0:
		_side.add_child(UI.label("Build", 17, UI.ACCENT))
		_side.add_child(UI.muted("Click a dashed build slot on the map to place or upgrade a tower."))
		return
	var t: Dictionary = _tower_on(selected_slot)
	var left: int = int(Defense.tier(draft["tier"])["defense"]) - Defense.cost(draft)
	if t.is_empty():
		_side.add_child(UI.label("Slot %d: build" % selected_slot, 17, UI.ACCENT))
		for type: String in DB.tower_types():
			var d: Dictionary = DB.tower(type)
			var locked: bool = not (un["archetypes"] as Dictionary).has(type)
			var b: Button = UI.button("%s%s - %d" % ["[locked] " if locked else "", d["name"], int(d["cost"])], build.bind(selected_slot, type))
			b.disabled = locked or int(d["cost"]) > left
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_color_override("font_color", DB.color(d["color"]))
			var need: int = 0
			for r: Dictionary in DefenderProgress.ranks():
				if need == 0 and (r["archetypes"] as Array).has(type):
					need = int(r["rank"])
			b.tooltip_text = ("Unlocks at defender rank %d" % need) if locked else String(d["role"])
			_side.add_child(b)
			_side.add_child(UI.muted(String(d["role"]), 11))
		return
	var td: Dictionary = DB.tower(t["type"])
	var lv: int = int(t["level"])
	var pth: String = String(t.get("path", ""))
	_side.add_child(UI.label("%s - tier %d%s" % [td["name"], lv, (" - " + String(td["paths"][pth]["name"])) if pth != "" else ""], 17, DB.color(td["color"])))
	_side.add_child(UI.muted(String(td["role"]), 12))
	_side.add_child(UI.label("Invested %d. Upgrade paths unlock at tier 2:" % DB.tower_cost(t["type"], lv), 13))
	for pp: String in ["a", "b"]:
		var r: HBoxContainer = UI.hbox(6)
		var l: Label = UI.label("%s%s - %s" % ["> " if pth == pp else "", td["paths"][pp]["name"], td["paths"][pp]["description"]], 12, UI.ACCENT if pth == pp else UI.TEXT, true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(l)
		if lv >= 2 and pth != pp:
			r.add_child(UI.button("switch", func() -> void:
				t["path"] = pp
				changed()))
		_side.add_child(r)
	var acts: HFlowContainer = HFlowContainer.new()
	var max_lv: int = mini(DB.max_tier(), int(un["maxTier"]))
	if lv < max_lv:
		var up: int = DB.tower_cost(t["type"], lv + 1) - DB.tower_cost(t["type"], lv)
		if lv == 1:
			for pp: String in ["a", "b"]:
				var b: Button = UI.primary("Tier 2 %s (%d)" % [td["paths"][pp]["name"], up], func() -> void:
					t["level"] = 2
					t["path"] = pp
					changed())
				b.disabled = up > left
				acts.add_child(b)
		else:
			var b2: Button = UI.primary("Upgrade to tier %d (%d)" % [lv + 1, up], func() -> void:
				t["level"] = lv + 1
				changed())
			b2.disabled = up > left
			acts.add_child(b2)
	else:
		acts.add_child(UI.muted("Max tier" if lv >= DB.max_tier() else "Tier %d needs a higher defender rank" % (lv + 1), 12, false))
	acts.add_child(UI.danger("Sell", func() -> void:
		(draft["towers"] as Array).erase(t)
		changed()))
	_side.add_child(acts)


func build(slot: int, type: String) -> void:
	(draft["towers"] as Array).append({"slot": slot, "type": type, "level": 1})
	changed()


func _tower_allowed() -> Dictionary:
	var a: Dictionary = {}
	for x: String in NodeRegistry.base_types("tower"):
		a[x] = true
	return a


func _types() -> Array[String]:
	var out: Array[String] = []
	for t: Dictionary in draft["towers"]:
		if not out.has(String(t["type"])):
			out.append(String(t["type"]))
	return out


func render_tabs() -> void:
	var types: Array[String] = _types()
	if edit_type != "" and not types.has(edit_type):
		edit_type = ""
		editor = null
		UI.clear(_host)
	UI.clear(_tabs)
	for type: String in types:
		var g: Variant = draft["graphs"].get(type)
		var ok: bool = g == null or bool(GraphModel.validate(g, {"abilities": DB.tower(type)["abilities"], "allowedTypes": _tower_allowed()})["ok"])
		var b: Button = UI.button("%s%s%s" % [DB.tower(type)["name"], " *" if g != null else "", "" if ok else " (!)"], open_editor.bind(type))
		b.toggle_mode = true
		b.button_pressed = type == edit_type
		b.add_theme_color_override("font_color", DB.color(DB.tower(type)["color"]) if ok else UI.BAD)
		_tabs.add_child(b)
	if types.is_empty():
		UI.clear(_host)
		_host.add_child(UI.muted("Place towers to program them. Every tower of an archetype shares that archetype's graph."))
	elif edit_type == "" and _host.get_child_count() == 0:
		_host.add_child(UI.muted("Pick an archetype tab to program it. Every tower of an archetype shares that archetype's graph."))


func open_editor(type: String) -> void:
	edit_type = type
	UI.clear(_host)
	var g: Dictionary = GraphModel.clone(draft["graphs"][type]) if draft["graphs"].has(type) else GambitDefaults.default_tower_graph(type)
	editor = GambitGraphEditor.new({"graph": g, "abilities": DB.tower(type)["abilities"], "allowedTypes": _tower_allowed(), "maxActions": 8, "height": 440,
		"onReset": func() -> Dictionary:
			(draft["graphs"] as Dictionary).erase(type)
			return GambitDefaults.default_tower_graph(type)})
	editor.graph_changed.connect(func(ng: Dictionary, _v: Dictionary) -> void:
		draft["graphs"][type] = GraphModel.clone(ng)
		last_report = {}
		persist()
		render_tabs()
		render_budget()
		render_verify_state())
	_host.add_child(editor)
	render_tabs()


func render_tests() -> void:
	UI.clear(_tests)
	_tests.add_child(UI.label("Test swarms", 17, UI.ACCENT))
	_tests.add_child(UI.muted("Pick at least %d. Rules: normalized (no talent stats, all gambit nodes) - the same rules community attackers use by default. Rosters are trimmed to the tier's attack budget." % Defense.min_test_swarms(), 12))
	for s: Dictionary in all_swarms():
		var id: String = s["id"]
		var cb: CheckBox = UI.checkbox("%s - %s [%s]" % [UI.race_name(s["race"]), s["name"], s["source"]], selected_tests.has(id), func(on: bool) -> void:
			if on:
				selected_tests[id] = true
			else:
				selected_tests.erase(id)
			last_report = {}
			render_verify_state())
		_tests.add_child(cb)
	_tests.add_child(UI.primary("> Run verification", run_verify))


func chosen_swarms() -> Array:
	return all_swarms().filter(func(s: Dictionary) -> bool: return selected_tests.has(s["id"]))


## Threaded so the UI stays responsive (each replay is a full deterministic battle).
func run_verify() -> void:
	if verifying:
		return
	var swarms: Array = chosen_swarms()
	if swarms.size() < Defense.min_test_swarms():
		toast("Select at least %d test swarms." % Defense.min_test_swarms(), true)
		return
	var errs: Array[String] = Defense.validate(draft, un)
	if not errs.is_empty():
		toast(errs[0], true)
		return
	verifying = true
	UI.clear(_result)
	_result.add_child(UI.label("Verifying against %d swarms... (deterministic replays)" % swarms.size(), 15, UI.INFO))
	var snapshot: Dictionary = draft.duplicate(true)
	_thread = Thread.new()
	_thread.start(func() -> Dictionary: return Defense.verify(snapshot, swarms, Rules.NORMALIZED))
	while _thread.is_alive():
		await get_tree().process_frame
		if not is_inside_tree():
			return
	var report: Dictionary = _thread.wait_to_finish()
	_thread = null
	verifying = false
	_apply_report(snapshot, report)


## Synchronous variant (autoplay / tests).
func run_verify_sync() -> Dictionary:
	var report: Dictionary = Defense.verify(draft, chosen_swarms(), Rules.NORMALIZED)
	_apply_report(draft.duplicate(true), report)
	return report


func _apply_report(snapshot: Dictionary, report: Dictionary) -> void:
	last_report = {"draftJson": Util.json(snapshot), "report": report}
	if bool(report["held"]):
		var xp: int = DefenderProgress.award_verification(dp, draft["id"], (report["entries"] as Array).size())
		if xp > 0:
			toast("Verified! +%d defender XP" % xp)
			var rk: Dictionary = DefenderProgress.rank_of(dp)
			var l: Label = _rank_chip.get_child(0) as Label
			if l != null:
				l.text = "Rank %d %s - %d XP" % [int(rk["rank"]), rk["label"], int(dp["xp"])]
		persist()
	render_verify_state()


func render_verify_state() -> void:
	if verifying:
		return
	UI.clear(_result)
	if last_report.is_empty() or last_report["draftJson"] != Util.json(draft):
		_result.add_child(UI.muted("Not verified (any change resets verification).", 14))
		return
	var rep: Dictionary = last_report["report"]
	var held: bool = bool(rep["held"])
	_result.add_child(UI.label("Verified - the defense held" if held else "Not verified - breached", 18, UI.GOOD if held else UI.BAD))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	for e: Dictionary in rep["entries"]:
		grid.add_child(UI.label(String(e["swarmName"]), 13))
		grid.add_child(UI.label("BREACHED" if bool(e["attackerWon"]) else "held", 13, UI.BAD if bool(e["attackerWon"]) else UI.GOOD))
		grid.add_child(UI.label("%d/%d" % [int(e["breached"]), int(e["quota"])], 13))
		grid.add_child(UI.button("Watch replay", watch.bind(String(e["swarmId"]))))
	_result.add_child(grid)
	_result.add_child(UI.muted("Proof %s - anyone can re-run the same loadouts + seeds and must get this exact hash." % rep["proof"], 12))
	if held:
		var acts: HBoxContainer = UI.hbox(6)
		acts.add_child(UI.primary("Upload to %s" % Progression.repo.display_name, upload))
		acts.add_child(UI.button("Copy share code", func() -> void: copy_code(Codes.encode_defense(draft), "Defense code")))
		_result.add_child(acts)


func upload() -> Dictionary:
	var r: Dictionary = Progression.repo.upload(Util.parse_json(last_report["draftJson"]), last_report["report"], true)
	if bool(r["ok"]):
		toast("Uploaded to %s." % Progression.repo.display_name)
	else:
		toast(String(r["error"]), true)
	return r


func watch(swarm_id: String) -> void:
	var s: Dictionary = {}
	for x: Dictionary in all_swarms():
		if x["id"] == swarm_id:
			s = x
	var level: Dictionary = Defense.to_level(draft)
	Progression.spec = {"mode": "test", "title": "Test: %s" % s["name"], "race": s["race"], "level": level, "seed": Swarms.pair_seed(int(draft["seed"]), s["id"]),
		"loadout": Rules.resolve_attacker(s["race"], Rules.NORMALIZED), "rules": Rules.NORMALIZED, "defenderLabel": "your draft", "swarm": s}
	go("battle")


func ai_suggest() -> void:
	var chosen: Array = chosen_swarms()
	var target: Dictionary = chosen[0] if not chosen.is_empty() else Swarms.samples()[0]
	var ai: Dictionary = AIDefender.new("hard").defense({"attackerRace": target["race"], "seed": int(draft["seed"]), "template": int(draft["template"]), "tier": draft["tier"],
		"scouting": target, "limits": {"archetypes": un["archetypes"], "maxTier": un["maxTier"]}})
	draft["towers"] = ai["towers"]
	draft["graphs"] = ai["graphs"]
	selected_slot = -1
	changed()
	if not (draft["towers"] as Array).is_empty():
		open_editor(String(draft["towers"][0]["type"]))
	toast("Hard-AI suggestion vs %s applied (within your rank). Tweak it, program it, verify it." % target["name"])


func _confirm_new() -> void:
	var d := ConfirmationDialog.new()
	d.dialog_text = "Start a new blank defense? (the current draft is replaced)"
	d.confirmed.connect(func() -> void:
		dp["drafts"][0] = blank_draft()
		last_report = {}
		persist()
		go("defender"))
	add_child(d)
	d.popup_centered()
