extends TestCase


func _codes(g: Dictionary, o: Dictionary = {}) -> Array[String]:
	return GraphModel.error_codes(GraphModel.validate(g, o))


func _base_set(domain: String = "unit") -> Dictionary:
	var s: Dictionary = {}
	for t: String in NodeRegistry.base_types(domain):
		s[t] = true
	return s


func test_default_graphs_valid() -> void:
	for id: String in DB.units().keys():
		var v: Dictionary = GraphModel.validate(GambitDefaults.default_graph(id), {"abilities": DB.unit(id)["abilities"], "allowedTypes": _base_set(), "maxActions": DB.base_gambit_slots()})
		eq((v["errors"] as Array).size(), 0, "%s errors %s" % [id, str(v["errors"])])
		eq((v["warnings"] as Array).size(), 0, "%s warnings" % id)
	for t: String in DB.tower_types():
		var g: Dictionary = GambitDefaults.default_tower_graph(t)
		eq(g.get("domain"), "tower", "tower domain")
		var v2: Dictionary = GraphModel.validate(g, {"abilities": DB.tower(t)["abilities"], "allowedTypes": _base_set("tower")})
		eq((v2["errors"] as Array).size(), 0, "%s tower errors %s" % [t, str(v2["errors"])])


func test_minimal_and_root() -> void:
	var b := GraphBuilder.new()
	b.w(b.n("advance"), "root", "in")
	check(GraphModel.validate(b.g)["ok"], "minimal valid")
	check(_codes(GraphModel.empty_graph("drone")).has("ROOT_UNCONNECTED"), "ROOT_UNCONNECTED")


func test_structural_errors() -> void:
	var b := GraphBuilder.new()
	b.w(b.n("advance"), "root", "in")
	(b.g["nodes"] as Array).append({"id": "x", "type": "teleport", "x": 0, "y": 0, "params": {}})
	check(_codes(b.g).has("UNKNOWN_NODE_TYPE"), "unknown type")
	var g2: Dictionary = b.g.duplicate(true)
	g2["nodes"] = (g2["nodes"] as Array).filter(func(n: Dictionary) -> bool: return n["type"] != "root")
	check(_codes(g2).has("NO_ROOT"), "no root")
	var g3: Dictionary = b.g.duplicate(true)
	(g3["nodes"] as Array).append({"id": "root2", "type": "root", "x": 0, "y": 0, "params": {}})
	check(_codes(g3).has("MULTIPLE_ROOTS"), "multiple roots")
	var g4: Dictionary = b.g.duplicate(true)
	(g4["nodes"] as Array).append((g4["nodes"][1] as Dictionary).duplicate(true))
	check(_codes(g4).has("DUPLICATE_ID"), "duplicate id")


func test_port_errors_and_params() -> void:
	var b := GraphBuilder.new()
	b.w(b.n("always"), "root", "in")
	check(_codes(b.g).has("PORT_KIND_MISMATCH"), "kind mismatch")
	var b2 := GraphBuilder.new()
	b2.w(b2.n("advance"), "root", "in")
	b2.w(b2.n("attack"), "root", "in")
	check(_codes(b2.g).has("INPUT_MULTIPLY_CONNECTED"), "multiply connected")
	var b3 := GraphBuilder.new()
	var a: String = b3.n("advance")
	var nd: String = b3.n("and")
	b3.w(a, "root", "in"); b3.w(nd, a, "when"); b3.w(b3.n("always"), nd, "a")
	check(_codes(b3.g).has("MISSING_INPUT"), "missing input")
	var b4 := GraphBuilder.new()
	var h: String = b4.n("selfHpBelow", {"pct": 500})
	var a4: String = b4.n("advance")
	b4.w(h, a4, "when"); b4.w(a4, "root", "in")
	check(_codes(b4.g).has("BAD_PARAM"), "bad pct")
	var b5 := GraphBuilder.new()
	var t: String = b5.n("towerInRange", {"tower": "laser"})
	var a5: String = b5.n("advance")
	b5.w(t, a5, "when"); b5.w(a5, "root", "in")
	check(_codes(b5.g).has("BAD_PARAM"), "bad tower enum")


func test_cycles() -> void:
	var b := GraphBuilder.new()
	var s1: String = b.n("selector", {"slots": 2})
	var s2: String = b.n("selector", {"slots": 2})
	b.w(s1, "root", "in"); b.w(s1, s2, "b1"); b.w(s2, s1, "b1")
	check(_codes(b.g).has("CYCLE"), "selector cycle")
	check(not GraphModel.find_cycle(b.g).is_empty(), "find_cycle")
	var n := GraphBuilder.new()
	var x: String = n.n("not")
	var y: String = n.n("not")
	n.w(x, y, "a"); n.w(y, x, "a")
	check(_codes(n.g).has("CYCLE"), "logic cycle")


func test_can_connect_and_connect() -> void:
	var b := GraphBuilder.new()
	var s1: String = b.n("selector")
	var s2: String = b.n("selector")
	var a: String = b.n("advance")
	var c: String = b.n("always")
	b.w(s1, s2, "b1")
	var r: Dictionary = GraphModel.can_connect(b.g, {"node": s2, "port": "out"}, {"node": s1, "port": "b1"})
	check(not r["ok"] and String(r["reason"]).contains("cycle"), "refuses cycle: %s" % str(r))
	check(not GraphModel.can_connect(b.g, {"node": s1, "port": "out"}, {"node": s1, "port": "b2"})["ok"], "self wire")
	check(not GraphModel.can_connect(b.g, {"node": c, "port": "out"}, {"node": s1, "port": "b2"})["ok"], "kind mismatch")
	check(GraphModel.connect_ports(b.g, {"node": a, "port": "out"}, {"node": s2, "port": "b1"})["ok"], "connect")
	var cnt: int = 0
	for e: Dictionary in b.g["edges"]:
		if e["to"]["node"] == s2 and e["to"]["port"] == "b1":
			cnt += 1
	eq(cnt, 1, "replaced input wire")


func test_locks_abilities_slots() -> void:
	var b := GraphBuilder.new("drone")
	var sel: String = b.n("selector", {"slots": 3})
	var h: String = b.n("heal")
	var o: String = b.n("or")
	var c1: String = b.n("always")
	var c2: String = b.n("always")
	var a: String = b.n("advance")
	var a2: String = b.n("attack")
	b.w(sel, "root", "in"); b.w(h, sel, "b1"); b.w(a, sel, "b2"); b.w(a2, sel, "b3"); b.w(o, a, "when"); b.w(c1, o, "a"); b.w(c2, o, "b")
	var cs: Array[String] = _codes(b.g, {"abilities": DB.unit("drone")["abilities"], "allowedTypes": _base_set(), "maxActions": 2})
	check(cs.has("ABILITY_UNAVAILABLE"), "ability")
	check(cs.has("NODE_LOCKED"), "locked")
	check(cs.has("TOO_MANY_ACTIONS"), "slots")


func test_unreachable_warning() -> void:
	var b := GraphBuilder.new()
	b.w(b.n("advance"), "root", "in")
	b.n("always")
	var v: Dictionary = GraphModel.validate(b.g)
	check(v["ok"], "still ok")
	eq(v["warnings"][0]["code"], "UNREACHABLE", "warning")


func test_mutation_helpers() -> void:
	var g: Dictionary = GambitDefaults.default_graph("brute")
	var sel: Dictionary = {}
	for n: Dictionary in g["nodes"]:
		if n["type"] == "selector":
			sel = n
	sel["params"]["slots"] = 1
	GraphModel.prune_dangling_edges(g)
	var dangling: bool = false
	for e: Dictionary in g["edges"]:
		if e["to"]["node"] == sel["id"] and e["to"]["port"] == "b2":
			dangling = true
	check(not dangling, "pruned b2")
	var nn: Dictionary = GraphModel.add_node(g, "always", 0, 0)
	GraphModel.remove_node(g, nn["id"])
	check(GraphModel.node_by_id(g, nn["id"]).is_empty(), "removed")
	GraphModel.remove_node(g, "root")
	check(not GraphModel.node_by_id(g, "root").is_empty(), "root permanent")


func test_registries_separate() -> void:
	var tg: Dictionary = GraphModel.empty_graph("gun", "tower")
	(tg["nodes"] as Array).append({"id": "a", "type": "advance", "x": 0, "y": 0, "params": {}})
	(tg["edges"] as Array).append({"id": "e", "from": {"node": "a", "port": "out"}, "to": {"node": "root", "port": "in"}})
	check(_codes(tg).has("UNKNOWN_NODE_TYPE"), "unit node in tower graph")
	var ug: Dictionary = GraphModel.empty_graph("drone")
	(ug["nodes"] as Array).append({"id": "a", "type": "targetHealer", "x": 0, "y": 0, "params": {}})
	(ug["edges"] as Array).append({"id": "e", "from": {"node": "a", "port": "out"}, "to": {"node": "root", "port": "in"}})
	check(_codes(ug).has("UNKNOWN_NODE_TYPE"), "tower node in unit graph")
	var fg: Dictionary = GambitDefaults.build_priority_graph("frost", [{"action": "overcharge"}, {"action": "targetFirst"}], "tower")
	check(_codes(fg, {"abilities": DB.tower("frost")["abilities"]}).has("ABILITY_UNAVAILABLE"), "frost cannot overcharge")


func test_serialization_round_trip() -> void:
	for g: Dictionary in [GambitDefaults.default_graph("splitter"), GambitDefaults.default_tower_graph("pulse")]:
		var back: Dictionary = GraphModel.parse(GraphModel.serialize(g))
		eq(back, g, "round trip %s" % g["unitType"])
		check(GraphModel.validate(back)["ok"], "valid after parse")
	var p: Dictionary = GraphModel.parse({"unitType": "drone", "nodes": [{"id": "root", "type": "root"}, {"id": "h", "type": "selfHpBelow"}], "edges": []})
	eq(p["nodes"][1]["params"]["pct"], 50, "default param filled")
	check(GraphModel.parse('{"nodes": 3}').is_empty(), "garbage rejected")
	check(GraphModel.parse("not json").is_empty(), "non json rejected")
