extends TestCase


func _d(towers: Array, tier: String = "skirmish") -> Dictionary:
	return {"kind": "defense", "version": 1, "id": "x", "name": "x", "author": "a", "template": 0, "tier": tier, "seed": 1, "towers": towers, "graphs": {}, "createdAt": 0}


func test_build_slots() -> void:
	for t: int in DB.map_count():
		eq(Defense.build_slots(t), Defense.build_slots(t), "deterministic")
		check(Defense.build_slots(t).size() > 14, "plentiful slots on map %d" % t)


func test_ai_valid_within_budget() -> void:
	var n: int = 0
	for race: String in DB.RACES:
		for diff: String in ["easy", "normal", "hard"]:
			for tier: String in Defense.budget_tiers().keys():
				var template: int = n % DB.map_count()
				n += 1
				var d: Dictionary = AIDefender.new(diff).defense({"attackerRace": race, "seed": 1234 + template, "tier": tier, "template": template, "scouting": Swarms.samples()[4]})
				var tag: String = "%s/%s/%s/%d" % [race, diff, tier, template]
				eq(Defense.validate(d), [], tag)
				check(Defense.cost(d) <= int(Defense.tier(tier)["defense"]), tag + " budget")
				check((d["towers"] as Array).size() > 2, tag + " towers")


func test_ai_difficulty_shapes_build() -> void:
	var req: Dictionary = {"attackerRace": "biological", "seed": 99, "tier": "standard", "template": 0}
	var easy: Dictionary = AIDefender.new("easy").defense(req)
	var normal: Dictionary = AIDefender.new("normal").defense(req)
	var hreq: Dictionary = req.duplicate()
	hreq["scouting"] = Swarms.samples()[0]
	var hard: Dictionary = AIDefender.new("hard").defense(hreq)
	check(float(Defense.cost(easy)) <= float(Defense.tier("standard")["defense"]) * 0.7, "easy spends <=70%")
	check((easy["towers"] as Array).all(func(t: Dictionary) -> bool: return int(t["level"]) == 1), "easy tier 1")
	check((normal["towers"] as Array).any(func(t: Dictionary) -> bool: return int(t["level"]) >= 2), "normal upgrades")
	check((hard["graphs"] as Dictionary).size() > 0, "hard programs towers")
	eq((normal["graphs"] as Dictionary).size(), 0, "normal uses default tower graphs")


func test_ai_counters_race_and_scouting() -> void:
	var count := func(race: String, type: String, scouting: Dictionary, diff: String) -> int:
		var n: int = 0
		for s: int in 8:
			var d: Dictionary = AIDefender.new(diff).defense({"attackerRace": race, "seed": s, "tier": "siege", "template": 1, "scouting": scouting})
			n += (d["towers"] as Array).filter(func(t: Dictionary) -> bool: return t["type"] == type).size()
		return n
	check(int(count.call("biological", "flame", {}, "normal")) > int(count.call("technological", "flame", {}, "normal")), "flame vs bio")
	check(int(count.call("technological", "pulse", {}, "normal")) > int(count.call("biological", "pulse", {}, "normal")), "pulse vs tech")
	var sh: Dictionary = Swarms.sample("sample-tech-shield")
	check(int(count.call("technological", "pulse", sh, "hard")) > int(count.call("technological", "pulse", {}, "hard")), "hard scouts shields")
	eq(count.call("technological", "pulse", sh, "normal"), count.call("technological", "pulse", {}, "normal"), "only hard scouts")


func test_controllers_yield_levels() -> void:
	var req: Dictionary = {"attackerRace": "adaptable", "seed": 5, "depth": 2, "kind": "elite", "tier": "skirmish", "template": 2}
	eq(ScriptedDefender.new().level(req), Levels.generate(5, 2, "elite"), "scripted")
	var d: Dictionary = AIDefender.new("normal").defense(req)
	eq((HumanDefender.new(d).level()["towers"] as Array).size(), (d["towers"] as Array).size(), "human")
	eq(AIDefender.new("normal").level(req), Defense.to_level(d), "ai level")


func test_validation_and_defender_rank() -> void:
	check(Defense.validate(_d([{"slot": 999, "type": "gun", "level": 1}]))[0].contains("does not exist"), "bad slot")
	check(", ".join(Defense.validate(_d([{"slot": 1, "type": "gun", "level": 1}, {"slot": 1, "type": "gun", "level": 1}]))).contains("twice"), "dup")
	var many: Array = []
	for s: int in 7:
		many.append({"slot": s, "type": "mortar", "level": 1})
	check(", ".join(Defense.validate(_d(many))).contains("over budget"), "budget")
	var un: Dictionary = DefenderProgress.unlocks(DefenderProgress.fresh())
	check(", ".join(Defense.validate(_d([{"slot": 0, "type": "pulse", "level": 1}]), un)).contains("not unlocked"), "locked archetype")
	check(", ".join(Defense.validate(_d([{"slot": 0, "type": "gun", "level": 3, "path": "a"}]), un)).contains("higher defender rank"), "locked tier")
	var p: Dictionary = DefenderProgress.fresh()
	DefenderProgress.award_verification(p, "a", 3)
	DefenderProgress.award_verification(p, "a", 3)
	eq(p["xp"], 35, "paid once")
	DefenderProgress.award_verification(p, "b", 3)
	check(DefenderProgress.unlocks(p)["archetypes"].has("pulse"), "rank unlocks pulse")


func test_verification_deterministic() -> void:
	var d: Dictionary = AIDefender.new("hard").defense({"attackerRace": "biological", "seed": 4242, "tier": "standard", "template": 3, "scouting": Swarms.samples()[0]})
	var sw: Array = Swarms.samples().filter(func(s: Dictionary) -> bool: return s["race"] == "biological")
	var lvl: Dictionary = Defense.to_level(d)
	var s0: Dictionary = sw[0]
	eq(Swarms.replay(lvl, s0, Rules.NORMALIZED, Swarms.pair_seed(int(d["seed"]), s0["id"])), Swarms.replay(lvl, s0, Rules.NORMALIZED, Swarms.pair_seed(int(d["seed"]), s0["id"])), "replay identical")
	var r1: Dictionary = Defense.verify(d, sw)
	var r2: Dictionary = Defense.verify(Util.parse_json(Util.json(d)), sw)
	eq(r1, r2, "verify deterministic (also after JSON round trip)")
	var tweaked: Dictionary = d.duplicate(true)
	tweaked["towers"] = (d["towers"] as Array).slice(1)
	check(Defense.verify(tweaked, sw)["proof"] != r1["proof"], "proof changes")
	check(not Defense.verify(d, sw.slice(0, 1))["held"], "needs >= %d swarms" % Defense.min_test_swarms())


func test_weak_defense_falls() -> void:
	var strong: Dictionary = AIDefender.new("hard").defense({"attackerRace": "adaptable", "seed": 7, "tier": "siege", "template": 1})
	var weak: Dictionary = strong.duplicate(true)
	weak["towers"] = [{"slot": 0, "type": "frost", "level": 1}]
	weak["graphs"] = {}
	var sw: Array = Swarms.samples().filter(func(s: Dictionary) -> bool: return s["race"] == "adaptable")
	var r: Dictionary = Defense.verify(weak, sw)
	check(not r["held"], "weak defense does not hold")
	check((r["entries"] as Array).all(func(e: Dictionary) -> bool: return bool(e["attackerWon"])), "every swarm wins")


func test_swarms_and_rules() -> void:
	var run: Dictionary = RunLogic.new_run("technological", 77)
	(run["boons"] as Array).append({"id": "vigor", "name": "Vigor", "description": "", "mods": [{"stat": "maxHp", "op": "mul", "value": 0.12}]})
	var sw: Dictionary = Swarms.record(run, {"te_plating": 2}, ["aegis", "drone", "drone", "disruptor"], {"drone": GambitDefaults.default_graph("drone")}, "rec", 1000)
	var lvl: Dictionary = Levels.generate(3, 1, "battle")
	var a: Dictionary = Swarms.replay(lvl, sw, {"talents": true}, 9)
	eq(Swarms.replay(lvl, sw, {"talents": true}, 9), a, "replay identical")
	var back: Dictionary = Codes.decode(Codes.encode_swarm(sw))
	eq(back["kind"], "swarm", "decoded kind")
	eq(Swarms.replay(lvl, back["value"], {"talents": true}, 9), a, "replay after code round trip")
	var s: Dictionary = Swarms.make({"id": "s", "name": "s", "race": "biological", "roster": ["brute"], "source": "recorded", "talents": {"bio_hide": 3}})
	near(Rules.resolve_attacker("biological", {"talents": true}, s).modifiers.resolve("maxHp", 100), 124.0, 1e-9, "talent snapshot")
	eq(Rules.resolve_attacker("biological", Rules.NORMALIZED, s).modifiers.resolve("maxHp", 100), 100, "normalized")
	eq(Rules.resolve_attacker("biological", Rules.NORMALIZED, s).max_actions, 6, "normalized slots")
	var r: Array[String] = Swarms.fit_roster(Swarms.samples()[0]["roster"], 100)
	check(Swarms.roster_cost(r) <= 100, "fit roster")
	eq(Swarms.fit_roster(Swarms.samples()[0]["roster"], 100), r, "fit deterministic")


func test_share_codes() -> void:
	var d: Dictionary = AIDefender.new("hard").defense({"attackerRace": "technological", "seed": 3, "scouting": Swarms.samples()[4]})
	var code: String = Codes.encode_defense(d)
	check(code.begins_with("GSD1."), "prefix")
	check(code.length() < Util.json(d).length(), "compressed")
	var back: Dictionary = Codes.decode(code)
	check(back["ok"], "decodes")
	eq(back["kind"], "defense", "kind")
	eq(back["value"], d, "defense round trip")
	var sb: Dictionary = Codes.decode(Codes.encode_swarm(Swarms.samples()[2]))
	eq(sb["value"], Swarms.samples()[2], "swarm round trip")
	check(String(Codes.decode("hello")["error"]).contains("prefix"), "garbage prefix")
	check(not Codes.decode("GSD1.!!!!")["ok"], "garbage body")


func test_lz_string_web_compat() -> void:
	# Reference value from the lz-string JS library (compressToEncodedURIComponent).
	eq(LZString.compress_uri("hello"), "BYUwNmD2Q", "hello")
	eq(LZString.decompress_uri("BYUwNmD2Q"), "hello", "decompress hello")
	var s: String = "{\"a\":[1,2,3],\"b\":\"ünïcødé ✓ 𝄞\"}"
	eq(LZString.decompress_uri(LZString.compress_uri(s)), s, "unicode round trip")
	var long: String = ""
	for i: int in 300:
		long += "tower%d," % (i % 17)
	eq(LZString.decompress_uri(LZString.compress_uri(long)), long, "long round trip")


func test_campaign_gating() -> void:
	var save: Dictionary = SaveModel.fresh()
	check(not save["defender"]["unlocked"], "locked on fresh save")
	var run: Dictionary = RunLogic.new_run("biological", 12)
	var rng := GRng.new(1)
	for i: int in 4:
		var n: Dictionary = RunLogic.selectable_nodes(run)[0]
		RunLogic.record_battle(run, n["id"], true, 1.0, save["races"]["biological"], rng)
		check(not Campaign.on_battle(save, run, n["id"], true, ["brute"], {}, i)["unlockedNow"], "non-boss win")
		RunLogic.apply_reward(run, run["pendingRewards"][0])
	check(not save["defender"]["unlocked"], "still locked")
	eq((save["library"] as Array).size(), 0, "nothing recorded")
	var boss: Dictionary = RunLogic.selectable_nodes(run)[0]
	eq(boss["kind"], "boss", "boss next")
	check(not Campaign.on_battle(save, run, boss["id"], false, ["brute"], {}, 5)["unlockedNow"], "loss never unlocks")
	RunLogic.record_battle(run, boss["id"], true, 1.0, save["races"]["biological"], rng)
	var out: Dictionary = Campaign.on_battle(save, run, boss["id"], true, ["brute", "swarmling"], {}, 6)
	check(out["unlockedNow"], "boss win unlocks")
	check(save["defender"]["unlocked"], "unlocked")
	eq(save["library"][0]["race"], "biological", "recorded race")
	eq(save["library"][0]["roster"], ["brute", "swarmling"], "recorded roster")
	eq(save["library"][0]["source"], "recorded", "recorded source")
	check(not Campaign.on_battle(save, run, boss["id"], true, ["brute"], {}, 7)["unlockedNow"], "already unlocked")
	var d: Dictionary = AIDefender.new("normal").defense({"attackerRace": "biological", "seed": 8})
	var r2: Dictionary = RunLogic.new_run("biological", 3, [d])
	var cn: Dictionary = {}
	for n: Dictionary in r2["map"]["nodes"]:
		if n["kind"] == "community":
			cn = n
	eq(cn.get("depth"), 2, "community node depth")
	eq(cn.get("defenseId"), d["id"], "community node defense")


func test_repository_contract() -> void:
	var path: String = "user://_test_repo.json"
	var repo := LocalRepository.new(path)
	repo.clear()
	var d: Dictionary = AIDefender.new("hard").defense({"attackerRace": "biological", "seed": 11, "tier": "siege", "template": 1, "scouting": Swarms.samples()[0]})
	var ver: Dictionary = Defense.verify(d, Swarms.samples().slice(0, 2))
	ver["held"] = true  # contract test only needs a held report
	var unver: Dictionary = ver.duplicate()
	unver["held"] = false
	check(not repo.upload(d, unver)["ok"], "rejects unverified")
	var rec: Dictionary = repo.upload(d, ver)
	check(rec["ok"], "upload ok")
	eq(rec["record"]["attempts"], 0, "attempts 0")
	check(repo.list().map(func(x: Dictionary) -> String: return x["id"]).has(d["id"]), "listed")
	repo.record_result(d["id"], {"cleared": false, "race": "biological", "talents": false})
	var after: Dictionary = repo.record_result(d["id"], {"cleared": true, "race": "technological", "talents": false})["record"]
	eq(after["attempts"], 2, "attempts")
	eq(after["clears"], 1, "clears")
	eq(after["byRace"], {"biological": {"attempts": 1, "clears": 0}, "technological": {"attempts": 1, "clears": 1}}, "byRace")
	eq(repo.get_record(d["id"])["defense"], d, "stored defense")
	var renamed: Dictionary = d.duplicate(true)
	renamed["name"] = "renamed"
	repo.upload(renamed, ver)
	var same: Array = repo.list().filter(func(x: Dictionary) -> bool: return x["id"] == d["id"])
	eq(same.size(), 1, "no duplicate")
	eq(same[0]["defense"]["name"], "renamed", "updated")
	check(not repo.record_result("nope", {"cleared": true, "race": "adaptable", "talents": false})["ok"], "unknown id fails")
	eq(LocalRepository.new(path).list()[0]["id"], d["id"], "persists across instances")
	DirAccess.remove_absolute(path)
