class_name Defense
extends RefCounted
## Defender side: build slots, serializable defense loadouts, validation and deterministic verification.
## DefenseLoadout: { kind:"defense", version:1, id, name, author, template, tier, seed,
##                   towers: [{slot, type, level, path?}], graphs: {archetype: tower graph}, createdAt }

static var _slot_cache: Dictionary = {}


static func budget_tiers() -> Dictionary:
	return DB.opposition()["budgetTiers"]


static func tier(id: String) -> Dictionary:
	return budget_tiers().get(id, {})


static func min_test_swarms() -> int:
	return int(DB.opposition()["minTestSwarms"])


## Allowed build slots for a map template (deterministic): [{id, x, y}]
static func build_slots(template: int) -> Array:
	if _slot_cache.has(template):
		return _slot_cache[template]
	var path: Array = Levels.path_of(template)
	var l: float = Levels.path_length(path)
	var out: Array = []
	var s: float = 40.0
	while s < l - 30.0:
		var a: Dictionary = Levels.point_at(path, s)
		var b: Dictionary = Levels.point_at(path, s + 1.0)
		var dx: float = float(b["x"]) - float(a["x"])
		var dy: float = float(b["y"]) - float(a["y"])
		var ln: float = Util.hypot(dx, dy)
		if ln == 0.0:
			ln = 1.0
		for side: float in [-1.0, 1.0]:
			var qx: float = float(Util.js_round(float(a["x"]) - (dy / ln) * 50.0 * side))
			var qy: float = float(Util.js_round(float(a["y"]) + (dx / ln) * 50.0 * side))
			if qx < 24.0 or qy < 24.0 or qx > Levels.MAP_W - 24.0 or qy > Levels.MAP_H - 24.0:
				continue
			if Levels.dist_to_path(path, qx, qy) < 36.0:
				continue
			var clash: bool = false
			for o: Dictionary in out:
				if Util.dist(o["x"], o["y"], qx, qy) < 46.0:
					clash = true
					break
			if clash:
				continue
			out.append({"id": out.size(), "x": qx, "y": qy})
		s += 58.0
	_slot_cache[template] = out
	return out


static func cost(d: Dictionary) -> int:
	var c: int = 0
	for t: Dictionary in d["towers"]:
		c += DB.tower_cost(t["type"], int(t["level"]))
	return c


static func to_level(d: Dictionary) -> Dictionary:
	var template: int = int(d["template"])
	var slots: Array = build_slots(template)
	var tr: Dictionary = tier(d["tier"])
	var towers: Array = []
	for t: Dictionary in d["towers"]:
		var sl: Dictionary = slots[int(t["slot"])]
		var tw: Dictionary = {"type": t["type"], "x": sl["x"], "y": sl["y"], "level": int(t["level"])}
		if int(t["level"]) >= 2:
			tw["path"] = String(t.get("path", "a")) if String(t.get("path", "")) != "" else "a"
		towers.append(tw)
	return {"seed": int(d["seed"]), "depth": 0, "kind": "community", "template": template, "path": Levels.path_of(template),
		"quota": int(tr["quota"]), "budget": int(tr["attack"]), "name": d["name"], "towers": towers, "towerGraphs": d.get("graphs", {})}


## limits: { archetypes?: Dictionary(set), maxTier?: int }. Returns a list of problems.
static func validate(d: Dictionary, limits: Dictionary = {}) -> Array[String]:
	var errs: Array[String] = []
	var template: int = int(d.get("template", -1))
	if template < 0 or template >= DB.map_count():
		return ["unknown map template"]
	if tier(String(d.get("tier", ""))).is_empty():
		return ["unknown budget tier"]
	var slots: Array = build_slots(template)
	var used: Dictionary = {}
	for t: Dictionary in d["towers"]:
		var slot: int = int(t["slot"])
		if slot < 0 or slot >= slots.size():
			errs.append("slot %d does not exist" % slot)
		if used.has(slot):
			errs.append("slot %d used twice" % slot)
		used[slot] = true
		if not DB.has_tower(String(t["type"])):
			errs.append("unknown tower %s" % t["type"])
			continue
		var nm: String = DB.tower(t["type"])["name"]
		var lv: int = int(t["level"])
		if lv < 1 or lv > DB.max_tier():
			errs.append("%s: tier %d out of range" % [nm, lv])
		if limits.has("archetypes") and not (limits["archetypes"] as Dictionary).has(t["type"]):
			errs.append("%s is not unlocked for your defender rank" % nm)
		if limits.has("maxTier") and int(limits["maxTier"]) > 0 and lv > int(limits["maxTier"]):
			errs.append("tier %d needs a higher defender rank" % lv)
		var p: String = String(t.get("path", ""))
		if p != "" and p != "a" and p != "b":
			errs.append("bad upgrade path")
	var c: int = cost(d)
	var budget: int = int(tier(d["tier"])["defense"])
	if c > budget:
		errs.append("over budget: %d / %d" % [c, budget])
	var allowed: Dictionary = {}
	for t: String in NodeRegistry.base_types("tower"):
		allowed[t] = true
	var graphs: Dictionary = d.get("graphs", {})
	for type: String in graphs.keys():
		var g: Dictionary = graphs[type]
		var abil: Array = DB.tower(type).get("abilities", [])
		var v: Dictionary = GraphModel.validate(g, {"abilities": abil, "allowedTypes": allowed})
		if not v["ok"] or String(g.get("domain", "")) != "tower":
			var msg: String = String(v["errors"][0]["message"]) if not (v["errors"] as Array).is_empty() else "not a tower graph"
			errs.append("%s graph: %s" % [DB.tower(type).get("name", type), msg])
	return errs


## Normalize an untrusted defense. Returns {} on failure (reason appended to out_err).
static func parse(raw: Variant, out_err: Array = []) -> Dictionary:
	if not (raw is Dictionary) or raw.get("kind") != "defense" or not (raw.get("towers") is Array):
		out_err.append("not a defense loadout")
		return {}
	var graphs: Dictionary = {}
	var rg: Variant = raw.get("graphs", {})
	if rg is Dictionary:
		for k: Variant in (rg as Dictionary).keys():
			if DB.has_tower(String(k)):
				var g: Dictionary = GraphModel.parse((rg as Dictionary)[k])
				if not g.is_empty():
					graphs[String(k)] = g
	var towers: Array = []
	for t: Variant in raw["towers"]:
		if not (t is Dictionary):
			continue
		var td: Dictionary = t
		var tw: Dictionary = {"slot": Util.to_int(td.get("slot")), "type": String(td.get("type", "")), "level": Util.to_int(td.get("level"))}
		if String(td.get("path", "")) != "":
			tw["path"] = String(td["path"])
		towers.append(tw)
	var tr: String = String(raw.get("tier", "standard"))
	return {"kind": "defense", "version": 1, "id": str(raw.get("id", "")), "name": str(raw.get("name", "Unnamed defense")).left(60),
		"author": str(raw.get("author", "anon")).left(40), "template": Util.to_int(raw.get("template")), "tier": tr if not tier(tr).is_empty() else "standard",
		"seed": Util.to_int(raw.get("seed")) & 0xFFFFFFFF, "towers": towers, "graphs": graphs, "createdAt": Util.to_int(raw.get("createdAt"))}


# ------------------------------------------------------------------ scouting + verification
## Scouting summary of a swarm (used by the hard AI). {} when unknown.
static func scout(swarm: Dictionary) -> Dictionary:
	if swarm.is_empty() or (swarm["roster"] as Array).is_empty():
		return {}
	var roster: Array = swarm["roster"]
	var n: float = float(roster.size())
	var cheap: int = 0
	var healers: int = 0
	var shielders: int = 0
	var empers: int = 0
	var tanks: int = 0
	for u: Variant in roster:
		var d: Dictionary = DB.unit(String(u))
		var ab: Array = d["abilities"]
		if int(d["cost"]) <= 15: cheap += 1
		if ab.has("heal"): healers += 1
		if ab.has("shield"): shielders += 1
		if ab.has("emp"): empers += 1
		if float(d["hp"]) >= 200.0: tanks += 1
	return {"cheap": float(cheap) / n, "healers": healers, "shielders": shielders, "empers": empers, "tanks": float(tanks) / n, "n": int(n)}


## Replay a defense against each test swarm. Deterministic: same inputs → same report.
## { held, rules, entries: [{swarmId, swarmName, race, attackerWon, breached, quota, time}], proof }
static func verify(d: Dictionary, swarms: Array, rules: Dictionary = Rules.NORMALIZED) -> Dictionary:
	var level: Dictionary = to_level(d)
	var entries: Array = []
	for s: Dictionary in swarms:
		var r: Dictionary = Swarms.replay(level, s, rules, Swarms.pair_seed(int(d["seed"]), s["id"]))
		entries.append({"swarmId": s["id"], "swarmName": s["name"], "race": s["race"], "attackerWon": r["won"], "breached": r["breached"],
			"quota": r["quota"], "time": snappedf(float(r["time"]), 0.001)})
	var held: bool = swarms.size() >= min_test_swarms() and validate(d).is_empty()
	for e: Dictionary in entries:
		if bool(e["attackerWon"]):
			held = false
	var anon: Dictionary = d.duplicate(true)
	anon["name"] = ""
	anon["author"] = ""
	anon["createdAt"] = 0
	var ids: Array = []
	for s: Dictionary in swarms:
		ids.append(s["id"])
	var proof: String = Util.fnv_hex(Util.json({"d": anon, "s": ids, "rules": rules, "entries": entries}))
	return {"held": held, "rules": rules.duplicate(), "entries": entries, "proof": proof}
