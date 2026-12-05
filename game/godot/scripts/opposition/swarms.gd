class_name Swarms
extends RefCounted
## Serializable attacker loadouts ("swarm builds"), bundled samples, deterministic replay.
## SwarmLoadout: { kind:"swarm", version:1, id, name, race, roster (spawn order), graphs, source: sample|recorded|imported,
##                 talents, boons, unlockedNodes, unlockedUnits, createdAt }


static func roster_cost(roster: Array) -> int:
	var c: int = 0
	for u: Variant in roster:
		c += int(DB.unit(String(u))["cost"])
	return c


## Deterministically drop units (in order) that do not fit the budget.
static func fit_roster(roster: Array, budget: int) -> Array[String]:
	var out: Array[String] = []
	var spent: int = 0
	for u: Variant in roster:
		var c: int = int(DB.unit(String(u))["cost"])
		if spent + c > budget:
			continue
		out.append(String(u))
		spent += c
	return out


static func make(p: Dictionary) -> Dictionary:
	var graphs: Dictionary = {}
	var given: Dictionary = p.get("graphs", {})
	for u: Variant in p["roster"]:
		var ut: String = String(u)
		if graphs.has(ut):
			continue
		graphs[ut] = GraphModel.clone(given[ut]) if given.has(ut) and not (given[ut] as Dictionary).is_empty() else GambitDefaults.default_graph(ut)
	var roster: Array = []
	for u: Variant in p["roster"]:
		roster.append(String(u))
	return {"kind": "swarm", "version": 1, "id": String(p["id"]), "name": String(p["name"]), "race": String(p["race"]), "roster": roster,
		"graphs": graphs, "source": String(p.get("source", "imported")), "talents": (p.get("talents", {}) as Dictionary).duplicate(true),
		"boons": (p.get("boons", []) as Array).duplicate(true), "unlockedNodes": (p.get("unlockedNodes", []) as Array).duplicate(),
		"unlockedUnits": (p.get("unlockedUnits", []) as Array).duplicate(), "createdAt": int(p.get("createdAt", 0))}


static var _samples: Array = []


## Bundled sample swarms (data/opposition.json) so Defender Mode works on a fresh install.
static func samples() -> Array:
	if _samples.is_empty():
		for s: Dictionary in DB.opposition()["sampleSwarms"]:
			_samples.append(make({"id": s["id"], "name": s["name"], "race": s["race"], "roster": s["roster"], "source": "sample"}))
	return _samples


static func sample(id: String) -> Dictionary:
	for s: Dictionary in samples():
		if s["id"] == id:
			return s
	return {}


static func record(run: Dictionary, talents: Dictionary, roster: Array, graphs: Dictionary, name: String, now: int) -> Dictionary:
	return make({"id": "rec-%s-%s" % [GraphModel._base36(now), GraphModel._base36(int(run["seed"]))], "name": name, "race": run["race"], "roster": roster,
		"graphs": graphs, "source": "recorded", "talents": talents, "boons": run.get("boons", []), "unlockedNodes": run.get("unlockedNodes", []),
		"unlockedUnits": run.get("unlockedUnits", []), "createdAt": now})


## Stable seed for a (defense, swarm) pairing, so replays are identical (matches the web pairSeed).
static func pair_seed(defense_seed: int, swarm_id: String) -> int:
	return Util.fnv_u32(swarm_id, (2166136261 ^ defense_seed) & 0xFFFFFFFF)


static func battle(level: Dictionary, swarm: Dictionary, rules: Dictionary, seed_value: int) -> Battle:
	var lo: Loadout = Rules.resolve_attacker(swarm["race"], rules, swarm)
	var usable: Array = (swarm["roster"] as Array).filter(func(u: Variant) -> bool: return lo.unit_types.has(String(u)))
	var roster: Array[String] = fit_roster(usable, int(level["budget"]))
	return Battle.new({"race": swarm["race"], "level": level, "roster": roster, "graphs": swarm["graphs"], "modifiers": lo.modifiers,
		"allowedNodeTypes": lo.allowed_node_types, "maxActions": lo.max_actions, "seed": seed_value})


static func replay(level: Dictionary, swarm: Dictionary, rules: Dictionary, seed_value: int) -> Dictionary:
	return battle(level, swarm, rules, seed_value).run_to_end()


## Validate + normalize an untrusted swarm. Returns {} on failure (error in `out_err[0]`).
static func parse(raw: Variant, out_err: Array = []) -> Dictionary:
	if not (raw is Dictionary) or raw.get("kind") != "swarm" or not (raw.get("roster") is Array) or not (raw.get("id") is String):
		out_err.append("not a swarm loadout")
		return {}
	var race: String = String(raw.get("race", ""))
	if not DB.RACES.has(race):
		out_err.append("unknown race")
		return {}
	for u: Variant in raw["roster"]:
		if String(DB.unit(String(u)).get("race", "")) != race:
			out_err.append("unit %s is not %s" % [u, race])
			return {}
	var graphs: Dictionary = {}
	var rg: Variant = raw.get("graphs", {})
	if rg is Dictionary:
		for k: Variant in (rg as Dictionary).keys():
			if String(DB.unit(String(k)).get("race", "")) == race:
				var g: Dictionary = GraphModel.parse((rg as Dictionary)[k])
				if not g.is_empty():
					graphs[String(k)] = g
	var src: String = String(raw.get("source", ""))
	var p: Dictionary = (raw as Dictionary).duplicate(true)
	p["graphs"] = graphs
	p["source"] = src if src == "sample" or src == "recorded" else "imported"
	p["createdAt"] = Util.to_int(raw.get("createdAt", 0))
	for key: String in ["talents"]:
		if not (p.get(key) is Dictionary):
			p[key] = {}
	for key: String in ["boons", "unlockedNodes", "unlockedUnits"]:
		if not (p.get(key) is Array):
			p[key] = []
	return make(p)
