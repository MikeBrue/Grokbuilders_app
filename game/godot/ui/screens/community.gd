extends Screen
## Community Challenges: local-only repository (behind StrategyRepository), share-code import.

static var prefs: Dictionary = {"race": "biological", "talents": false}
var _list: VBoxContainer


func setup(_p: Dictionary) -> void:
	var pg: Array = UI.page()
	add_child(pg[0])
	var v: VBoxContainer = pg[1]
	v.add_child(topbar("Community Challenges"))
	var pv: Array = UI.vpanel(8)
	var row: HBoxContainer = UI.hbox(10)
	row.add_child(UI.label("Repository:"))
	row.add_child(UI.option([["local", "This device (%s)" % ProjectSettings.globalize_path(Save.repo_path())]], "local", func(_x: String) -> void: pass))
	row.add_child(UI.label("Attack as:"))
	row.add_child(UI.option(UI.race_options(), prefs["race"], func(x: String) -> void:
		prefs["race"] = x
		render()))
	row.add_child(UI.checkbox("Use my talents (default off: normalized, fair rules)", bool(prefs["talents"]), func(on: bool) -> void: prefs["talents"] = on))
	pv[1].add_child(row)
	pv[1].add_child(UI.muted("Imported (non-local) defenses also appear as @ community nodes in new campaign runs. The online repository of the web build is not ported; the repository is an interface (StrategyRepository) with a local JSON implementation.", 12))
	pv[1].add_child(import_box("Import a defense code (GSD1....)", import_code))
	v.add_child(pv[0])
	_list = UI.vbox(8)
	v.add_child(_list)
	render()


func import_code(dc: Dictionary) -> bool:
	if dc["kind"] != "defense":
		toast("that is a swarm code - import it in the Swarm Library", true)
		return false
	var d: Dictionary = dc["value"]
	toast("Verifying \"%s\" locally..." % d["name"])
	# codes carry no trusted verification: re-verify against the first sample swarms
	var report: Dictionary = Defense.verify(d, Swarms.samples().slice(0, 3))
	var r: Dictionary = Progression.repo.upload(d, report, false)
	if not bool(r["ok"]):
		toast("Rejected: %s" % r["error"], true)
		return false
	toast("Imported \"%s\"." % d["name"])
	render()
	return true


func render() -> void:
	UI.clear(_list)
	var recs: Array = Progression.repo.list()
	if recs.is_empty():
		_list.add_child(UI.muted("No community defenses yet. Build & verify one in Defender Mode, or import a defense code.", 14))
		return
	for r: Dictionary in recs:
		var d: Dictionary = r["defense"]
		var t: Dictionary = Defense.tier(d["tier"])
		var pv: Array = UI.vpanel(4)
		var hh: HBoxContainer = UI.hbox(8)
		hh.add_child(UI.label(String(d["name"]), 16, UI.ACCENT))
		hh.add_child(UI.muted("by %s" % d["author"], 13, false))
		if bool(r.get("local", false)):
			hh.add_child(UI.chip("yours"))
		hh.add_child(UI.chip("verified vs %d swarms - proof %s" % [(r["verification"]["entries"] as Array).size(), r["verification"]["proof"]], UI.GOOD))
		pv[1].add_child(hh)
		pv[1].add_child(UI.muted("Map %d - %s (attack budget %d, quota %d) - %d towers - %d programmed archetypes" % [int(d["template"]) + 1, t["name"], int(t["attack"]), int(t["quota"]), (d["towers"] as Array).size(), (d["graphs"] as Dictionary).size()]))
		var att: int = int(r["attempts"])
		var by: PackedStringArray = []
		for k: Variant in (r["byRace"] as Dictionary).keys():
			by.append("%s %d/%d" % [DB.race_info(String(k))["name"], int(r["byRace"][k]["clears"]), int(r["byRace"][k]["attempts"])])
		pv[1].add_child(UI.label("Attempts %d - clears %d (%d%%)%s" % [att, int(r["clears"]), Util.js_round(100.0 * int(r["clears"]) / att) if att > 0 else 0, (" - " + " ".join(by)) if not by.is_empty() else ""], 13))
		var acts: HBoxContainer = UI.hbox(6)
		acts.add_child(UI.primary("Attack as %s" % DB.race_info(prefs["race"])["name"], attack.bind(r)))
		acts.add_child(UI.button("Copy share code", func() -> void: copy_code(Codes.encode_defense(d), "Defense code")))
		pv[1].add_child(acts)
		_list.add_child(pv[0])


func attack(r: Dictionary) -> void:
	var race: String = prefs["race"]
	var rules: Dictionary = {"talents": bool(prefs["talents"])}
	var level: Dictionary = Defense.to_level(r["defense"])
	Progression.spec = {"mode": "challenge", "title": "[Community] %s" % r["defense"]["name"], "race": race, "level": level,
		"seed": Swarms.pair_seed(int(r["defense"]["seed"]), "challenge:" + race), "loadout": preload("res://ui/screens/skirmish.gd").attacker_loadout(race, rules),
		"rules": rules, "defenderLabel": "%s (community)" % r["defense"]["author"], "challengeId": r["id"]}
	go("setup")
