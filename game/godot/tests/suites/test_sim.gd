extends TestCase
## Battle sim: determinism, gambit-driven behaviour, archetype and race mechanics.


func _advance_graph(ut: String) -> Dictionary:
	var b := GraphBuilder.new(ut)
	b.w(b.n("advance"), "root", "in")
	return b.g


## A level with one tower of `type` beside the path (towers are otherwise from seed 5).
func _solo(type: String, level: int = 1, path: String = "", tgraph: Dictionary = {}) -> Dictionary:
	var l: Dictionary = Levels.generate(5, 0, "battle")
	var p: Dictionary = Levels.point_at(l["path"], 260.0)
	var q: Dictionary = Levels.point_at(l["path"], 261.0)
	var dx: float = float(q["x"]) - float(p["x"])
	var dy: float = float(q["y"]) - float(p["y"])
	var tw: Dictionary = {"type": type, "x": float(p["x"]) - dy * 40.0, "y": float(p["y"]) + dx * 40.0, "level": level}
	if path != "":
		tw["path"] = path
	l["towers"] = [tw]
	l.erase("towerGraphs")
	if not tgraph.is_empty():
		l["towerGraphs"] = {type: tgraph}
	l["quota"] = 99
	return l


func _battle(race: String, level: Dictionary, roster: Array, graphs: Dictionary = {}, mods: ModifierStack = null, seed_v: int = -1) -> Battle:
	var cfg: Dictionary = {"race": race, "level": level, "roster": roster, "graphs": graphs, "modifiers": mods if mods != null else ModifierStack.new(race)}
	if seed_v >= 0:
		cfg["seed"] = seed_v
	return Battle.new(cfg)


func _fx_seen(b: Battle, kind: String, steps: int = 3000) -> bool:
	for i: int in steps:
		if b.done:
			return false
		b.step()
		for f: Dictionary in b.fx:
			if f["kind"] == kind:
				return true
	return false


func test_deterministic_and_terminates() -> void:
	var l: Dictionary = Levels.generate(42, 0, "battle")
	var lo: Loadout = RunLogic.build_loadout("technological", SaveModel.fresh_race())
	var mk := func() -> Dictionary:
		var roster: Array = []
		roster.resize(8)
		roster.fill("drone")
		return Battle.new({"race": "technological", "level": l, "roster": roster, "graphs": {}, "modifiers": lo.modifiers,
			"allowedNodeTypes": lo.allowed_node_types, "maxActions": lo.max_actions}).run_to_end()
	var a: Dictionary = mk.call()
	var b: Dictionary = mk.call()
	eq(a, b, "same result")
	check(int(a["spawned"]) >= 8, "spawned")


func test_behaviour_from_graph() -> void:
	var l: Dictionary = Levels.generate(42, 0, "battle")
	var hold := GraphBuilder.new("swarmling")
	hold.w(hold.n("hold"), "root", "in")
	var lo: Loadout = RunLogic.build_loadout("biological", SaveModel.fresh_race())
	var roster: Array = ["swarmling", "swarmling", "swarmling", "swarmling", "swarmling"]
	var b1 := Battle.new({"race": "biological", "level": l, "roster": roster, "graphs": {"swarmling": hold.g}, "modifiers": lo.modifiers,
		"allowedNodeTypes": lo.allowed_node_types, "maxActions": lo.max_actions})
	eq(b1.warnings.size(), 1, "locked hold falls back with warning")
	var allowed: Dictionary = lo.allowed_node_types.duplicate()
	allowed["hold"] = true
	var b2 := Battle.new({"race": "biological", "level": l, "roster": roster, "graphs": {"swarmling": hold.g}, "modifiers": lo.modifiers,
		"allowedNodeTypes": allowed, "maxActions": 4})
	for i: int in 300:
		b2.step()
	eq(b2.breached, 0, "hold never breaches")
	for u: Battle.SimUnit in b2.units:
		check(u.s == 0.0 and u.last_action == "hold", "unit holds")


func test_debug_path_and_fallback() -> void:
	var l: Dictionary = Levels.generate(42, 0, "battle")
	var b: Battle = _battle("adaptable", l, ["morph"])
	for i: int in 5:
		b.step()
	eq(b.units[0].last_eval["activeNodes"][0], "root", "active path recorded")
	var c: Battle = _battle("technological", l, ["drone"], {"drone": GraphModel.empty_graph("drone")})
	check(c.warnings[0].contains("invalid gambit graph"), "fallback warning")
	check((c.brain("drone").graph["nodes"] as Array).size() > 1, "default brain")
	var d: Battle = _battle("technological", l, ["brute", "drone"])
	eq(d.queued(), 1, "foreign unit dropped")
	var e := Battle.new({"race": "technological", "level": l, "roster": ["drone"], "modifiers": ModifierStack.new("biological")})
	check(e.modifiers.race == "technological", "foreign modifier stack replaced")


func test_tiers_and_paths() -> void:
	check(float(DB.tower_stats("gun", 2, "")["damage"]) > float(DB.tower_stats("gun", 1, "")["damage"]), "tier scales")
	eq(DB.tower_stats("gun", 1, "b")["damage"], DB.tower_stats("gun", 1, "")["damage"], "path inert at t1")
	eq(DB.tower_stats("gun", 2, "b")["range"], float(DB.tower("gun")["range"]) + 40.0, "railgun range")
	check(float(DB.tower_stats("gun", 2, "a")["cd"]) < float(DB.tower_stats("gun", 2, "")["cd"]), "minigun cd")
	check(DB.tower_cost("tesla", 3) > DB.tower_cost("tesla", 2), "cost grows")
	eq(DB.tower_types().size(), 6, "6 archetypes")


func test_archetype_gun_and_frost() -> void:
	var roster: Array = ["brute", "brute"]
	var g: Dictionary = {"brute": _advance_graph("brute")}
	check(_fx_seen(_battle("biological", _solo("gun"), roster, g), "shot_gun"), "gun fires")
	var b: Battle = _battle("biological", _solo("frost"), roster, g)
	var slowed: bool = false
	for i: int in 3000:
		if b.done: break
		b.step()
		for u: Battle.SimUnit in b.units:
			if u.slow_t > 0.0 and is_equal_approx(u.slow_f, 0.5):
				slowed = true
		if slowed: break
	check(slowed, "frost slows to 50%")


func test_archetype_splash_and_chain() -> void:
	var roster: Array = []
	for i: int in 10:
		roster.append("swarmling")
	var g: Dictionary = {"swarmling": _advance_graph("swarmling")}
	check(_fx_seen(_battle("biological", _solo("flame"), roster, g), "splash"), "flamer splashes")
	check(_fx_seen(_battle("biological", _solo("mortar"), roster, g), "splash"), "mortar splashes")
	check(_fx_seen(_battle("biological", _solo("tesla"), roster, g), "chain"), "tesla chains")


func test_damage_types_resist_and_shields() -> void:
	var l: Dictionary = _solo("gun")
	var b: Battle = _battle("biological", l, ["swarmling"])
	b.step()
	var u: Battle.SimUnit = b.units[0]
	near(b.resist(u, "thermal"), -0.35, 1e-9, "swarmling thermal weakness")
	var hp0: float = u.hp
	b.damage_unit(u, 10.0, "thermal")
	near(hp0 - u.hp, 13.5, 1e-9, "thermal bonus damage")
	var t: Battle = _battle("technological", l, ["aegis"])
	t.step()
	var a: Battle.SimUnit = t.units[0]
	a.shield = 30.0
	var h: float = a.hp
	t.damage_unit(a, 8.0, "kinetic", 3.0)  # pulse-style x3 vs shields
	near(a.shield, 30.0 - 8.0 * 0.7 * 3.0, 1e-9, "shield shredded x3")
	eq(a.hp, h, "hp protected while shield holds")
	t.damage_unit(a, 100.0, "kinetic", 1.0)
	eq(a.shield, 0.0, "shield broken")
	check(a.hp < h, "overflow hits hp")


func test_overcharge_and_hold_fire() -> void:
	var oc: Dictionary = GambitDefaults.build_priority_graph("gun", [{"action": "overcharge"}, {"action": "targetFirst"}], "tower")
	var b: Battle = _battle("biological", _solo("gun", 1, "", oc), ["brute", "brute", "brute"], {"brute": _advance_graph("brute")})
	check(_fx_seen(b, "overcharge"), "overcharge fires")
	check(b.towers[0].over_t > 0.0 and b.towers[0].ability_cd > 0.0, "overcharge state")
	var hold: Dictionary = GambitDefaults.build_priority_graph("gun", [{"action": "holdFire"}], "tower")
	var h: Battle = _battle("biological", _solo("gun", 1, "", hold), ["brute", "broodmother"], {"brute": _advance_graph("brute"), "broodmother": _advance_graph("broodmother")})
	h.run_to_end()
	eq(h.killed, 0, "hold fire never kills")


func test_unit_mechanics() -> void:
	var l: Dictionary = Levels.generate(5, 0, "battle")
	# regen
	var b: Battle = _battle("biological", _solo("frost"), ["brute"])
	b.step()
	var u: Battle.SimUnit = b.units[0]
	u.hp -= 100.0
	var h: float = u.hp
	b.step()
	check(u.hp > h, "brute regenerates")
	# adaptation drifts resistances toward the adapted type
	var m: Battle = _battle("adaptable", _solo("frost"), ["morph"])
	m.step()
	var mo: Battle.SimUnit = m.units[0]
	mo.adapt_target = "kinetic"
	for i: int in 60:
		m.step()
	check(float(mo.resist_bonus["kinetic"]) > 0.0, "adaptation raises resistance")
	# shields, EMP, heal, split
	check(_fx_seen(_battle("technological", l, ["aegis", "drone"]), "shield"), "aegis shields")
	var e: Battle = _battle("technological", l, ["disruptor"])
	var stunned: bool = false
	for i: int in 3000:
		if e.done: break
		e.step()
		for t: Battle.SimTower in e.towers:
			if t.stun_t > 0.0:
				stunned = true
		if stunned: break
	check(stunned, "EMP stuns towers")
	var stack := ModifierStack.new("technological")
	stack.add({"race": "technological", "stat": "empDuration", "op": "add", "value": 1.5, "source": "test"})
	eq(stack.resolve_unit_stats("disruptor")["empDuration"], 3.5, "EMP talent stat")
	check(_fx_seen(_battle("adaptable", l, ["splitter", "splitter", "splitter"]), "split"), "splitters split")
	var r: Battle = _battle("biological", l, ["brute", "broodmother", "brute"])
	check(_fx_seen(r, "heal", 4000), "broodmother heals")


func test_death_split() -> void:
	var stack := ModifierStack.new("biological")
	stack.add({"race": "biological", "stat": "deathSplitChance", "op": "add", "value": 1.0, "source": "test"})
	var roster: Array = ["brute", "brute", "brute", "brute"]
	var b: Battle = _battle("biological", Levels.generate(13, 3, "battle"), roster, {}, stack)
	b.run_to_end()
	check(b.spawned > roster.size(), "biological death-split spawns swarmlings (%d spawned)" % b.spawned)
