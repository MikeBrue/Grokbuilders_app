class_name GambitDefaults
extends RefCounted
## Default gambit graphs (data/default_graphs.json rows) laid out as priority graphs:
## conditions → actions → Priority Selector → Brain. Ids/layout match the web version.


static func build_priority_graph(unit_type: String, rows: Array, domain: String = "unit") -> Dictionary:
	var g: Dictionary = GraphModel.empty_graph(unit_type, domain)
	var reg: Dictionary = NodeRegistry.registry(domain)
	var counters: Dictionary = {"nid": 0, "eid": 0}
	var row_h: float = 150.0
	var sel: Dictionary = _node(g, reg, counters, "selector", 700.0, 40.0 + (float(rows.size() - 1) * row_h) / 2.0, {"slots": max(rows.size(), 1)})
	var root: Dictionary = g["nodes"][0]
	root["x"] = 960.0
	root["y"] = sel["y"]
	_wire(g, counters, sel, root, "in")
	for i: int in rows.size():
		var r: Dictionary = rows[i]
		var y: float = 40.0 + float(i) * row_h
		var act: Dictionary = _node(g, reg, counters, String(r["action"]), 440.0, y, r.get("params", {}))
		_wire(g, counters, act, sel, "b%d" % (i + 1))
		if r.has("when"):
			var w: Dictionary = r["when"]
			_wire(g, counters, _build_cond(g, reg, counters, w, 220.0 if w.has("and") else 200.0, y), act, "when")
	return g


static func _node(g: Dictionary, reg: Dictionary, c: Dictionary, type: String, x: float, y: float, params: Dictionary) -> Dictionary:
	c["nid"] = int(c["nid"]) + 1
	var p: Dictionary = NodeRegistry.default_params(reg, type)
	p.merge(params.duplicate(true), true)
	var n: Dictionary = {"id": "%s_%d" % [type, c["nid"]], "type": type, "x": x, "y": y, "params": p}
	(g["nodes"] as Array).append(n)
	return n


static func _wire(g: Dictionary, c: Dictionary, from: Dictionary, to: Dictionary, port: String) -> void:
	c["eid"] = int(c["eid"]) + 1
	(g["edges"] as Array).append({"id": "w%d" % c["eid"], "from": {"node": from["id"], "port": "out"}, "to": {"node": to["id"], "port": port}})


static func _build_cond(g: Dictionary, reg: Dictionary, c: Dictionary, spec: Dictionary, x: float, y: float) -> Dictionary:
	if spec.has("and"):
		var a: Dictionary = _node(g, reg, c, "and", x, y, {})
		var pair: Array = spec["and"]
		_wire(g, c, _build_cond(g, reg, c, pair[0], x - 230.0, y - 40.0), a, "a")
		_wire(g, c, _build_cond(g, reg, c, pair[1], x - 230.0, y + 60.0), a, "b")
		return a
	return _node(g, reg, c, String(spec["type"]), x, y, spec.get("params", {}))


static func default_graph(unit_type: String) -> Dictionary:
	var rows: Dictionary = DB.load_json("default_graphs")["unit"]
	var r: Array = rows.get(unit_type, [{"action": "attack", "params": {"target": "nearest"}}, {"action": "advance"}])
	return build_priority_graph(unit_type, r, "unit")


static func default_tower_graph(type: String) -> Dictionary:
	return build_priority_graph(type, DB.load_json("default_graphs")["tower"][type], "tower")


## "Shoot the leader" brain used by early scripted campaign levels.
static func basic_tower_graph(type: String) -> Dictionary:
	return build_priority_graph(type, DB.load_json("default_graphs")["towerBasic"], "tower")


static func tower_rows(type: String) -> Array:
	return DB.load_json("default_graphs")["tower"][type]
