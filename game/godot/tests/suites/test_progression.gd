extends TestCase


func _st(race: String, essence: int = 1000, talents: Dictionary = {}) -> Dictionary:
	return {"race": race, "essence": essence, "talents": talents}


func test_trees_valid() -> void:
	eq(Talents.validate_trees(), [], "validate_trees")
	for r: String in DB.RACES:
		var t: Array = Talents.tree(r)
		check(t.size() >= 8 and t.size() <= 12, "%s tree size" % r)
		var multi: bool = false
		for x: Dictionary in t:
			check(x["race"] == r, "talent race tag")
			if (x["requires"] as Array).size() >= 2:
				multi = true
		check(multi, "%s has multi-prereq talent" % r)


func test_purchase_and_limits() -> void:
	var s: Dictionary = _st("biological", 20)
	check(Talents.purchase(s, "bio_hide")["ok"], "buy 1")
	eq(s["essence"], 15, "cost 5")
	eq(s["talents"]["bio_hide"], 1, "rank 1")
	Talents.purchase(s, "bio_hide")
	eq(s["essence"], 5, "cost 10")
	var s2: Dictionary = _st("biological", 1000)
	var r: Dictionary = Talents.can_purchase(s2, "bio_mitosis")
	check(not r["ok"] and String(r["reason"]).contains("requires Thick Hide"), "prereq: %s" % str(r))
	Talents.purchase(s2, "bio_hide")
	check(not Talents.can_purchase(s2, "bio_chitin")["ok"], "chitin needs rank 2")
	Talents.purchase(s2, "bio_hide")
	check(Talents.can_purchase(s2, "bio_chitin")["ok"], "chitin ok")
	Talents.purchase(s2, "bio_hide")
	eq(Talents.can_purchase(s2, "bio_hide")["reason"], "already at max rank", "max rank")
	check(String(Talents.can_purchase(_st("biological", 2), "bio_hide")["reason"]).contains("needs 5 Biomass"), "essence")


func test_multi_prereq_and_refund() -> void:
	var s: Dictionary = _st("biological", 10000)
	for id: String in ["bio_pools", "bio_adrenal", "bio_instinct", "bio_ganglia"]:
		check(Talents.purchase(s, id)["ok"], "buy " + id)
	check(not Talents.can_purchase(s, "bio_hive")["ok"], "hive needs fission")
	for id: String in ["bio_hide", "bio_mitosis", "bio_fission"]:
		Talents.purchase(s, id)
	check(Talents.can_purchase(s, "bio_hive")["ok"], "hive ok")
	var t: Dictionary = _st("biological", 100)
	Talents.purchase(t, "bio_hide"); Talents.purchase(t, "bio_hide"); Talents.purchase(t, "bio_chitin")
	check(String(Talents.refund(t, "bio_hide").get("reason", "")).contains("Chitin Carapace depends"), "refund blocked")
	check(Talents.refund(t, "bio_chitin")["ok"], "refund chitin")
	var before: int = int(t["essence"])
	check(Talents.refund(t, "bio_hide")["ok"], "refund hide")
	eq(t["essence"], before + 10, "refund amount")
	eq(Talents.refund(t, "bio_pools")["reason"], "not owned", "not owned")
	var u: Dictionary = _st("technological", 200)
	for id: String in ["te_plating", "te_plating", "te_capacitor", "te_targeting", "te_os"]:
		Talents.purchase(u, id)
	Talents.refund_all(u)
	eq(u["essence"], 200, "refund all essence")
	eq(u["talents"], {}, "refund all talents")


func test_modifiers_and_unlocks() -> void:
	var s: Dictionary = _st("technological", 1000)
	for id: String in ["te_plating", "te_plating", "te_targeting", "te_os"]:
		Talents.purchase(s, id)
	var mods: Array[Dictionary] = Talents.modifiers(s)
	var hp: Dictionary = {}
	for m: Dictionary in mods:
		check(m["race"] == "technological", "race tagged")
		if m["stat"] == "maxHp":
			hp = m
	eq(hp.get("op"), "mul", "maxHp op")
	near(float(hp.get("value", 0)), 0.16, 1e-9, "maxHp value")
	var nt: Array = Talents.unlocks(s)["nodeTypes"]
	for x: String in ["towersAtLeast", "retreat", "hold"]:
		check(nt.has(x), "unlock " + x)


func test_race_isolation_talents() -> void:
	var tech: Dictionary = _st("technological", 1000)
	check(String(Talents.can_purchase(tech, "bio_hide")["reason"]).contains("belongs to the biological tree"), "foreign purchase")
	check(not Talents.purchase(tech, "bio_hide")["ok"], "foreign purchase fails")
	eq(tech, _st("technological", 1000), "state unchanged")
	var smug: Dictionary = _st("technological", 0, {"bio_hide": 3, "bio_brood": 1, "te_plating": 1})
	var srcs: Array = Talents.modifiers(smug).map(func(m: Dictionary) -> String: return m["source"])
	eq(srcs, ["talent:te_plating"], "smuggled talents ignored")
	eq(Talents.unlocks(smug)["unitTypes"], [], "no foreign units")
	check(not Talents.refund(smug, "bio_hide")["ok"], "no foreign refund")


func test_modifier_stack() -> void:
	var s := ModifierStack.new("biological")
	s.add({"race": "biological", "stat": "maxHp", "op": "add", "value": 10, "source": "a"})
	s.add({"race": "biological", "stat": "maxHp", "op": "mul", "value": 0.5, "source": "b"})
	s.add({"race": "biological", "stat": "maxHp", "op": "mul", "value": 0.5, "unitType": "brute", "source": "c"})
	eq(s.resolve("maxHp", 100, "swarmling"), 165, "swarmling")
	eq(s.resolve("maxHp", 100, "brute"), 220, "brute")
	var t := ModifierStack.new("technological")
	check(not t.add({"race": "biological", "stat": "maxHp", "op": "mul", "value": 1, "source": "x"}), "foreign mod refused")
	check(t.resolve_unit_stats("brute").is_empty(), "foreign unit refused")
	eq(t.violations.size(), 2, "violations recorded")
	t.add({"race": "technological", "stat": "empDuration", "op": "add", "value": 1, "source": "t"})
	eq(t.resolve_unit_stats("disruptor")["empDuration"], 3, "emp duration")


func test_race_isolation_loadouts() -> void:
	var save: Dictionary = SaveModel.fresh()
	save["races"]["biological"]["essence"] = 500
	save["races"]["technological"]["essence"] = 77
	var tech_before: Loadout = RunLogic.build_loadout("technological", save["races"]["technological"])
	var drone_before: Dictionary = tech_before.modifiers.resolve_unit_stats("drone")
	var ts: Dictionary = {"race": "biological", "essence": 500, "talents": save["races"]["biological"]["talents"]}
	for id: String in ["bio_hide", "bio_hide", "bio_pools", "bio_brood", "bio_adrenal", "bio_instinct", "bio_ganglia"]:
		check(Talents.purchase(ts, id)["ok"], "buy " + id)
	save["races"]["biological"]["essence"] = ts["essence"]
	var bio: Loadout = RunLogic.build_loadout("biological", save["races"]["biological"])
	check(float(bio.modifiers.resolve_unit_stats("brute")["maxHp"]) > float(DB.unit("brute")["hp"]), "bio buff applies")
	check(bio.unit_types.has("broodmother"), "broodmother unlocked")
	check(bio.allowed_node_types.has("allyHpBelow"), "node unlocked")
	eq(bio.max_actions, DB.base_gambit_slots() + 1, "slots")
	eq(bio.budget_bonus, 15, "budget")
	var tech: Loadout = RunLogic.build_loadout("technological", save["races"]["technological"])
	eq(tech.modifiers.resolve_unit_stats("drone"), drone_before, "tech unchanged")
	eq(tech.modifiers.mods.size(), 0, "no tech mods")
	eq(tech.unit_types, tech_before.unit_types, "tech units")
	check(not tech.allowed_node_types.has("allyHpBelow"), "tech node locked")
	eq(tech.max_actions, DB.base_gambit_slots(), "tech slots")
	eq(save["races"]["technological"]["essence"], 77, "tech essence")
	eq(save["races"]["adaptable"], SaveModel.fresh()["races"]["adaptable"], "adaptable untouched")
	check(bio.modifiers.resolve_unit_stats("aegis").is_empty(), "bio stack cannot resolve tech unit")


func test_save_round_trip() -> void:
	var s: Dictionary = SaveModel.fresh()
	s["races"]["adaptable"]["essence"] = 42
	s["races"]["adaptable"]["talents"]["ad_plastic"] = 2
	s["races"]["adaptable"]["graphs"]["morph"] = GambitDefaults.default_graph("morph")
	s["races"]["adaptable"]["stats"]["runs"] = 3
	s["library"] = [Swarms.sample("sample-bio-rush")]
	var text: String = SaveModel.to_text(s)
	var back: Dictionary = SaveModel.load_text(text)
	eq(back, s, "round trip")
	eq(JSON.parse_string(text)["version"], SaveModel.SAVE_VERSION, "version")
	var keys: Array = back["races"].keys()
	keys.sort()
	eq(keys, ["adaptable", "biological", "technological"], "race keys")
	# through the file system as well
	var p: String = "user://_test_save.json"
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	eq(SaveModel.load_text(FileAccess.get_file_as_string(p)), s, "file round trip")
	DirAccess.remove_absolute(p)


func test_save_corrupt_and_migration() -> void:
	eq(SaveModel.load_text(""), SaveModel.fresh(), "empty")
	eq(SaveModel.migrate({"version": 99, "races": {}}), SaveModel.fresh(), "future version")
	var s: Dictionary = SaveModel.migrate({"version": 1, "essence": 90, "talents": {"bio_hide": 2, "te_plating": 1, "ad_plastic": 3, "ghost_talent": 1}})
	eq(s["version"], 3, "migrated version")
	eq(s["races"]["biological"]["essence"], 30, "split essence")
	eq(s["races"]["biological"]["talents"], {"bio_hide": 2}, "bio talents")
	eq(s["races"]["technological"]["talents"], {"te_plating": 1}, "tech talents")
	eq(s["races"]["adaptable"]["talents"], {"ad_plastic": 3}, "ad talents")
	var s2: Dictionary = SaveModel.migrate({"version": 2, "races": {"technological": {"essence": -5, "talents": {"bio_hide": 3, "te_plating": 99},
		"graphs": {"brute": GambitDefaults.default_graph("brute"), "drone": GambitDefaults.default_graph("drone")}}}})
	eq(s2["races"]["technological"]["essence"], 0, "negative zeroed")
	eq(s2["races"]["technological"]["talents"], {"te_plating": 3}, "clamped + foreign dropped")
	eq(s2["races"]["technological"]["graphs"].keys(), ["drone"], "foreign graph dropped")
	check(SaveModel.migrate({"version": 2, "races": {"adaptable": {"stats": {"wins": 1}}}})["defender"]["unlocked"], "v2 with win unlocks defender")
	check(not SaveModel.migrate({"version": 2, "races": {}})["defender"]["unlocked"], "v2 without win")


func test_run_map_shape() -> void:
	for seed_v: int in range(1, 50):
		var m: Dictionary = RunLogic.generate_map(seed_v)
		var nodes: Array = m["nodes"]
		var depth: int = 0
		var boss: int = 0
		var starts: int = 0
		for n: Dictionary in nodes:
			depth = maxi(depth, int(n["depth"]) + 1)
			if n["kind"] == "boss": boss += 1
			if int(n["depth"]) == 0: starts += 1
		eq(depth, RunLogic.run_depth(), "depth")
		eq(boss, 1, "one boss")
		eq(starts, 1, "one start")
		for n: Dictionary in nodes:
			if int(n["depth"]) < depth - 1:
				check((n["next"] as Array).size() > 0, "has next")
			for nx: String in n["next"]:
				eq(RunLogic.node_of({"map": m}, nx)["depth"], int(n["depth"]) + 1, "next depth")


func test_run_flow_and_essence() -> void:
	var save: Dictionary = SaveModel.fresh()
	var run: Dictionary = RunLogic.new_run("adaptable", 7)
	var rng := GRng.new(1)
	var first: Dictionary = RunLogic.selectable_nodes(run)[0]
	RunLogic.record_battle(run, first["id"], true, 1.0, save["races"]["adaptable"], rng)
	eq(run["status"], "reward", "reward status")
	eq((run["pendingRewards"] as Array).size(), 3, "3 rewards")
	var kinds: Dictionary = {}
	var node_reward: Dictionary = {}
	for r: Dictionary in run["pendingRewards"]:
		kinds[r["kind"]] = true
		if r["kind"] == "node":
			node_reward = r
	eq(kinds.size(), 3, "distinct kinds")
	RunLogic.apply_reward(run, node_reward)
	check(RunLogic.build_loadout("adaptable", save["races"]["adaptable"], run).allowed_node_types.has(node_reward["nodeType"]), "run unlock")
	check(not RunLogic.build_loadout("adaptable", save["races"]["adaptable"]).allowed_node_types.has(node_reward["nodeType"]), "run-only")
	RunLogic.record_battle(run, RunLogic.selectable_nodes(run)[0]["id"], false, 0.5, save["races"]["adaptable"], rng)
	eq(run["status"], "over", "loss ends")
	check(not bool(run["won"]), "not won")
	# rewards never offer foreign units
	var r2: Dictionary = RunLogic.new_run("biological", 11)
	for i: int in 20:
		for rw: Dictionary in RunLogic.roll_rewards(r2, save["races"]["biological"], GRng.new(i)):
			if rw["kind"] == "unit":
				eq(rw["unitType"], "broodmother", "own-race unit reward")


func _play(wins: int, lose: bool, prog: float = 0.0) -> Array:
	var save: Dictionary = SaveModel.fresh()
	var run: Dictionary = RunLogic.new_run("biological", 5)
	var rng := GRng.new(2)
	for i: int in wins:
		RunLogic.record_battle(run, RunLogic.selectable_nodes(run)[0]["id"], true, 1.0, save["races"]["biological"], rng)
		if run["status"] == "reward":
			RunLogic.apply_reward(run, run["pendingRewards"][0])
	if lose:
		RunLogic.record_battle(run, RunLogic.selectable_nodes(run)[0]["id"], false, prog, save["races"]["biological"], rng)
	return [save, run]


func test_essence_payout_and_banking() -> void:
	var l0: int = RunLogic.run_essence(_play(0, true, 0.0)[1])
	var l0h: int = RunLogic.run_essence(_play(0, true, 0.5)[1])
	var l2: int = RunLogic.run_essence(_play(2, true, 0.0)[1])
	var w: Array = _play(5, false)
	check(l0h > l0 and l2 > l0h and RunLogic.run_essence(w[1]) > l2, "payout ordering %d %d %d %d" % [l0, l0h, l2, RunLogic.run_essence(w[1])])
	check(bool(w[1]["won"]), "5 wins = won")
	var p: Array = _play(2, true, 0.3)
	var earned: int = RunLogic.bank_run(p[1], p[0]["races"]["biological"])
	check(earned > 0, "earned")
	eq(p[0]["races"]["biological"]["essence"], earned, "bio credited")
	eq(p[0]["races"]["biological"]["stats"]["runs"], 1, "runs")
	eq(p[0]["races"]["biological"]["stats"]["bestDepth"], 2, "best depth")
	eq(p[0]["races"]["technological"]["essence"], 0, "tech untouched")
	eq(p[0]["races"]["adaptable"]["essence"], 0, "adaptable untouched")
