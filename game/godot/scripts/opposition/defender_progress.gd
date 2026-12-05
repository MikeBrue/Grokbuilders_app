class_name DefenderProgress
extends RefCounted
## Defender Mode progression: its own XP/rank track, siloed from all three race talent trees.
## Rank gates tower archetypes and the max tier. State: { unlocked, unlockedBy?, xp, verifiedIds }


static func fresh() -> Dictionary:
	return {"unlocked": false, "xp": 0, "verifiedIds": []}


static func ranks() -> Array:
	return DB.opposition()["ranks"]


static func rank_of(p: Dictionary) -> Dictionary:
	var best: Dictionary = ranks()[0]
	for r: Dictionary in ranks():
		if int(p.get("xp", 0)) >= int(r["xp"]):
			best = r
	return best


## { archetypes: Dictionary(set), maxTier: int }
static func unlocks(p: Dictionary) -> Dictionary:
	var rk: int = int(rank_of(p)["rank"])
	var arch: Dictionary = {}
	var max_tier: int = 1
	for r: Dictionary in ranks():
		if int(r["rank"]) <= rk:
			for a: Variant in r["archetypes"]:
				arch[String(a)] = true
			max_tier = maxi(max_tier, int(r["maxTier"]))
	return {"archetypes": arch, "maxTier": max_tier}


static func next_rank(p: Dictionary) -> Dictionary:
	for r: Dictionary in ranks():
		if int(r["xp"]) > int(p.get("xp", 0)):
			return r
	return {}


## XP for a successful verification (paid once per defense id).
static func award_verification(p: Dictionary, defense_id: String, swarms_held: int) -> int:
	if (p["verifiedIds"] as Array).has(defense_id):
		return 0
	var xp: int = 20 + 5 * swarms_held
	p["xp"] = int(p["xp"]) + xp
	(p["verifiedIds"] as Array).append(defense_id)
	return xp


## Defender Mode unlocks after beating the swarm campaign (any race's boss).
static func unlock(p: Dictionary, by: String) -> bool:
	if bool(p.get("unlocked", false)):
		return false
	p["unlocked"] = true
	p["unlockedBy"] = by
	return true
