class_name NodeRegistry
extends RefCounted
## Gambit node-type catalogs (data/unit_nodes.json, data/tower_nodes.json) plus the pure
## condition semantics for each condition type. Port kinds: "bool" (conditions/logic) and
## "action" (actions/selectors). Wires always run OUTPUT -> INPUT between ports of one kind.

const UNIT := "unit"
const TOWER := "tower"

static var _regs: Dictionary = {}


static func registry(domain: String) -> Dictionary:
	var d: String = TOWER if domain == TOWER else UNIT
	if _regs.has(d):
		return _regs[d]
	var data: Dictionary = DB.load_json("tower_nodes" if d == TOWER else "unit_nodes")
	var reg: Dictionary = {}
	for n: Dictionary in data["nodes"]:
		reg[n["type"]] = n
	_regs[d] = reg
	return reg


static func graph_domain(g: Dictionary) -> String:
	return TOWER if String(g.get("domain", UNIT)) == TOWER else UNIT


static func graph_registry(g: Dictionary) -> Dictionary:
	return registry(graph_domain(g))


static func clamp_int(v: Variant, min_v: int, max_v: int, dflt: int) -> int:
	var n: int = dflt
	if (v is float or v is int) and is_finite(float(v)):
		n = Util.js_round(float(v))
	return clampi(n, min_v, max_v)


static func input_ports(n: Dictionary, reg: Dictionary) -> Array:
	var def: Dictionary = reg.get(n["type"], {})
	if def.is_empty():
		return []
	var inputs: Dictionary = def["inputs"]
	if inputs.has("dynamic"):
		var ports: Array = [{"id": "when", "kind": "bool", "label": "when", "optional": true}]
		var slots: int = clamp_int((n.get("params", {}) as Dictionary).get("slots"), 1, 8, 3)
		for i: int in slots:
			ports.append({"id": "b%d" % (i + 1), "kind": "action", "label": "#%d" % (i + 1), "optional": true})
		return ports
	return inputs["list"]


static func output_ports(n: Dictionary, reg: Dictionary) -> Array:
	var def: Dictionary = reg.get(n["type"], {})
	return def.get("outputs", [])


static func default_params(reg: Dictionary, type: String) -> Dictionary:
	var p: Dictionary = {}
	if reg.has(type):
		for pd: Dictionary in reg[type]["params"]:
			p[pd["key"]] = pd["default"]
	return p


## Node types usable without unlocks (towers: everything).
static func base_types(domain: String) -> Array[String]:
	var out: Array[String] = []
	for def: Dictionary in registry(domain).values():
		if not bool(def["locked"]) or domain == TOWER:
			out.append(String(def["type"]))
	return out


static func locked_types() -> Array[String]:
	var out: Array[String] = []
	for def: Dictionary in registry(UNIT).values():
		if bool(def["locked"]):
			out.append(String(def["type"]))
	return out


static func all_types(domain: String) -> Array[String]:
	var out: Array[String] = []
	for k: String in registry(domain).keys():
		out.append(k)
	return out


static func label(domain: String, type: String) -> String:
	return String(registry(domain).get(type, {}).get("label", type))


static func is_condition(domain: String, type: String) -> bool:
	return String(registry(domain).get(type, {}).get("category", "")) == "condition"


## Evaluate a condition node against a context (GambitContext or TowerGambitContext).
static func eval_condition(domain: String, type: String, ctx: Object, p: Dictionary) -> bool:
	if domain == TOWER:
		return _eval_tower(type, ctx as TowerGambitContext, p)
	return _eval_unit(type, ctx as GambitContext, p)


static func _n(p: Dictionary, k: String) -> float:
	return float(p.get(k, 0))


static func _eval_unit(type: String, c: GambitContext, p: Dictionary) -> bool:
	match type:
		"always": return true
		"selfHpBelow": return c.self_hp_pct() < _n(p, "pct")
		"selfHpAbove": return c.self_hp_pct() > _n(p, "pct")
		"towerInRange": return c.towers_in_range(_n(p, "range"), String(p["tower"])) > 0
		"towersAtLeast": return float(c.towers_in_range(_n(p, "range"), String(p["tower"]))) >= _n(p, "n")
		"allyHpBelow": return c.lowest_ally_hp_pct(_n(p, "range")) < _n(p, "pct")
		"alliesAtLeast": return float(c.allies_in_range(_n(p, "range"))) >= _n(p, "n")
		"lastHitBy": return c.last_damage_type() == String(p["dmg"])
		"nearExit": return c.distance_to_exit() <= _n(p, "range")
		"shieldUp": return c.shield_active()
		"chance": return c.random() * 100.0 < _n(p, "pct")
	return false


static func _eval_tower(type: String, c: TowerGambitContext, p: Dictionary) -> bool:
	match type:
		"always": return true
		"enemiesAtLeast": return float(c.enemies_in_range()) >= _n(p, "n")
		"towerHpBelow": return c.hp_pct() < _n(p, "pct")
		"healerInRange": return c.count_in_range("healer") > 0
		"shieldedInRange": return c.count_in_range("shielded") > 0
		"clusterAtLeast": return float(c.cluster_size(_n(p, "range"))) >= _n(p, "n")
		"attackerRaceIs": return c.attacker_race() == String(p["race"])
		"leakImminent": return c.leader_distance_to_exit() <= _n(p, "range")
		"unitTypeInRange": return c.count_in_range(String(p["unit"])) > 0
		"chance": return c.random() * 100.0 < _n(p, "pct")
	return false
