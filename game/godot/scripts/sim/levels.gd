class_name Levels
extends RefCounted
## Procedural campaign encounters + path geometry. Pure and seeded (bit-compatible RNG with the web version).
## A level: { seed, depth, kind, template, path: [{x,y}], towers: [{type,x,y,level,path?}], quota, budget, name, towerGraphs? }

const MAP_W := 960.0
const MAP_H := 540.0


static func path_of(template: int) -> Array:
	var out: Array = []
	for p: Dictionary in DB.map_path(template):
		out.append({"x": float(p["x"]), "y": float(p["y"])})
	return out


static func path_length(p: Array) -> float:
	var l: float = 0.0
	for i: int in range(1, p.size()):
		l += Util.dist(p[i - 1]["x"], p[i - 1]["y"], p[i]["x"], p[i]["y"])
	return l


static func point_at(p: Array, s: float) -> Dictionary:
	var rem: float = maxf(0.0, s)
	for i: int in range(1, p.size()):
		var a: Dictionary = p[i - 1]
		var b: Dictionary = p[i]
		var d: float = Util.dist(a["x"], a["y"], b["x"], b["y"])
		if rem <= d:
			var t: float = rem / d if d != 0.0 else 0.0
			return {"x": float(a["x"]) + (float(b["x"]) - float(a["x"])) * t, "y": float(a["y"]) + (float(b["y"]) - float(a["y"])) * t}
		rem -= d
	var last: Dictionary = p[p.size() - 1]
	return {"x": float(last["x"]), "y": float(last["y"])}


static func dist_to_path(p: Array, qx: float, qy: float) -> float:
	var best: float = INF
	for i: int in range(1, p.size()):
		var ax: float = p[i - 1]["x"]
		var ay: float = p[i - 1]["y"]
		var dx: float = float(p[i]["x"]) - ax
		var dy: float = float(p[i]["y"]) - ay
		var l2: float = dx * dx + dy * dy
		var t: float = 0.0
		if l2 != 0.0:
			t = maxf(0.0, minf(1.0, ((qx - ax) * dx + (qy - ay) * dy) / l2))
		best = minf(best, Util.hypot(qx - (ax + dx * t), qy - (ay + dy * t)))
	return best


static func generate(seed_value: int, depth: int, kind: String) -> Dictionary:
	var rng := GRng.new(seed_value * 7919 + depth * 31 + 17)
	var template: int = rng.range_int(0, DB.map_count() - 1)
	var path: Array = path_of(template)
	var l: float = path_length(path)
	var count: int = 3 + Util.js_round(depth * 1.25) + (2 if kind == "elite" else 0) + (1 if kind == "boss" else 0)
	var base_level: int = 1 + int(floor(depth / 3.0))
	var towers: Array = []
	var guard: int = 0
	var all_types: Array = DB.tower_types()
	var pool: Array
	if depth == 0:
		pool = ["gun", "gun", "frost", "flame"]
	elif depth == 1:
		pool = ["gun", "flame", "tesla", "frost", "gun"]
	elif kind != "boss" and depth < 4:
		pool = ["gun", "flame", "tesla", "frost", "pulse", "gun"]
	else:
		pool = all_types.duplicate()
		pool.append("gun")
	while towers.size() < count:
		var g0: int = guard
		guard += 1
		if g0 >= 2000:
			break
		var s: float = rng.next() * l * 0.85 + l * 0.08
		var c: Dictionary = point_at(path, s)
		var ang: float = rng.next() * PI * 2.0
		var off: float = 38.0 + rng.next() * 30.0
		var qx: float = float(c["x"]) + cos(ang) * off
		var qy: float = float(c["y"]) + sin(ang) * off
		if qx < 20.0 or qy < 20.0 or qx > 940.0 or qy > 520.0:
			continue
		if dist_to_path(path, qx, qy) < 30.0:
			continue
		var clash: bool = false
		for t: Dictionary in towers:
			if Util.hypot(float(t["x"]) - qx, float(t["y"]) - qy) < 46.0:
				clash = true
				break
		if clash:
			continue
		var elite: bool = kind != "battle" and rng.next() < 0.3
		var lv: int = mini(3, base_level + (1 if elite else 0))
		var tw: Dictionary = {"type": String(rng.pick(pool)), "x": float(Util.js_round(qx)), "y": float(Util.js_round(qy)), "level": lv}
		if lv >= 2:
			tw["path"] = "a" if rng.next() < 0.5 else "b"
		towers.append(tw)
	var lc: Dictionary = DB.sim_cfg()["level"]
	var quota: int = 4 + Util.js_round(depth * 1.25) + (1 if kind == "elite" else 0) + (1 if kind == "boss" else 0)
	var budget: int = int(lc["budgetBase"]) + depth * int(lc["budgetPerDepth"]) + (int(lc["eliteBudget"]) if kind == "elite" else 0) + (int(lc["bossBudget"]) if kind == "boss" else 0)
	var names: Dictionary = {"battle": "Outpost", "elite": "Fortified Line", "boss": "Citadel", "community": "Community Defense"}
	var lvl: Dictionary = {"seed": seed_value, "depth": depth, "kind": kind, "template": template, "path": path, "towers": towers,
		"quota": quota, "budget": budget, "name": "%s %d" % [names[kind], depth + 1]}
	# Scripted campaign towers use a "shoot the leader" brain until the deepest levels.
	if depth < int(lc["smartDepth"]):
		var tg: Dictionary = {}
		for t: String in all_types:
			tg[t] = GambitDefaults.basic_tower_graph(t)
		lvl["towerGraphs"] = tg
	return lvl
