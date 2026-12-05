class_name AIDefender
extends DefenderController
## Heuristic AI defender. easy: ~70% budget, random slots, tier 1, race-blind.
## normal: race-countering archetype weights, coverage-ranked slots, upgrades to tier 2, race paths.
## hard: normal + scouting of a swarm loadout, tier 3, programmed tower gambits.

var difficulty: String


func _init(diff: String) -> void:
	kind = "ai"
	difficulty = diff


func level(req: Dictionary) -> Dictionary:
	return Defense.to_level(defense(req))


func weights(race: String, scouting: Dictionary) -> Dictionary:
	var w: Dictionary = {}
	if difficulty == "easy":
		for t: String in DB.tower_types():
			w[t] = 1.0
		return w
	for k: String in (DB.opposition()["raceWeights"][race] as Dictionary).keys():
		w[k] = float(DB.opposition()["raceWeights"][race][k])
	var s: Dictionary = Defense.scout(scouting) if difficulty == "hard" else {}
	if not s.is_empty():
		if float(s["cheap"]) > 0.5:
			w["flame"] += 1.5
			w["tesla"] += 1.5
			w["mortar"] += 1.5
		if int(s["shielders"]) > 0:
			w["pulse"] += 2.0
		if float(s["tanks"]) > 0.3:
			w["gun"] += 1.0
			w["frost"] += 1.0
		if int(s["empers"]) > 0:
			w["mortar"] += 1.0
	return w


func _coverage(path: Array, l: float, slot: Dictionary, r: float) -> float:
	var c: float = 0.0
	var s: float = 0.0
	while s < l:
		var p: Dictionary = Levels.point_at(path, s)
		if Util.dist(p["x"], p["y"], slot["x"], slot["y"]) <= r:
			c += 1.0 + s / l
		s += 10.0
	return c


static var _cov_cache: Dictionary = {}


func _best_slot(free: Array, slots: Array, path: Array, l: float, r: float) -> int:
	var best: int = -1
	var best_c: float = -INF
	var key: String = "%d:%d:%s" % [path.size(), int(l * 1000.0), r]
	if not _cov_cache.has(key):
		var arr: PackedFloat64Array = []
		for sl: Dictionary in slots:
			arr.append(_coverage(path, l, sl, r))
		_cov_cache[key] = arr
	var cov: PackedFloat64Array = _cov_cache[key]
	for id: int in free:
		var c: float = cov[id]
		if c > best_c or (c == best_c and id < best):
			best = id
			best_c = c
	return best


func defense(req: Dictionary) -> Dictionary:
	var race: String = req["attackerRace"]
	var seed_value: int = int(req["seed"])
	var rng := GRng.new((seed_value ^ 0xdef) & 0xFFFFFFFF)
	var template: int = int(req["template"]) if req.get("template") != null else rng.range_int(0, DB.map_count() - 1)
	var tier_id: String = String(req["tier"]) if req.get("tier") != null else "standard"
	var budget: float = float(Defense.tier(tier_id)["defense"])
	var slots: Array = Defense.build_slots(template)
	var path: Array = Levels.path_of(template)
	var l: float = Levels.path_length(path)
	var scouting: Dictionary = req.get("scouting", {}) if req.get("scouting") is Dictionary else {}
	var w: Dictionary = weights(race, scouting)
	var limits: Dictionary = req.get("limits", {}) if req.get("limits") is Dictionary else {}
	if limits.has("archetypes"):
		for t: String in DB.tower_types():
			if not (limits["archetypes"] as Dictionary).has(t):
				w[t] = 0.0
	var spendable: float = budget * 0.7 if difficulty == "easy" else budget
	var tower_share: float = 1.0 if difficulty == "easy" else (0.75 if difficulty == "normal" else 0.65)
	var towers: Array = []
	var spent: int = 0
	var free: Array[int] = []
	for sl: Dictionary in slots:
		free.append(int(sl["id"]))
	var guard: int = 0
	while not free.is_empty():
		var g0: int = guard
		guard += 1
		if g0 >= 200:
			break
		var type: String = _pick_type(w, towers, race, rng)
		var c: int = int(DB.tower(type)["cost"])
		if float(spent + c) > spendable * tower_share:
			if float(spent + 45) > spendable * tower_share:
				break
			continue
		var slot_id: int
		if difficulty == "easy":
			slot_id = int(rng.pick(free))
		else:
			slot_id = _best_slot(free, slots, path, l, float(DB.tower(type)["range"]))
		free.erase(slot_id)
		towers.append({"slot": slot_id, "type": type, "level": 1})
		spent += c
	if difficulty != "easy":
		var max_tier: int = mini(3 if difficulty == "hard" else 2, int(limits.get("maxTier", 3)))
		var progress: bool = true
		while progress:
			progress = false
			# stable sort by weight (desc), ties keep build order
			var order: Array = []
			for i: int in towers.size():
				order.append([towers[i], i])
			order.sort_custom(func(a: Array, b: Array) -> bool:
				var wa: float = float(w[a[0]["type"]])
				var wb: float = float(w[b[0]["type"]])
				return wa > wb if wa != wb else int(a[1]) < int(b[1]))
			for pair: Array in order:
				var t: Dictionary = pair[0]
				if int(t["level"]) >= max_tier:
					continue
				var delta: int = DB.tower_cost(t["type"], int(t["level"]) + 1) - DB.tower_cost(t["type"], int(t["level"]))
				if float(spent + delta) > spendable:
					continue
				t["level"] = int(t["level"]) + 1
				spent += delta
				progress = true
				if int(t["level"]) == 2:
					t["path"] = String(DB.opposition()["pathPick"][t["type"]][race])
		for type: String in ["frost", "gun"]:
			if float(w[type]) <= 0.0:
				continue
			while not free.is_empty() and float(spent + int(DB.tower(type)["cost"])) <= spendable:
				var id: int = _best_slot(free, slots, path, l, float(DB.tower(type)["range"]))
				free.erase(id)
				towers.append({"slot": id, "type": type, "level": 1})
				spent += int(DB.tower(type)["cost"])
	return {"kind": "defense", "version": 1, "id": "ai-%s-%s" % [difficulty, GraphModel._base36(absi(seed_value))], "name": "AI %s defense" % difficulty,
		"author": "AI", "template": template, "tier": tier_id, "seed": seed_value & 0xFFFFFFFF, "towers": towers, "graphs": graphs(towers, scouting), "createdAt": 0}


func _pick_type(w: Dictionary, towers: Array, race: String, rng: GRng) -> String:
	var counts: Dictionary = {}
	for t: Dictionary in towers:
		var dt: String = DB.tower(t["type"])["damageType"]
		counts[dt] = int(counts.get(dt, 0)) + 1
	var adj: Array = []
	var tot: float = 0.0
	for t: String in DB.tower_types():
		var x: float = float(w[t])
		if race == "adaptable" and difficulty != "easy":
			x = x / float(1 + int(counts.get(DB.tower(t)["damageType"], 0)))
		adj.append([t, x])
		tot += x
	var r: float = rng.next() * tot
	for e: Array in adj:
		r -= float(e[1])
		if r <= 0.0:
			return e[0]
	return adj[0][0]


## Hard AI programs its towers from scouting; others use the default tower graphs.
func graphs(towers: Array, scouting: Dictionary) -> Dictionary:
	if difficulty != "hard":
		return {}
	var s: Dictionary = Defense.scout(scouting)
	var out: Dictionary = {}
	for t: Dictionary in towers:
		var type: String = t["type"]
		if out.has(type):
			continue
		var rows: Array = [{"when": {"type": "leakImminent", "params": {"range": 160}}, "action": "targetFirst"}]
		if not s.is_empty() and int(s["healers"]) > 0 and type != "mortar":
			rows.append({"when": {"type": "healerInRange"}, "action": "targetHealer"})
		if not s.is_empty() and int(s["shielders"]) > 0 and (type == "pulse" or type == "tesla"):
			rows.append({"action": "targetShielded"})
		if not s.is_empty() and float(s["tanks"]) > 0.3 and type == "gun":
			rows.append({"action": "targetHighestHp"})
		for r: Dictionary in GambitDefaults.tower_rows(type):
			if r["action"] != "targetFirst" or r.has("when"):
				rows.append(r)
		rows.append({"action": "targetFirst"})
		out[type] = GambitDefaults.build_priority_graph(type, rows.slice(0, 6), "tower")
	return out
