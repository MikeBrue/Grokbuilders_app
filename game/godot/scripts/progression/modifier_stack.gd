class_name ModifierStack
extends RefCounted
## Stat/modifier system bound to exactly ONE race. Adding a foreign-race modifier is refused,
## and resolving stats for a foreign-race unit is refused: this enforces the per-race silo
## at the sim boundary. (GDScript has no exceptions, so violations return false/{} and are
## recorded in `violations`.)
## A modifier: { race, stat, op: "add"|"mul", value, unitType?: String, source }

var race: String
var mods: Array[Dictionary] = []
var violations: Array[String] = []


func _init(r: String) -> void:
	race = r


func add(m: Dictionary) -> bool:
	if String(m.get("race", "")) != race:
		violations.append("modifier \"%s\" belongs to %s, stack is %s" % [m.get("source", "?"), m.get("race", "?"), race])
		return false
	mods.append(m)
	return true


func add_all(ms: Array) -> bool:
	var ok: bool = true
	for m: Dictionary in ms:
		ok = add(m) and ok
	return ok


## (base + Σadd) × (1 + Σmul)
func resolve(stat: String, base: float, unit_type: String = "") -> float:
	var a: float = 0.0
	var mu: float = 0.0
	for m: Dictionary in mods:
		if m["stat"] != stat:
			continue
		var ut: String = String(m.get("unitType", ""))
		if ut != "" and ut != unit_type:
			continue
		if m["op"] == "add":
			a += float(m["value"])
		else:
			mu += float(m["value"])
	return (base + a) * (1.0 + mu)


## Effective unit stats. Returns {} (and records a violation) for a foreign-race unit.
func resolve_unit_stats(unit_id: String) -> Dictionary:
	var def: Dictionary = DB.unit(unit_id)
	if def.is_empty() or String(def["race"]) != race:
		violations.append("%s (%s) cannot use %s modifiers" % [unit_id, def.get("race", "?"), race])
		return {}
	var all: float = resolve("resistAll", 0.0, unit_id)
	var res: Dictionary = def.get("resist", {})
	return {
		"maxHp": resolve("maxHp", float(def["hp"]), unit_id),
		"regen": resolve("hpRegen", float(def["regen"]), unit_id),
		"speed": resolve("speed", float(def["speed"]), unit_id),
		"damage": resolve("damage", float(def["damage"]), unit_id),
		"attackCd": float(def["attackCd"]) / maxf(0.1, resolve("attackRate", 1.0, unit_id)),
		"deathSplitChance": resolve("deathSplitChance", 0.0, unit_id),
		"adaptSpeed": resolve("adaptSpeed", 1.0, unit_id),
		"adaptCap": resolve("adaptCap", 0.5, unit_id),
		"shieldStrength": resolve("shieldStrength", 40.0, unit_id),
		"empDuration": resolve("empDuration", 2.0, unit_id),
		"healPower": resolve("healPower", 25.0, unit_id),
		"cooldownRate": resolve("cooldownRate", 1.0, unit_id),
		"resist": {
			"kinetic": resolve("resistKinetic", float(res.get("kinetic", 0.0)), unit_id) + all,
			"thermal": resolve("resistThermal", float(res.get("thermal", 0.0)), unit_id) + all,
			"energy": resolve("resistEnergy", float(res.get("energy", 0.0)), unit_id) + all,
			"cold": resolve("resistCold", float(res.get("cold", 0.0)), unit_id) + all,
		},
	}
