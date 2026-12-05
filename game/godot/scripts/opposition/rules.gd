class_name Rules
extends RefCounted
## Attacker-side loadout resolution for opposition play (skirmish, challenges, verification).
##  - normalized (default, fair): no talent/boon stats, every unit gambit node, 6 action slots, all race units.
##  - talents: the swarm's recorded talent snapshot + boons + run unlocks apply (siloed by race).
## rules: { talents: bool }

const NORMALIZED: Dictionary = {"talents": false}


static func normalized_slots() -> int:
	return int(DB.opposition()["normalizedSlots"])


## snap: { talents, boons, unlockedNodes, unlockedUnits } (a SwarmLoadout works).
static func resolve_attacker(race: String, rules: Dictionary, snap: Dictionary = {}) -> Loadout:
	var lo := Loadout.new(race)
	if not bool(rules.get("talents", false)):
		for t: String in NodeRegistry.all_types("unit"):
			lo.allowed_node_types[t] = true
		lo.unit_types = DB.units_of_race(race)
		lo.max_actions = normalized_slots()
		return lo
	var ts: Dictionary = {"race": race, "essence": 0, "talents": snap.get("talents", {})}
	lo.modifiers.add_all(Talents.modifiers(ts))
	for b: Dictionary in snap.get("boons", []):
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
	for t: Variant in snap.get("unlockedNodes", []):
		lo.allowed_node_types[String(t)] = true
	for id: String in DB.units_of_race(race):
		if bool(DB.unit(id)["starter"]) or (tu["unitTypes"] as Array).has(id) or (snap.get("unlockedUnits", []) as Array).has(id):
			lo.unit_types.append(id)
	lo.max_actions = Util.js_round(lo.modifiers.resolve("gambitSlots", float(DB.base_gambit_slots())))
	lo.budget_bonus = 0  # opposition budgets are fixed by the challenge tier
	return lo
