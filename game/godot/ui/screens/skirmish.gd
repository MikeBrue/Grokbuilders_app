extends Screen
## Skirmish vs an AI defender (easy / normal / hard). Awards no currency.

static var prefs: Dictionary = {"race": "biological", "difficulty": "normal", "tier": "standard", "map": "random", "talents": false}
var _info: Label

const DESCR := {
	"easy": "Easy: spends ~70% of its budget on random slots, tier-1 only, ignores your race.",
	"normal": "Normal: counters your race (AoE/chain vs bio, damage-type mix vs adaptable, tesla/shield-breakers vs tech), picks high-coverage slots, upgrades to tier 2.",
	"hard": "Hard: normal + scouting of your latest saved swarm of this race (swarm size, healers, shields, tanks, EMP), tier-3 upgrades and programmed tower gambits (leak defence, healer focus, shield focus).",
}


static func attacker_loadout(race: String, rules: Dictionary) -> Loadout:
	return RunLogic.build_loadout(race, Progression.progress(race)) if bool(rules.get("talents", false)) else Rules.resolve_attacker(race, rules)


func setup(_p: Dictionary) -> void:
	var pg: Array = UI.page()
	add_child(pg[0])
	var v: VBoxContainer = pg[1]
	v.add_child(topbar("Skirmish vs AI defender"))
	var pv: Array = UI.vpanel(10)
	pv[0].custom_minimum_size = Vector2(720, 0)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	grid.add_child(UI.label("Your race"))
	grid.add_child(UI.option(UI.race_options(), prefs["race"], func(x: String) -> void: prefs["race"] = x))
	grid.add_child(UI.label("AI difficulty"))
	grid.add_child(UI.option([["easy", "Easy"], ["normal", "Normal"], ["hard", "Hard"]], prefs["difficulty"], func(x: String) -> void:
		prefs["difficulty"] = x
		_info.text = DESCR[x]))
	grid.add_child(UI.label("Budget"))
	grid.add_child(UI.option(UI.tier_options(), prefs["tier"], func(x: String) -> void: prefs["tier"] = x))
	grid.add_child(UI.label("Map"))
	grid.add_child(UI.option([["random", "Random"]] + UI.map_options(), prefs["map"], func(x: String) -> void: prefs["map"] = x))
	pv[1].add_child(grid)
	pv[1].add_child(UI.checkbox("Use my race talents (off = normalized rules)", bool(prefs["talents"]), func(on: bool) -> void: prefs["talents"] = on))
	_info = UI.muted(DESCR[prefs["difficulty"]], 14)
	pv[1].add_child(_info)
	pv[1].add_child(UI.muted("Skirmishes award no race currency (no farming) - they are for testing compositions and gambits.", 12))
	pv[1].add_child(UI.primary("Generate AI defense -> setup", start))
	var c := HBoxContainer.new()
	c.add_child(pv[0])
	v.add_child(c)


func start(seed_value: int = -1) -> void:
	var s: int = seed_value if seed_value >= 0 else (int(Time.get_unix_time_from_system() * 1000.0) ^ randi()) & 0xFFFFFFFF
	var race: String = prefs["race"]
	var diff: String = prefs["difficulty"]
	var scouting: Dictionary = {}
	for sw: Dictionary in Progression.save["library"]:
		if sw["race"] == race:
			scouting = sw
			break
	var req: Dictionary = {"attackerRace": race, "seed": s, "tier": prefs["tier"], "template": null if prefs["map"] == "random" else int(prefs["map"])}
	if not scouting.is_empty():
		req["scouting"] = scouting
	var d: Dictionary = AIDefender.new(diff).defense(req)
	var level: Dictionary = Defense.to_level(d)
	level["name"] = "Skirmish vs AI (%s)" % diff
	var rules: Dictionary = {"talents": bool(prefs["talents"])}
	Progression.spec = {"mode": "skirmish", "title": level["name"], "race": race, "level": level, "seed": s, "loadout": attacker_loadout(race, rules), "rules": rules,
		"defenderLabel": "AI %s%s" % [diff, (" (scouted \"%s\")" % scouting["name"]) if diff == "hard" and not scouting.is_empty() else ""]}
	go("setup")
