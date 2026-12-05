class_name DB
extends RefCounted
## Read-only game data loaded from res://data/*.json (units, towers, talents, node catalogs,
## default graphs, boons, maps, tuning). Nothing gameplay-relevant is hardcoded elsewhere.

const RACES: Array[String] = ["biological", "adaptable", "technological"]
const DAMAGE_TYPES: Array[String] = ["kinetic", "thermal", "energy", "cold"]

static var _cache: Dictionary = {}


static func load_json(name: String) -> Dictionary:
	if _cache.has(name):
		return _cache[name]
	var path: String = "res://data/%s.json" % name
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("DB: cannot open %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		push_error("DB: %s is not a JSON object" % path)
		return {}
	_cache[name] = parsed
	return parsed


# ---------------------------------------------------------------- units & races
static func units() -> Dictionary:
	return load_json("units")["units"]


static func unit(id: String) -> Dictionary:
	return units().get(id, {})


static func has_unit(id: String) -> bool:
	return units().has(id)


static func race_info(race: String) -> Dictionary:
	return load_json("units")["races"].get(race, {})


static func ability_cd(ability: String) -> float:
	return float(load_json("units")["abilities"][ability]["cd"])


static func units_of_race(race: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in units().keys():
		if units()[id]["race"] == race:
			out.append(id)
	return out


static func unit_abilities(id: String) -> Array:
	return unit(id).get("abilities", [])


# ---------------------------------------------------------------- towers
static func towers_data() -> Dictionary:
	return load_json("towers")


static func tower_types() -> Array[String]:
	var out: Array[String] = []
	for t: Variant in towers_data()["order"]:
		out.append(String(t))
	return out


static func tower(type: String) -> Dictionary:
	return towers_data()["towers"].get(type, {})


static func has_tower(type: String) -> bool:
	return towers_data()["towers"].has(type)


static func max_tier() -> int:
	return int(towers_data()["maxTier"])


static func tower_scale(level: int) -> float:
	return 1.0 + float(towers_data()["tierScale"]) * float(level - 1)


## Effective stats of an archetype at a tier, with its upgrade path applied from tier 2.
static func tower_stats(type: String, level: int, path: String = "") -> Dictionary:
	var d: Dictionary = tower(type)
	var sc: float = tower_scale(level)
	var s: Dictionary = {
		"damageType": d["damageType"], "damage": float(d["damage"]) * sc, "range": float(d["range"]), "cd": float(d["cd"]),
		"hp": float(d["hp"]) * sc, "splash": float(d["splash"]), "chain": float(d["chain"]), "slow": float(d["slow"]),
		"shieldMult": float(d["shieldMult"]),
	}
	if path != "" and level >= 2:
		for op: Dictionary in d["paths"][path]["ops"]:
			var k: String = op["stat"]
			var v: float = float(op["value"])
			match String(op["op"]):
				"mul": s[k] = float(s[k]) * v
				"add": s[k] = float(s[k]) + v
				"set": s[k] = v
	return s


## Cost to buy a tower up to `level` (base, +80% for tier 2, +120% for tier 3).
static func tower_cost(type: String, level: int) -> int:
	var c: int = int(tower(type)["cost"])
	var total: int = c
	if level >= 2:
		total += Util.js_round(c * float(towers_data()["costTier2"]))
	if level >= 3:
		total += Util.js_round(c * float(towers_data()["costTier3"]))
	return total


# ---------------------------------------------------------------- misc tables
static func sim_cfg() -> Dictionary:
	return load_json("sim")


static func maps() -> Dictionary:
	return load_json("maps")


static func map_path(template: int) -> Array:
	return maps()["paths"][template]


static func map_count() -> int:
	return (maps()["paths"] as Array).size()


static func opposition() -> Dictionary:
	return load_json("opposition")


static func talent_trees() -> Dictionary:
	return load_json("talents")["trees"]


static func stat_label(stat: String) -> String:
	return String(load_json("talents")["statLabels"].get(stat, stat))


static func base_gambit_slots() -> int:
	return int(load_json("talents")["baseGambitSlots"])


static func currency_name(race: String) -> String:
	return String(race_info(race).get("currency", "Essence"))


static func boons() -> Dictionary:
	return load_json("boons")


static func color(hex: String) -> Color:
	return Color.html(hex)
