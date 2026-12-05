class_name Battle
extends RefCounted
## Autonomous, deterministic battle simulation (no rendering, no nodes). Fixed timestep,
## seeded RNG; once launched units act solely on their compiled gambit graphs and towers on
## their archetype's tower graph. Rendering reads this state (see ui/widgets/battle_renderer.gd).

class SimUnit:
	extends RefCounted
	var id: int
	var type: String
	var def: Dictionary
	var stats: Dictionary
	var s: float = 0.0
	var lane: float = 0.0
	var x: float = 0.0
	var y: float = 0.0
	var hp: float = 0.0
	var shield: float = 0.0
	var shield_t: float = 0.0
	var slow_t: float = 0.0
	var slow_f: float = -1.0  # -1 = none
	var sprint_t: float = 0.0
	var resist_bonus: Dictionary = {"kinetic": 0.0, "thermal": 0.0, "energy": 0.0, "cold": 0.0}
	var adapt_target: String = ""
	var last_damage: String = ""
	var cds: Dictionary = {}
	var attack_t: float = 0.0
	var gen: int = 0
	var alive: bool = true
	var last_eval: Dictionary = {}
	var last_action: String = "spawn"
	var flash: float = 0.0

	func has_ability(a: String) -> bool:
		return (def["abilities"] as Array).has(a)


class SimTower:
	extends RefCounted
	var id: int
	var type: String
	var def: Dictionary
	var stats: Dictionary
	var level: int
	var path: String = ""
	var x: float
	var y: float
	var hp: float
	var max_hp: float
	var cd: float
	var stun_t: float = 0.0
	var alive: bool = true
	var flash: float = 0.0
	var over_t: float = 0.0
	var ability_cd: float = 0.0
	var last_eval: Dictionary = {}
	var last_action: String = "idle"
	var last_target: int = -1

	func has_overcharge() -> bool:
		return (def["abilities"] as Array).has("overcharge")


class UnitCtx:
	extends GambitContext
	var b: Battle
	var u: SimUnit

	func _init(battle: Battle, unit: SimUnit) -> void:
		b = battle
		u = unit

	func self_hp_pct() -> float:
		return (100.0 * u.hp) / float(u.stats["maxHp"])

	func allies_in_range(r: float) -> int:
		return b.allies_near(u, r).size()

	func lowest_ally_hp_pct(r: float) -> float:
		var m: float = 100.0
		for o: SimUnit in b.allies_near(u, r):
			m = minf(m, (100.0 * o.hp) / float(o.stats["maxHp"]))
		return m

	func towers_in_range(r: float, tower_type: String) -> int:
		return b.towers_near(u.x, u.y, r, tower_type).size()

	func last_damage_type() -> String:
		return u.last_damage

	func ability_ready(a: String) -> bool:
		return b.ready(u, a)

	func shield_active() -> bool:
		return u.shield > 0.0

	func distance_to_exit() -> float:
		return b.path_len - u.s

	func random() -> float:
		return b.rng.next()

	func can_do(d: Dictionary) -> bool:
		return b.can_do(u, d)


class TowerCtx:
	extends TowerGambitContext
	var b: Battle
	var t: SimTower
	var in_range: Array

	func _init(battle: Battle, tower: SimTower, units_in_range: Array) -> void:
		b = battle
		t = tower
		in_range = units_in_range

	func enemies_in_range() -> int:
		return in_range.size()

	func hp_pct() -> float:
		return (100.0 * t.hp) / t.max_hp

	func count_in_range(f: String) -> int:
		var n: int = 0
		for u: SimUnit in in_range:
			if b.matches(u, f):
				n += 1
		return n

	func cluster_size(r: float) -> int:
		var m: int = 0
		for u: SimUnit in in_range:
			m = maxi(m, b.cluster_of(u, r))
		return m

	func attacker_race() -> String:
		return b.race

	func leader_distance_to_exit() -> float:
		if in_range.is_empty():
			return INF
		var mx: float = -INF
		for u: SimUnit in in_range:
			mx = maxf(mx, u.s)
		return b.path_len - mx

	func ability_ready() -> bool:
		return t.has_overcharge() and t.ability_cd <= 0.0

	func random() -> float:
		return b.rng.next()

	func can_do(d: Dictionary) -> bool:
		match String(d["action"]):
			"holdFire":
				return true
			"overcharge":
				return t.has_overcharge() and t.ability_cd <= 0.0 and not in_range.is_empty()
			"targetHealer":
				for u: SimUnit in in_range:
					if b.matches(u, "healer"):
						return true
				return false
			"targetShielded":
				for u: SimUnit in in_range:
					if u.shield > 0.0:
						return true
				return false
			"targetUnitType":
				for u: SimUnit in in_range:
					if u.type == String(d["params"].get("unit", "")):
						return true
				return false
		return not in_range.is_empty()


# ------------------------------------------------------------------ state
var dt: float
var spawn_gap: float
var max_units: int
var time_limit: float

var race: String
var level: Dictionary
var path: Array
var modifiers: ModifierStack
var rng: GRng
var path_len: float

var units: Array[SimUnit] = []
var towers: Array[SimTower] = []
var fx: Array[Dictionary] = []  # { kind, fx, fy, tx, ty, color: Color, t, max_t }
var time: float = 0.0
var breached: int = 0
var killed: int = 0
var towers_destroyed: int = 0
var spawned: int = 0
var done: bool = false
var result: Dictionary = {}
var warnings: Array[String] = []

var _queue: Array[String] = []
var _spawn_t: float = 0.0
var _next_id: int = 1
var _brains: Dictionary = {}
var _tower_brains: Dictionary = {}
var _death_spawn: String = ""
var _graphs: Dictionary = {}
var _allowed: Variant = null
var _max_actions: int = -1


## cfg: { race, level, roster: Array[String], graphs: {unitType: graph}, modifiers: ModifierStack,
##        allowedNodeTypes?: Dictionary(set), maxActions?: int, seed?: int }
func _init(cfg: Dictionary) -> void:
	var sc: Dictionary = DB.sim_cfg()
	dt = float(sc["dt"])
	spawn_gap = float(sc["spawnGap"])
	max_units = int(sc["maxUnits"])
	time_limit = float(sc["timeLimit"])
	race = cfg["race"]
	level = cfg["level"]
	modifiers = cfg["modifiers"]
	if modifiers.race != race:
		warnings.append("modifier stack race does not match battle race; using an empty %s stack" % race)
		modifiers = ModifierStack.new(race)
	rng = GRng.new(int(cfg.get("seed", level["seed"])))
	path = level["path"]
	path_len = Levels.path_length(path)
	_death_spawn = String(DB.race_info(race).get("deathSpawn", ""))
	_graphs = cfg.get("graphs", {}) if cfg.get("graphs") is Dictionary else {}
	_allowed = cfg.get("allowedNodeTypes")
	_max_actions = int(cfg.get("maxActions", -1))
	for ut: Variant in cfg["roster"]:
		var u_type: String = String(ut)
		var def: Dictionary = DB.unit(u_type)
		if def.is_empty() or def["race"] != race:
			warnings.append("unit %s is not a %s unit (dropped)" % [u_type, race])
			continue
		_queue.append(u_type)
		_ensure_brain(u_type)
	var tower_allowed: Dictionary = {}
	for t: String in NodeRegistry.base_types("tower"):
		tower_allowed[t] = true
	var tgraphs: Dictionary = level.get("towerGraphs", {}) if level.get("towerGraphs") is Dictionary else {}
	for tp: Dictionary in level["towers"]:
		var type: String = tp["type"]
		var lv: int = int(tp["level"])
		var pth: String = String(tp.get("path", ""))
		var st: Dictionary = DB.tower_stats(type, lv, pth)
		var tw := SimTower.new()
		tw.id = _next_id
		_next_id += 1
		tw.type = type
		tw.def = DB.tower(type)
		tw.stats = st
		tw.level = lv
		tw.path = pth
		tw.x = float(tp["x"])
		tw.y = float(tp["y"])
		tw.hp = float(st["hp"])
		tw.max_hp = float(st["hp"])
		tw.cd = 0.5 + rng.next()
		towers.append(tw)
		if not _tower_brains.has(type):
			var g: Dictionary = tgraphs.get(type, {}) if tgraphs.get(type) is Dictionary else {}
			if g.is_empty():
				g = GambitDefaults.default_tower_graph(type)
			var c: CompiledGambit = CompiledGambit.compile(g, {"abilities": tw.def["abilities"], "allowedTypes": tower_allowed})
			if not c.ok:
				warnings.append("%s: invalid tower graph, using default (%s)" % [tw.def["name"], c.error_text()])
				c = CompiledGambit.compile(GambitDefaults.default_tower_graph(type), {"abilities": tw.def["abilities"]})
			_tower_brains[type] = c


## Compile (once) the brain for a unit type. Also covers death-spawned types that were not in the
## roster (the web version would crash there; see README "parity").
func _ensure_brain(u_type: String) -> CompiledGambit:
	if _brains.has(u_type):
		return _brains[u_type]
	var def: Dictionary = DB.unit(u_type)
	var g: Dictionary = _graphs.get(u_type, {}) if _graphs.get(u_type) is Dictionary else {}
	if g.is_empty():
		g = GambitDefaults.default_graph(u_type)
	var opts: Dictionary = {"abilities": def["abilities"]}
	if _allowed is Dictionary:
		opts["allowedTypes"] = _allowed
	if _max_actions >= 0:
		opts["maxActions"] = _max_actions
	var c: CompiledGambit = CompiledGambit.compile(g, opts)
	if not c.ok:
		warnings.append("%s: invalid gambit graph, using default (%s)" % [def["name"], c.error_text()])
		c = CompiledGambit.compile(GambitDefaults.default_graph(u_type), {"abilities": def["abilities"]})
	_brains[u_type] = c
	return c


func queued() -> int:
	return _queue.size()


func brain(unit_type: String) -> CompiledGambit:
	return _brains.get(unit_type)


func tower_brain(type: String) -> CompiledGambit:
	return _tower_brains.get(type)


func _alive_count() -> int:
	var n: int = 0
	for u: SimUnit in units:
		if u.alive:
			n += 1
	return n


func _spawn(ut: String, s: float = 0.0, hp_frac: float = 1.0, gen: int = 0) -> SimUnit:
	if _alive_count() >= max_units:
		return null
	var st: Dictionary = modifiers.resolve_unit_stats(ut)
	var u := SimUnit.new()
	u.id = _next_id
	_next_id += 1
	u.type = ut
	u.def = DB.unit(ut)
	u.stats = st
	u.s = s
	u.lane = (rng.next() - 0.5) * 16.0
	var p: Dictionary = Levels.point_at(path, s)
	u.x = p["x"]
	u.y = p["y"]
	u.hp = float(st["maxHp"]) * hp_frac
	u.gen = gen
	units.append(u)
	spawned += 1
	return u


func resist(u: SimUnit, d: String) -> float:
	return maxf(-1.0, minf(0.85, float(u.stats["resist"][d]) + float(u.resist_bonus[d])))


func damage_unit(u: SimUnit, amount: float, type: String, shield_mult: float = 1.0) -> void:
	var dmg: float = amount * (1.0 - resist(u, type))
	if u.shield > 0.0:
		var eff: float = dmg * shield_mult
		var a: float = minf(u.shield, eff)
		u.shield -= a
		dmg = (eff - a) / shield_mult
	u.hp -= dmg
	u.last_damage = type
	u.flash = 0.12


func allies_near(u: SimUnit, r: float) -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for o: SimUnit in units:
		if o.alive and o != u and Util.dist(o.x, o.y, u.x, u.y) <= r:
			out.append(o)
	return out


func towers_near(px: float, py: float, r: float, type: String = "any") -> Array[SimTower]:
	var out: Array[SimTower] = []
	for t: SimTower in towers:
		if t.alive and (type == "any" or t.type == type) and Util.dist(t.x, t.y, px, py) <= r:
			out.append(t)
	return out


func _pick_tower(u: SimUnit, target: String) -> SimTower:
	var filt: String = target if DB.has_tower(target) else "any"
	var c: Array[SimTower] = towers_near(u.x, u.y, float(u.def["range"]) + 14.0, filt)
	if c.is_empty():
		return null
	var best: SimTower = c[0]
	for i: int in range(1, c.size()):
		var b: SimTower = c[i]
		if target == "weakest":
			if b.hp < best.hp:
				best = b
		elif target == "strongest":
			if b.hp > best.hp:
				best = b
		elif Util.dist(b.x, b.y, u.x, u.y) < Util.dist(best.x, best.y, u.x, u.y):
			best = b
	return best


func ready(u: SimUnit, a: String) -> bool:
	return u.has_ability(a) and float(u.cds.get(a, 0.0)) <= 0.0


func _use(u: SimUnit, a: String) -> void:
	u.cds[a] = DB.ability_cd(a) / float(u.stats["cooldownRate"])


func cluster_of(u: SimUnit, r: float) -> int:
	var n: int = 0
	for o: SimUnit in units:
		if o.alive and o != u and Util.dist(o.x, o.y, u.x, u.y) <= r:
			n += 1
	return n


func matches(u: SimUnit, f: String) -> bool:
	if f == "healer":
		return u.has_ability("heal")
	if f == "shielded":
		return u.shield > 0.0
	return u.type == f


func can_do(u: SimUnit, d: Dictionary) -> bool:
	var max_hp: float = float(u.stats["maxHp"])
	match String(d["action"]):
		"advance":
			return u.s < path_len
		"retreat":
			return u.s > 0.0
		"hold":
			return true
		"attack":
			return u.has_ability("attack") and _pick_tower(u, String(d["params"].get("target", "nearest"))) != null
		"heal":
			if not ready(u, "heal"):
				return false
			for o: SimUnit in allies_near(u, 75.0):
				if o.hp < float(o.stats["maxHp"]) * 0.9:
					return true
			return false
		"split":
			return ready(u, "split") and u.gen < 2 and u.hp >= max_hp * 0.4
		"shield":
			return ready(u, "shield")
		"emp":
			if not ready(u, "emp"):
				return false
			for t: SimTower in towers_near(u.x, u.y, 95.0):
				if t.stun_t <= 0.0:
					return true
			return false
		"adapt":
			return ready(u, "adapt") and u.last_damage != "" and u.adapt_target != u.last_damage
		"sprint":
			return ready(u, "sprint") and u.sprint_t <= 0.0 and u.hp > max_hp * 0.25
	return false


func _fx(kind: String, fx_: float, fy: float, tx: float, ty: float, color: Color, t: float) -> void:
	fx.append({"kind": kind, "fx": fx_, "fy": fy, "tx": tx, "ty": ty, "color": color, "t": t, "max_t": t})


func _act(u: SimUnit, d: Variant) -> void:
	var action: String = "advance" if d == null else String((d as Dictionary)["action"])
	u.last_action = action
	var move: int = 1  # 1 fwd, -1 back, 0 none
	var ucol: Color = Color.html(String(u.def["color"]))
	match action:
		"attack":
			move = 0
			var t: SimTower = _pick_tower(u, String((d as Dictionary)["params"].get("target", "nearest")))
			if t != null and u.attack_t <= 0.0:
				t.hp -= float(u.stats["damage"])
				t.flash = 0.1
				u.attack_t = float(u.stats["attackCd"])
				_fx("shot", u.x, u.y, t.x, t.y, ucol, 0.12)
				if t.hp <= 0.0 and t.alive:
					t.alive = false
					towers_destroyed += 1
					_fx("tdeath", t.x, t.y, t.x, t.y, Color.html(String(t.def["color"])), 0.6)
		"hold":
			move = 0
		"retreat":
			move = -1
		"heal":
			var tgt: SimUnit = null
			for o: SimUnit in allies_near(u, 75.0):
				if tgt == null or o.hp / float(o.stats["maxHp"]) < tgt.hp / float(tgt.stats["maxHp"]):
					tgt = o
			if tgt != null:
				tgt.hp = minf(float(tgt.stats["maxHp"]), tgt.hp + float(u.stats["healPower"]))
				_fx("heal", u.x, u.y, tgt.x, tgt.y, Color("#69f0ae"), 0.3)
			_use(u, "heal")
		"split":
			var half: float = u.hp / 2.0
			u.hp = half
			u.gen += 1
			_use(u, "split")
			var c: SimUnit = _spawn(u.type, maxf(0.0, u.s - 10.0), half / float(u.stats["maxHp"]), u.gen)
			if c != null:
				c.cds["split"] = u.cds["split"]
				c.resist_bonus = u.resist_bonus.duplicate()
				c.adapt_target = u.adapt_target
			_fx("split", u.x, u.y, u.x, u.y, ucol, 0.4)
		"shield":
			var group: Array[SimUnit] = [u]
			group.append_array(allies_near(u, 75.0))
			for o: SimUnit in group:
				o.shield = maxf(o.shield, float(u.stats["shieldStrength"]))
				o.shield_t = 5.0
			_use(u, "shield")
			_fx("shield", u.x, u.y, u.x, u.y, Color("#40c4ff"), 0.5)
		"emp":
			for t: SimTower in towers_near(u.x, u.y, 95.0):
				t.stun_t = maxf(t.stun_t, float(u.stats["empDuration"]))
			_use(u, "emp")
			_fx("emp", u.x, u.y, u.x, u.y, Color("#b388ff"), 0.5)
		"adapt":
			u.adapt_target = u.last_damage
			_use(u, "adapt")
		"sprint":
			u.sprint_t = 2.0
			u.hp -= float(u.stats["maxHp"]) * 0.08
			_use(u, "sprint")
	var speed: float = float(u.stats["speed"]) * ((u.slow_f if u.slow_f >= 0.0 else 0.5) if u.slow_t > 0.0 else 1.0) * (1.8 if u.sprint_t > 0.0 else 1.0)
	if move == 1:
		u.s += speed * dt
	elif move == -1:
		u.s = maxf(0.0, u.s - speed * 0.7 * dt)


func _pick_unit(c: Array, mode: String, unit_type: String) -> SimUnit:
	match mode:
		"targetLast":
			return _by(c, func(u: SimUnit) -> float: return -u.s)
		"targetLowestHp":
			return _by(c, func(u: SimUnit) -> float: return -u.hp)
		"targetHighestHp":
			return _by(c, func(u: SimUnit) -> float: return u.hp)
		"targetHealer":
			return _first_of(c.filter(func(u: SimUnit) -> bool: return matches(u, "healer")), c)
		"targetShielded":
			return _first_of(c.filter(func(u: SimUnit) -> bool: return u.shield > 0.0), c)
		"targetUnitType":
			return _first_of(c.filter(func(u: SimUnit) -> bool: return u.type == unit_type), c)
		"targetCluster":
			return _by(c, func(u: SimUnit) -> float: return float(cluster_of(u, 50.0)) * 1000.0 + u.s)
	return _first(c)


func _by(c: Array, f: Callable) -> SimUnit:
	var best: SimUnit = c[0]
	var bv: float = f.call(best)
	for i: int in range(1, c.size()):
		var v: float = f.call(c[i])
		if v > bv:
			best = c[i]
			bv = v
	return best


func _first(xs: Array) -> SimUnit:
	var best: SimUnit = xs[0]
	for i: int in range(1, xs.size()):
		if (xs[i] as SimUnit).s > best.s:
			best = xs[i]
	return best


func _first_of(xs: Array, fallback: Array) -> SimUnit:
	return _first(xs) if not xs.is_empty() else _first(fallback)


func step() -> void:
	if done:
		return
	time += dt
	_spawn_t -= dt
	if not _queue.is_empty() and _spawn_t <= 0.0:
		_spawn(_queue.pop_front())
		_spawn_t = spawn_gap
	# units (iterate a snapshot: splits append new units that act from the next tick... like JS for-of, they DO act this tick)
	var i: int = 0
	while i < units.size():
		var u: SimUnit = units[i]
		i += 1
		if not u.alive:
			continue
		for k: String in u.cds.keys():
			u.cds[k] = float(u.cds[k]) - dt
		u.attack_t -= dt
		u.slow_t -= dt
		if u.slow_t <= 0.0:
			u.slow_f = -1.0
		u.sprint_t -= dt
		u.flash -= dt
		u.shield_t -= dt
		if u.shield_t <= 0.0:
			u.shield = 0.0
		u.hp = minf(float(u.stats["maxHp"]), u.hp + float(u.stats["regen"]) * dt)
		for d: String in DB.DAMAGE_TYPES:
			var target: float = float(u.stats["adaptCap"]) if d == u.adapt_target else 0.0
			var rate: float = 0.25 * float(u.stats["adaptSpeed"]) * dt
			u.resist_bonus[d] = float(u.resist_bonus[d]) + maxf(-rate, minf(rate, target - float(u.resist_bonus[d])))
		var res: Dictionary = _ensure_brain(u.type).evaluate(UnitCtx.new(self, u))
		u.last_eval = res
		_act(u, res["decision"])
		var p: Dictionary = Levels.point_at(path, u.s)
		u.x = float(p["x"]) + u.lane * 0.6
		u.y = float(p["y"]) + u.lane * 0.6
		if u.s >= path_len:
			u.alive = false
			breached += 1
	# towers
	for t: SimTower in towers:
		if not t.alive:
			continue
		t.flash -= dt
		t.cd -= dt
		t.over_t -= dt
		t.ability_cd -= dt
		if t.stun_t > 0.0:
			t.stun_t -= dt
			t.last_action = "stunned"
			continue
		var in_range: Array = []
		for u: SimUnit in units:
			if u.alive and Util.dist(u.x, u.y, t.x, t.y) <= float(t.stats["range"]):
				in_range.append(u)
		if t.cd > 0.0:
			continue
		var res: Dictionary = (_tower_brains[t.type] as CompiledGambit).evaluate(TowerCtx.new(self, t, in_range))
		t.last_eval = res
		var dec: Variant = res["decision"]
		var mode: String = "targetFirst" if dec == null else String((dec as Dictionary)["action"])
		if mode == "holdFire":
			t.last_action = "hold fire"
			continue
		var tcol: Color = Color.html(String(t.def["color"]))
		if mode == "overcharge":
			t.over_t = 3.0
			t.ability_cd = 12.0
			mode = "targetFirst"
			_fx("overcharge", t.x, t.y, t.x, t.y, tcol, 0.3)
		if in_range.is_empty():
			t.last_action = "idle"
			continue
		var unit_param: String = "" if dec == null else String((dec as Dictionary)["params"].get("unit", ""))
		var target: SimUnit = _pick_unit(in_range, mode, unit_param)
		t.last_action = mode
		t.last_target = target.id
		var st: Dictionary = t.stats
		var dmg: float = float(st["damage"])
		var sm: float = float(st["shieldMult"]) if float(st["shieldMult"]) > 0.0 else 1.0
		var dtype: String = st["damageType"]
		damage_unit(target, dmg, dtype, sm)
		_fx("shot_" + t.type, t.x, t.y, target.x, target.y, tcol, 0.1 if t.type != "mortar" else 0.35)
		var splash: float = float(st["splash"])
		if splash > 0.0:
			for o: SimUnit in units:
				if o.alive and o != target and Util.dist(o.x, o.y, target.x, target.y) <= splash:
					damage_unit(o, dmg * 0.6, dtype, sm)
			_fx("splash", target.x, target.y, target.x + splash, target.y, tcol, 0.25)
		var chain: int = int(st["chain"])
		if chain > 0:
			var last: SimUnit = target
			var hit: Dictionary = {target.id: true}
			for _c: int in chain:
				var nxt: SimUnit = null
				for o: SimUnit in units:
					if o.alive and not hit.has(o.id) and Util.dist(o.x, o.y, last.x, last.y) < 60.0:
						nxt = o
						break
				if nxt == null:
					break
				hit[nxt.id] = true
				damage_unit(nxt, dmg * 0.6, dtype, sm)
				_fx("chain", last.x, last.y, nxt.x, nxt.y, tcol, 0.12)
				last = nxt
		var slow: float = float(st["slow"])
		if slow > 0.0:
			target.slow_t = 1.5
			target.slow_f = minf(target.slow_f if target.slow_f >= 0.0 else 1.0, slow)
		t.cd = float(st["cd"]) * (0.5 if t.over_t > 0.0 else 1.0)
	# deaths (+ biological death-split)
	for u: SimUnit in units.duplicate():
		if u.alive and u.hp <= 0.0:
			u.alive = false
			killed += 1
			_fx("death", u.x, u.y, u.x, u.y, Color.html(String(u.def["color"])), 0.5)
			if _death_spawn != "" and float(u.stats["deathSplitChance"]) > 0.0 and u.gen < 2:
				var chance: float = float(u.stats["deathSplitChance"]) * (0.5 if u.type == _death_spawn else 1.0)
				if rng.next() < chance:
					_spawn(_death_spawn, maxf(0.0, u.s - 4.0), 0.5 if u.type == _death_spawn else 1.0, 2)
	units = units.filter(func(u: SimUnit) -> bool: return u.alive)
	for f: Dictionary in fx:
		f["t"] = float(f["t"]) - dt
	fx = fx.filter(func(f: Dictionary) -> bool: return float(f["t"]) > 0.0)
	if (_queue.is_empty() and units.is_empty()) or time >= time_limit:
		_finish()


func unit_by_id(id: int) -> SimUnit:
	for u: SimUnit in units:
		if u.id == id:
			return u
	return null


func tower_by_id(id: int) -> SimTower:
	for t: SimTower in towers:
		if t.id == id:
			return t
	return null


func _finish() -> void:
	done = true
	var q: int = int(level["quota"])
	result = {"won": breached >= q, "breached": breached, "quota": q, "spawned": spawned, "killed": killed,
		"towersDestroyed": towers_destroyed, "time": time, "progress": minf(1.0, float(breached) / float(q))}


func run_to_end(max_steps: int = -1) -> Dictionary:
	var n: int = max_steps if max_steps > 0 else int(ceil(time_limit / dt)) + 10
	var i: int = 0
	while i < n and not done:
		step()
		i += 1
	return result
