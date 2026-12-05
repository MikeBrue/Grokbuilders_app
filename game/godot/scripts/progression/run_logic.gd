class_name RunLogic
extends RefCounted
## Roguelite run: branching map of encounters, in-run rewards, end-of-run payout (wins AND losses,
## losses scaled by progress). Everything is scoped to the run's race. Pure functions over
## JSON-compatible Dictionaries (so runs save/resume as-is).
## RunState: { race, seed, map: {nodes:[{id,depth,kind,next,seed,defense?,defenseId?}]}, current, cleared,
##             boons, unlockedNodes, unlockedUnits, status: "map"|"reward"|"over", pendingRewards, won, lastProgress }


static func run_depth() -> int:
	return int(DB.sim_cfg()["runDepth"])


static func generate_map(seed_value: int, depth: int = -1) -> Dictionary:
	var dep: int = depth if depth > 0 else run_depth()
	var rng := GRng.new(seed_value)
	var layers: Array = []
	for d: int in dep:
		var width: int = 1 if (d == 0 or d == dep - 1) else rng.range_int(2, 3)
		var layer: Array = []
		for i: int in width:
			# object literal order in the web version: id, depth, next, seed (rng), kind (rng)
			var node_seed: int = rng.range_int(1, 1000000000)
			var kind: String = "battle"
			if d == dep - 1:
				kind = "boss"
			elif d > 0 and rng.next() < 0.35:
				kind = "elite"
			layer.append({"id": "d%dn%d" % [d, i], "depth": d, "next": [], "seed": node_seed, "kind": kind})
		layers.append(layer)
	for d: int in dep - 1:
		var cur: Array = layers[d]
		var nxt: Array = layers[d + 1]
		for i: int in cur.size():
			var n: Dictionary = cur[i]
			var j: int = Util.js_round((float(i) / float(maxi(1, cur.size() - 1))) * float(nxt.size() - 1))
			(n["next"] as Array).append(nxt[j]["id"])
			var k: int = j + (-1 if rng.next() < 0.5 else 1)
			if k >= 0 and k < nxt.size() and rng.next() < 0.6:
				(n["next"] as Array).append(nxt[k]["id"])
		for j: int in nxt.size():
			var m: Dictionary = nxt[j]
			var reached: bool = false
			for n: Dictionary in cur:
				if (n["next"] as Array).has(m["id"]):
					reached = true
			if not reached:
				var idx: int = mini(cur.size() - 1, Util.js_round((float(j) / float(maxi(1, nxt.size() - 1))) * float(cur.size() - 1)))
				(cur[idx]["next"] as Array).append(m["id"])
	var nodes: Array = []
	for layer: Array in layers:
		nodes.append_array(layer)
	return {"nodes": nodes}


## Community defenses (if any) become a "community" node at depth 2.
static func new_run(race: String, seed_value: int, community: Array = []) -> Dictionary:
	var map: Dictionary = generate_map(seed_value)
	if not community.is_empty():
		var rng := GRng.new((seed_value ^ 0xc0) & 0xFFFFFFFF)
		var layer: Array = (map["nodes"] as Array).filter(func(n: Dictionary) -> bool: return int(n["depth"]) == 2)
		var node: Dictionary = layer[rng.range_int(0, layer.size() - 1)]
		var d: Dictionary = rng.pick(community)
		node["kind"] = "community"
		node["defense"] = d
		node["defenseId"] = d["id"]
	return {"race": race, "seed": seed_value, "map": map, "current": null, "cleared": [], "boons": [], "unlockedNodes": [], "unlockedUnits": [],
		"status": "map", "pendingRewards": [], "won": false, "lastProgress": 0.0}


static func node_of(run: Dictionary, id: String) -> Dictionary:
	for n: Dictionary in run["map"]["nodes"]:
		if n["id"] == id:
			return n
	return {}


static func selectable_nodes(run: Dictionary) -> Array:
	if run["status"] != "map":
		return []
	if run["current"] == null:
		return (run["map"]["nodes"] as Array).filter(func(n: Dictionary) -> bool: return int(n["depth"]) == 0)
	var cur: Dictionary = node_of(run, run["current"])
	return (run["map"]["nodes"] as Array).filter(func(n: Dictionary) -> bool: return (cur["next"] as Array).has(n["id"]))


static func map_depth(run: Dictionary) -> int:
	var d: int = 0
	for n: Dictionary in run["map"]["nodes"]:
		d = maxi(d, int(n["depth"]))
	return d + 1


## Campaign defenders: scripted layouts, or the uploaded human defense for community nodes.
static func level_for(n: Dictionary, race: String = "biological") -> Dictionary:
	if n.has("defense"):
		var lvl: Dictionary = Defense.to_level(n["defense"])
		lvl["depth"] = n["depth"]
		lvl["name"] = "[Community] %s" % n["defense"]["name"]
		return lvl
	return ScriptedDefender.new().level({"attackerRace": race, "seed": int(n["seed"]), "depth": int(n["depth"]), "kind": n["kind"]})


# ---------------------------------------------------------------- loadout
static func talent_state(race: String, progress: Dictionary) -> Dictionary:
	return {"race": race, "essence": int(progress.get("essence", 0)), "talents": progress.get("talents", {})}


## Combine one race's talents with that race's run state. Foreign-race data cannot enter.
static func build_loadout(race: String, progress: Dictionary, run: Dictionary = {}) -> Loadout:
	var lo := Loadout.new(race)
	if not run.is_empty() and run["race"] != race:
		push_warning("run is %s, loadout requested for %s" % [run["race"], race])
		run = {}
	var ts: Dictionary = talent_state(race, progress)
	lo.modifiers.add_all(Talents.modifiers(ts))
	for b: Dictionary in run.get("boons", []):
		for m: Dictionary in b["mods"]:
			var mm: Dictionary = {"race": race, "stat": m["stat"], "op": m["op"], "value": m["value"], "source": "boon:%s" % b["id"]}
			if m.has("unitType"):
				mm["unitType"] = m["unitType"]
			lo.modifiers.add(mm)
	var tu: Dictionary = Talents.unlocks(ts)
	for t: String in NodeRegistry.base_types("unit"):
		lo.allowed_node_types[t] = true
	for t: String in tu["nodeTypes"]:
		lo.allowed_node_types[t] = true
	for t: Variant in run.get("unlockedNodes", []):
		lo.allowed_node_types[String(t)] = true
	for id: String in DB.units_of_race(race):
		var u: Dictionary = DB.unit(id)
		if bool(u["starter"]) or (tu["unitTypes"] as Array).has(id) or (run.get("unlockedUnits", []) as Array).has(id):
			lo.unit_types.append(id)
	lo.max_actions = Util.js_round(lo.modifiers.resolve("gambitSlots", float(DB.base_gambit_slots())))
	lo.budget_bonus = Util.js_round(lo.modifiers.resolve("startBudget", 0.0))
	return lo


# ---------------------------------------------------------------- rewards
static func roll_rewards(run: Dictionary, progress: Dictionary, rng: GRng, count: int = 3) -> Array:
	var lo: Loadout = build_loadout(run["race"], progress, run)
	var pool: Array = []
	for b: Dictionary in DB.boons()["any"]:
		pool.append({"kind": "boon", "boon": b.duplicate(true)})
	for b: Dictionary in DB.boons()[run["race"]]:
		pool.append({"kind": "boon", "boon": b.duplicate(true)})
	for u: String in DB.units_of_race(run["race"]):
		if not lo.unit_types.has(u):
			pool.append({"kind": "unit", "unitType": u})
	for n: String in NodeRegistry.locked_types():
		if not lo.allowed_node_types.has(n):
			pool.append({"kind": "node", "nodeType": n})
	rng.shuffle(pool)
	var out: Array = []
	for k: String in ["unit", "node", "boon"]:
		for p: Dictionary in pool:
			if p["kind"] == k and not _has_ref(out, p):
				out.append(p)
				break
	for p: Dictionary in pool:
		if out.size() < count and not _has_ref(out, p):
			out.append(p)
	return out.slice(0, count)


static func _has_ref(arr: Array, x: Dictionary) -> bool:
	for a: Variant in arr:
		if is_same(a, x):
			return true
	return false


static func reward_label(r: Dictionary) -> Dictionary:
	match String(r["kind"]):
		"boon":
			return {"title": r["boon"]["name"], "text": r["boon"]["description"]}
		"unit":
			return {"title": "New unit: %s" % DB.unit(r["unitType"])["name"], "text": "%s (this run)" % DB.unit(r["unitType"])["blurb"]}
	var nd: Dictionary = NodeRegistry.registry("unit")[r["nodeType"]]
	return {"title": "Gambit node: %s" % nd["label"], "text": "%s (this run)" % nd["description"]}


static func apply_reward(run: Dictionary, r: Dictionary) -> void:
	match String(r["kind"]):
		"boon":
			(run["boons"] as Array).append(r["boon"])
		"unit":
			if not (run["unlockedUnits"] as Array).has(r["unitType"]):
				(run["unlockedUnits"] as Array).append(r["unitType"])
		"node":
			if not (run["unlockedNodes"] as Array).has(r["nodeType"]):
				(run["unlockedNodes"] as Array).append(r["nodeType"])
	run["pendingRewards"] = []
	run["status"] = "map"


# ---------------------------------------------------------------- results & payout
static func record_battle(run: Dictionary, node_id: String, won: bool, progress_frac: float, progress: Dictionary, rng: GRng) -> void:
	var node: Dictionary = node_of(run, node_id)
	if won:
		(run["cleared"] as Array).append(node_id)
		run["current"] = node_id
		if node["kind"] == "boss":
			run["status"] = "over"
			run["won"] = true
			run["lastProgress"] = 1.0
			return
		run["pendingRewards"] = roll_rewards(run, progress, rng)
		run["status"] = "reward"
	else:
		run["status"] = "over"
		run["won"] = false
		run["lastProgress"] = progress_frac


## Essence for a finished run. Losses still pay, scaled by how far you got.
static func run_essence(run: Dictionary, gain_mul: float = 1.0) -> int:
	var base: float = 0.0
	for id: Variant in run["cleared"]:
		var n: Dictionary = node_of(run, String(id))
		var kind: String = n["kind"]
		base += 10.0 + 4.0 * float(n["depth"]) + (8.0 if kind == "elite" or kind == "community" else 0.0) + (30.0 if kind == "boss" else 0.0)
	if not bool(run["won"]):
		base = base * 0.75 + 6.0 * float(run["lastProgress"])
	return Util.js_round(base * gain_mul)


## Bank a finished run into ONLY that race's progression.
static func bank_run(run: Dictionary, progress: Dictionary) -> int:
	var stack: ModifierStack = build_loadout(run["race"], progress).modifiers
	var earned: int = run_essence(run, stack.resolve("essenceGain", 1.0))
	progress["essence"] = int(progress["essence"]) + earned
	var st: Dictionary = progress["stats"]
	st["runs"] = int(st["runs"]) + 1
	if bool(run["won"]):
		st["wins"] = int(st["wins"]) + 1
	st["totalEarned"] = int(st["totalEarned"]) + earned
	st["bestDepth"] = maxi(int(st["bestDepth"]), (run["cleared"] as Array).size())
	return earned
