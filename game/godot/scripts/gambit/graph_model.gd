class_name GraphModel
extends RefCounted
## Gambit graph model: plain JSON-compatible Dictionaries + pure helpers for mutation,
## validation and (de)serialization. Same shape as the web version, so graphs round-trip:
##   { version, unitType, domain? ("tower"), nodes: [{id,type,x,y,params}], edges: [{id, from:{node,port}, to:{node,port}}] }

const GRAPH_VERSION := 1

static var _id_counter: int = 0


# ---------------------------------------------------------------- helpers
static func new_id(prefix: String, g: Dictionary = {}) -> String:
	var taken: Dictionary = {}
	for n: Dictionary in g.get("nodes", []):
		taken[n["id"]] = true
	for e: Dictionary in g.get("edges", []):
		taken[e["id"]] = true
	var id: String = ""
	while true:
		_id_counter += 1
		id = "%s%s" % [prefix, _base36(_id_counter)]
		if not taken.has(id):
			break
	return id


static func _base36(v: int) -> String:
	var digits: String = "0123456789abcdefghijklmnopqrstuvwxyz"
	if v == 0:
		return "0"
	var s: String = ""
	var x: int = v
	while x > 0:
		s = digits[x % 36] + s
		x = x / 36
	return s


static func empty_graph(unit_type: String, domain: String = "unit") -> Dictionary:
	var g: Dictionary = {"version": GRAPH_VERSION, "unitType": unit_type}
	if domain == "tower":
		g["domain"] = "tower"
	g["nodes"] = [{"id": "root", "type": "root", "x": 900.0, "y": 200.0, "params": {}}]
	g["edges"] = []
	return g


static func clone(g: Dictionary) -> Dictionary:
	return g.duplicate(true)


static func node_by_id(g: Dictionary, id: String) -> Dictionary:
	for n: Dictionary in g["nodes"]:
		if n["id"] == id:
			return n
	return {}


static func find_port(n: Dictionary, port: String, dir: String, reg: Dictionary) -> Dictionary:
	var ports: Array = NodeRegistry.input_ports(n, reg) if dir == "in" else NodeRegistry.output_ports(n, reg)
	for p: Dictionary in ports:
		if p["id"] == port:
			return p
	return {}


## Edge feeding a given input port (inputs accept at most one wire).
static func edge_into(g: Dictionary, node: String, port: String) -> Dictionary:
	for e: Dictionary in g["edges"]:
		if e["to"]["node"] == node and e["to"]["port"] == port:
			return e
	return {}


static func add_node(g: Dictionary, type: String, x: float, y: float) -> Dictionary:
	var reg: Dictionary = NodeRegistry.graph_registry(g)
	if not reg.has(type):
		push_error("unknown node type %s" % type)
		return {}
	var n: Dictionary = {"id": new_id("n", g), "type": type, "x": x, "y": y, "params": NodeRegistry.default_params(reg, type)}
	(g["nodes"] as Array).append(n)
	return n


static func remove_node(g: Dictionary, id: String) -> void:
	if String(node_by_id(g, id).get("type", "")) == "root":
		return  # root is permanent
	g["nodes"] = (g["nodes"] as Array).filter(func(n: Dictionary) -> bool: return n["id"] != id)
	g["edges"] = (g["edges"] as Array).filter(func(e: Dictionary) -> bool: return e["from"]["node"] != id and e["to"]["node"] != id)


static func remove_edge(g: Dictionary, id: String) -> void:
	g["edges"] = (g["edges"] as Array).filter(func(e: Dictionary) -> bool: return e["id"] != id)


## Drop edges pointing at ports that no longer exist (e.g. selector slot count lowered).
static func prune_dangling_edges(g: Dictionary) -> void:
	var reg: Dictionary = NodeRegistry.graph_registry(g)
	var keep: Array = []
	for e: Dictionary in g["edges"]:
		var a: Dictionary = node_by_id(g, e["from"]["node"])
		var b: Dictionary = node_by_id(g, e["to"]["node"])
		if not a.is_empty() and not b.is_empty() and not find_port(a, e["from"]["port"], "out", reg).is_empty() and not find_port(b, e["to"]["port"], "in", reg).is_empty():
			keep.append(e)
	g["edges"] = keep


## True if `target` is reachable from `start` following wire direction.
static func reaches(g: Dictionary, start: String, target: String) -> bool:
	var seen: Dictionary = {}
	var stack: Array[String] = [start]
	while not stack.is_empty():
		var cur: String = stack.pop_back()
		if cur == target:
			return true
		if seen.has(cur):
			continue
		seen[cur] = true
		for e: Dictionary in g["edges"]:
			if e["from"]["node"] == cur:
				stack.append(String(e["to"]["node"]))
	return false


## { ok: bool, reason: String }. Replacing an existing wire into the input is allowed.
static func can_connect(g: Dictionary, from: Dictionary, to: Dictionary) -> Dictionary:
	var a: Dictionary = node_by_id(g, from["node"])
	var b: Dictionary = node_by_id(g, to["node"])
	if a.is_empty() or b.is_empty():
		return {"ok": false, "reason": "missing node"}
	if a["id"] == b["id"]:
		return {"ok": false, "reason": "cannot wire a node to itself"}
	var reg: Dictionary = NodeRegistry.graph_registry(g)
	var po: Dictionary = find_port(a, from["port"], "out", reg)
	var pi: Dictionary = find_port(b, to["port"], "in", reg)
	if po.is_empty() or pi.is_empty():
		return {"ok": false, "reason": "no such port"}
	if po["kind"] != pi["kind"]:
		return {"ok": false, "reason": "cannot connect %s output to %s input" % [po["kind"], pi["kind"]]}
	if reaches(g, b["id"], a["id"]):
		return {"ok": false, "reason": "would create a cycle"}
	return {"ok": true, "reason": ""}


static func connect_ports(g: Dictionary, from: Dictionary, to: Dictionary) -> Dictionary:
	var chk: Dictionary = can_connect(g, from, to)
	if not chk["ok"]:
		return chk
	g["edges"] = (g["edges"] as Array).filter(func(e: Dictionary) -> bool: return not (e["to"]["node"] == to["node"] and e["to"]["port"] == to["port"]))
	var edge: Dictionary = {"id": new_id("e", g), "from": {"node": from["node"], "port": from["port"]}, "to": {"node": to["node"], "port": to["port"]}}
	(g["edges"] as Array).append(edge)
	return {"ok": true, "reason": "", "edge": edge}


# ---------------------------------------------------------------- validation
static func find_cycle(g: Dictionary) -> Array:
	var color: Dictionary = {}
	var adj: Dictionary = {}
	for n: Dictionary in g["nodes"]:
		adj[n["id"]] = []
	for e: Dictionary in g["edges"]:
		if adj.has(e["from"]["node"]):
			(adj[e["from"]["node"]] as Array).append(e["to"]["node"])
	var stack: Array = []
	for n: Dictionary in g["nodes"]:
		if int(color.get(n["id"], 0)) == 0:
			var r: Array = _dfs(String(n["id"]), adj, color, stack)
			if not r.is_empty():
				return r
	return []


static func _dfs(u: String, adj: Dictionary, color: Dictionary, stack: Array) -> Array:
	color[u] = 1
	stack.append(u)
	for v: Variant in adj.get(u, []):
		var c: int = int(color.get(v, 0))
		if c == 1:
			return stack.slice(stack.find(v))
		if c == 0:
			var r: Array = _dfs(String(v), adj, color, stack)
			if not r.is_empty():
				return r
	stack.pop_back()
	color[u] = 2
	return []


static func _is_num(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(float(v))


## opts: { abilities?: Array, allowedTypes?: Dictionary(set), maxActions?: int }
## Returns { ok, errors: [{code,message,nodeId?,edgeId?}], warnings: [...] }.
static func validate(g: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var errors: Array = []
	var warnings: Array = []
	if not (g.get("nodes") is Array) or not (g.get("edges") is Array):
		return {"ok": false, "errors": [{"code": "MALFORMED", "message": "graph is malformed"}], "warnings": warnings}
	var reg: Dictionary = NodeRegistry.graph_registry(g)
	if g.has("domain") and g["domain"] != "unit" and g["domain"] != "tower":
		errors.append({"code": "MALFORMED", "message": "unknown graph domain %s" % g["domain"]})
	var ids: Dictionary = {}
	var abilities: Variant = opts.get("abilities")
	var allowed: Variant = opts.get("allowedTypes")
	for n: Dictionary in g["nodes"]:
		if ids.has(n["id"]):
			errors.append({"code": "DUPLICATE_ID", "message": "duplicate node id %s" % n["id"], "nodeId": n["id"]})
		ids[n["id"]] = true
		if not reg.has(n["type"]):
			errors.append({"code": "UNKNOWN_NODE_TYPE", "message": "unknown node type \"%s\"" % n["type"], "nodeId": n["id"]})
			continue
		var def: Dictionary = reg[n["type"]]
		if allowed is Dictionary and not (allowed as Dictionary).has(n["type"]) and n["type"] != "root":
			errors.append({"code": "NODE_LOCKED", "message": "%s is not unlocked for this race" % def["label"], "nodeId": n["id"]})
		var ab: String = String(def.get("ability", ""))
		if ab != "" and abilities is Array and not (abilities as Array).has(ab):
			errors.append({"code": "ABILITY_UNAVAILABLE", "message": "%s: this unit lacks the \"%s\" ability" % [def["label"], ab], "nodeId": n["id"]})
		var params: Dictionary = n.get("params", {})
		for pd: Dictionary in def["params"]:
			var v: Variant = params.get(pd["key"])
			if pd["kind"] == "number":
				if not _is_num(v) or float(v) < float(pd["min"]) or float(v) > float(pd["max"]):
					errors.append({"code": "BAD_PARAM", "message": "%s: %s must be a number in [%s, %s]" % [def["label"], pd["label"], _fmt(pd["min"]), _fmt(pd["max"])], "nodeId": n["id"]})
			elif pd["kind"] == "select":
				if not (pd["options"] as Array).has(_str(v)):
					errors.append({"code": "BAD_PARAM", "message": "%s: invalid %s \"%s\"" % [def["label"], pd["label"], _str(v)], "nodeId": n["id"]})
	var roots: Array = (g["nodes"] as Array).filter(func(n: Dictionary) -> bool: return n["type"] == "root")
	if roots.is_empty():
		errors.append({"code": "NO_ROOT", "message": "graph needs a Brain node"})
	if roots.size() > 1:
		errors.append({"code": "MULTIPLE_ROOTS", "message": "only one Brain node allowed"})

	var into: Dictionary = {}
	var edge_ids: Dictionary = {}
	for e: Dictionary in g["edges"]:
		if edge_ids.has(e["id"]):
			errors.append({"code": "DUPLICATE_ID", "message": "duplicate edge id %s" % e["id"], "edgeId": e["id"]})
		edge_ids[e["id"]] = true
		var a: Dictionary = node_by_id(g, e["from"]["node"])
		var b: Dictionary = node_by_id(g, e["to"]["node"])
		if a.is_empty() or b.is_empty():
			errors.append({"code": "DANGLING_EDGE", "message": "wire references a missing node", "edgeId": e["id"]})
			continue
		if a["id"] == b["id"]:
			errors.append({"code": "SELF_LOOP", "message": "node wired to itself", "edgeId": e["id"], "nodeId": a["id"]})
			continue
		var po: Dictionary = find_port(a, e["from"]["port"], "out", reg)
		var pi: Dictionary = find_port(b, e["to"]["port"], "in", reg)
		if po.is_empty() or pi.is_empty():
			errors.append({"code": "BAD_PORT", "message": "wire references a missing port", "edgeId": e["id"]})
			continue
		if po["kind"] != pi["kind"]:
			errors.append({"code": "PORT_KIND_MISMATCH", "message": "cannot feed %s into %s" % [po["kind"], pi["kind"]], "edgeId": e["id"]})
		var key: String = "%s:%s" % [b["id"], pi["id"]]
		if into.has(key):
			errors.append({"code": "INPUT_MULTIPLY_CONNECTED", "message": "input %s has more than one wire" % pi["label"], "edgeId": e["id"], "nodeId": b["id"]})
		into[key] = true
	var cyc: Array = find_cycle(g)
	if not cyc.is_empty():
		errors.append({"code": "CYCLE", "message": "cycle detected: %s" % " → ".join(PackedStringArray(cyc)), "nodeId": cyc[0]})

	for n: Dictionary in g["nodes"]:
		if not reg.has(n["type"]):
			continue
		for p: Dictionary in NodeRegistry.input_ports(n, reg):
			if not bool(p.get("optional", false)) and not into.has("%s:%s" % [n["id"], p["id"]]):
				if n["type"] == "root":
					errors.append({"code": "ROOT_UNCONNECTED", "message": "Brain has no decision wired in", "nodeId": n["id"]})
				else:
					errors.append({"code": "MISSING_INPUT", "message": "%s: input \"%s\" is not connected" % [reg[n["type"]]["label"], p["label"]], "nodeId": n["id"]})
	var actions: int = 0
	for n: Dictionary in g["nodes"]:
		if String(reg.get(n["type"], {}).get("category", "")) == "action":
			actions += 1
	var max_actions: int = int(opts.get("maxActions", -1))
	if max_actions >= 0 and actions > max_actions:
		errors.append({"code": "TOO_MANY_ACTIONS", "message": "%d action nodes exceeds gambit slot limit of %d" % [actions, max_actions]})

	if roots.size() == 1 and cyc.is_empty():
		var reach: Dictionary = {}
		var st: Array = [roots[0]["id"]]
		while not st.is_empty():
			var c: Variant = st.pop_back()
			if reach.has(c):
				continue
			reach[c] = true
			for e: Dictionary in g["edges"]:
				if e["to"]["node"] == c:
					st.append(e["from"]["node"])
		for n: Dictionary in g["nodes"]:
			if not reach.has(n["id"]):
				warnings.append({"code": "UNREACHABLE", "message": "%s does not feed the Brain" % String(reg.get(n["type"], {}).get("label", n["type"])), "nodeId": n["id"]})
	return {"ok": errors.is_empty(), "errors": errors, "warnings": warnings}


static func _fmt(v: Variant) -> String:
	return str(Util.to_int(v)) if float(v) == floorf(float(v)) else str(v)


static func _str(v: Variant) -> String:
	if v is float and float(v) == floorf(float(v)):
		return str(int(v))
	return str(v)


static func error_codes(res: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for e: Dictionary in res["errors"]:
		out.append(String(e["code"]))
	return out


# ---------------------------------------------------------------- serialization
static func serialize(g: Dictionary) -> String:
	return Util.json(g)


## Parse + normalize a graph (from JSON text or a Dictionary). Returns {} if malformed.
static func parse(raw_in: Variant) -> Dictionary:
	var raw: Variant = raw_in
	if raw is String:
		raw = Util.parse_json(raw)
	if not (raw is Dictionary):
		return {}
	var r: Dictionary = raw
	if not (r.get("nodes") is Array) or not (r.get("edges") is Array) or not (r.get("unitType") is String):
		return {}
	var domain: String = "tower" if r.get("domain") == "tower" else "unit"
	var reg: Dictionary = NodeRegistry.registry(domain)
	var g: Dictionary = {"version": GRAPH_VERSION, "unitType": r["unitType"]}
	if domain == "tower":
		g["domain"] = "tower"
	var nodes: Array = []
	for n: Variant in r["nodes"]:
		if not (n is Dictionary):
			return {}
		var nd: Dictionary = n
		var params: Dictionary = NodeRegistry.default_params(reg, String(nd.get("type", "")))
		var given: Variant = nd.get("params", {})
		if given is Dictionary:
			params.merge(given, true)
		nodes.append({"id": str(nd.get("id", "")), "type": str(nd.get("type", "")), "x": Util.to_num(nd.get("x"), 0.0), "y": Util.to_num(nd.get("y"), 0.0), "params": params})
	var edges: Array = []
	for e: Variant in r["edges"]:
		if not (e is Dictionary):
			return {}
		var ed: Dictionary = e
		var fr: Dictionary = ed.get("from", {}) if ed.get("from") is Dictionary else {}
		var to: Dictionary = ed.get("to", {}) if ed.get("to") is Dictionary else {}
		edges.append({"id": str(ed.get("id", "")), "from": {"node": str(fr.get("node", "")), "port": str(fr.get("port", ""))}, "to": {"node": str(to.get("node", "")), "port": str(to.get("port", ""))}})
	g["nodes"] = nodes
	g["edges"] = edges
	return g
