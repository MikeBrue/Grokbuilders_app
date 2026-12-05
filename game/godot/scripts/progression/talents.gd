class_name Talents
extends RefCounted
## Data-driven per-race talent trees (data/talents.json) + pure purchase/refund rules.
## A talent state is { race, essence, talents: {id: rank} }. A talent can only ever be owned by,
## bought for, or applied to its own race.


static func tree(race: String) -> Array:
	return DB.talent_trees().get(race, [])


static func def(race: String, id: String) -> Dictionary:
	for t: Dictionary in tree(race):
		if t["id"] == id:
			return t
	return {}


static func owner_race(id: String) -> String:
	for race: String in DB.RACES:
		if not def(race, id).is_empty():
			return race
	return ""


static func rank_of(s: Dictionary, id: String) -> int:
	return int((s["talents"] as Dictionary).get(id, 0))


static func cost_of(t: Dictionary, rank_index: int) -> int:
	return int(t["cost"][rank_index])


static func max_rank(t: Dictionary) -> int:
	return (t["cost"] as Array).size()


## { ok, reason }
static func can_purchase(s: Dictionary, id: String) -> Dictionary:
	var race: String = s["race"]
	var t: Dictionary = def(race, id)
	if t.is_empty():
		var other: String = owner_race(id)
		return {"ok": false, "reason": ("%s belongs to the %s tree, not %s" % [id, other, race]) if other != "" else "unknown talent %s" % id}
	var rank: int = rank_of(s, id)
	if rank >= max_rank(t):
		return {"ok": false, "reason": "already at max rank"}
	for r: Dictionary in t["requires"]:
		if rank_of(s, r["id"]) < int(r["rank"]):
			return {"ok": false, "reason": "requires %s rank %d" % [def(race, r["id"]).get("name", r["id"]), int(r["rank"])]}
	var cost: int = cost_of(t, rank)
	if int(s["essence"]) < cost:
		return {"ok": false, "reason": "needs %d %s (have %d)" % [cost, DB.currency_name(race), int(s["essence"])]}
	return {"ok": true, "reason": ""}


static func purchase(s: Dictionary, id: String) -> Dictionary:
	var chk: Dictionary = can_purchase(s, id)
	if not chk["ok"]:
		return chk
	var t: Dictionary = def(s["race"], id)
	var rank: int = rank_of(s, id)
	s["essence"] = int(s["essence"]) - cost_of(t, rank)
	s["talents"][id] = rank + 1
	return chk


static func can_refund(s: Dictionary, id: String) -> Dictionary:
	var race: String = s["race"]
	var t: Dictionary = def(race, id)
	if t.is_empty():
		return {"ok": false, "reason": "talent %s is not in the %s tree" % [id, race]}
	var rank: int = rank_of(s, id)
	if rank <= 0:
		return {"ok": false, "reason": "not owned"}
	for other: Dictionary in tree(race):
		if rank_of(s, other["id"]) <= 0:
			continue
		for need: Dictionary in other["requires"]:
			if need["id"] == id and rank - 1 < int(need["rank"]):
				return {"ok": false, "reason": "%s depends on it" % other["name"]}
	return {"ok": true, "reason": ""}


## Refund one rank, returning its full cost.
static func refund(s: Dictionary, id: String) -> Dictionary:
	var chk: Dictionary = can_refund(s, id)
	if not chk["ok"]:
		return chk
	var t: Dictionary = def(s["race"], id)
	var rank: int = rank_of(s, id)
	s["essence"] = int(s["essence"]) + cost_of(t, rank - 1)
	if rank - 1 == 0:
		(s["talents"] as Dictionary).erase(id)
	else:
		s["talents"][id] = rank - 1
	return chk


static func refund_all(s: Dictionary) -> int:
	var total: int = 0
	for id: String in (s["talents"] as Dictionary).keys():
		var t: Dictionary = def(s["race"], id)
		if t.is_empty():
			continue
		for i: int in rank_of(s, id):
			total += cost_of(t, i)
	s["essence"] = int(s["essence"]) + total
	s["talents"] = {}
	return total


## Modifiers granted by owned talents of exactly this race (foreign ids are ignored).
static func modifiers(s: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in (s["talents"] as Dictionary).keys():
		var t: Dictionary = def(s["race"], id)
		var rank: int = rank_of(s, id)
		if t.is_empty() or rank <= 0:
			continue
		for e: Dictionary in t["effects"]:
			if e["kind"] == "mod":
				var m: Dictionary = {"race": s["race"], "stat": e["stat"], "op": e["op"], "value": float(e["perRank"]) * float(mini(rank, max_rank(t))), "source": "talent:%s" % id}
				if e.has("unitType") and e["unitType"] != null:
					m["unitType"] = e["unitType"]
				out.append(m)
	return out


## { nodeTypes: Array[String], unitTypes: Array[String] }
static func unlocks(s: Dictionary) -> Dictionary:
	var nodes: Array[String] = []
	var units: Array[String] = []
	for id: String in (s["talents"] as Dictionary).keys():
		var t: Dictionary = def(s["race"], id)
		if t.is_empty() or rank_of(s, id) <= 0:
			continue
		for e: Dictionary in t["effects"]:
			if e["kind"] == "unlockNode":
				for n: Variant in e["nodeTypes"]:
					if not nodes.has(String(n)):
						nodes.append(String(n))
			if e["kind"] == "unlockUnit" and not units.has(String(e["unitType"])):
				units.append(String(e["unitType"]))
	return {"nodeTypes": nodes, "unitTypes": units}


## Structural checks of the data (prerequisites inside the same race, possible ranks).
static func validate_trees() -> Array[String]:
	var problems: Array[String] = []
	for race: String in DB.RACES:
		var ids: Dictionary = {}
		for t: Dictionary in tree(race):
			ids[t["id"]] = t
		for t: Dictionary in tree(race):
			if t["race"] != race:
				problems.append("%s race mismatch" % t["id"])
			for r: Dictionary in t["requires"]:
				if not ids.has(r["id"]):
					problems.append("%s requires foreign/unknown %s" % [t["id"], r["id"]])
				elif int(r["rank"]) > max_rank(ids[r["id"]]):
					problems.append("%s requires impossible rank" % t["id"])
	return problems
