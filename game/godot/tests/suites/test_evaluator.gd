extends TestCase


func _three_row() -> Dictionary:
	var b := GraphBuilder.new()
	var sel: String = b.n("selector", {"slots": 3})
	var hp: String = b.n("selfHpBelow", {"pct": 30})
	var tw: String = b.n("towerInRange", {"tower": "any", "range": 100})
	var r: String = b.n("retreat")
	var at: String = b.n("attack")
	var ad: String = b.n("advance")
	b.w(sel, "root", "in"); b.w(r, sel, "b1"); b.w(at, sel, "b2"); b.w(ad, sel, "b3"); b.w(hp, r, "when"); b.w(tw, at, "when")
	return {"g": b.g, "sel": sel, "hp": hp, "tw": tw, "r": r, "at": at, "ad": ad}


func _ctx(hp: float = 100.0, towers: int = 0, feasible: Callable = Callable()) -> FakeCtx:
	var c := FakeCtx.new()
	c.hp = hp
	c.towers = towers
	c.feasible = feasible
	return c


func _id(res: Dictionary) -> Variant:
	return null if res["decision"] == null else res["decision"]["nodeId"]


func test_priority_order() -> void:
	var t: Dictionary = _three_row()
	var c: CompiledGambit = CompiledGambit.compile(t["g"])
	check(c.ok, "compiles")
	eq(_id(c.evaluate(_ctx(10, 2))), t["r"], "low hp → retreat")
	eq(_id(c.evaluate(_ctx(90, 2))), t["at"], "tower → attack")
	eq(_id(c.evaluate(_ctx(90, 0))), t["ad"], "else advance")


func test_short_circuit() -> void:
	var t: Dictionary = _three_row()
	var ctx: FakeCtx = _ctx(10)
	var r: Dictionary = CompiledGambit.compile(t["g"]).evaluate(ctx)
	check(not ctx.calls.has("towersInRange"), "lower slot condition not evaluated")
	eq(r["trace"][t["at"]], "skipped", "trace skipped")


func test_infeasible_rejected() -> void:
	var t: Dictionary = _three_row()
	var r: Dictionary = CompiledGambit.compile(t["g"]).evaluate(_ctx(10, 1, func(d: Dictionary) -> bool: return d["action"] != "retreat"))
	eq(_id(r), t["at"], "falls to attack")
	eq(r["trace"][t["r"]], "rejected", "retreat rejected")


func test_slot_position_sets_priority() -> void:
	var t: Dictionary = _three_row()
	for e: Dictionary in t["g"]["edges"]:
		if e["to"]["port"] == "b1":
			e["to"]["port"] = "b2"
		elif e["to"]["port"] == "b2":
			e["to"]["port"] = "b1"
	eq(_id(CompiledGambit.compile(t["g"]).evaluate(_ctx(10, 1))), t["at"], "swapped slots")


func test_nested_selectors_and_gating() -> void:
	var b := GraphBuilder.new()
	var outer: String = b.n("selector", {"slots": 2})
	var inner: String = b.n("selector", {"slots": 2})
	var gate: String = b.n("shieldUp")
	var sp: String = b.n("sprint")
	var at: String = b.n("attack")
	var ad: String = b.n("advance")
	b.w(outer, "root", "in"); b.w(inner, outer, "b1"); b.w(ad, outer, "b2"); b.w(gate, inner, "when"); b.w(sp, inner, "b1"); b.w(at, inner, "b2")
	var c: CompiledGambit = CompiledGambit.compile(b.g)
	var x := _ctx()
	eq(_id(c.evaluate(x)), ad, "gate closed")
	x.shield = true
	eq(_id(c.evaluate(x)), sp, "gate open")
	x.feasible = func(d: Dictionary) -> bool: return d["action"] != "sprint"
	eq(_id(c.evaluate(x)), at, "inner fallback")


func test_and_or_not() -> void:
	var mk := func(type: String) -> CompiledGambit:
		var b := GraphBuilder.new()
		var l: String = b.n(type)
		var nn: String = b.n("not")
		var x: String = b.n("shieldUp")
		var y: String = b.n("selfHpBelow", {"pct": 50})
		var a: String = b.n("advance")
		b.w(a, "root", "in"); b.w(l, a, "when"); b.w(nn, l, "a"); b.w(x, nn, "a"); b.w(y, l, "b")
		return CompiledGambit.compile(b.g)
	var and_c: CompiledGambit = mk.call("and")
	var or_c: CompiledGambit = mk.call("or")
	var ctx := func(sh: bool, hp: float) -> FakeCtx:
		var c: FakeCtx = _ctx(hp)
		c.shield = sh
		return c
	check(and_c.evaluate(ctx.call(false, 10.0))["decision"] != null, "and true")
	check(and_c.evaluate(ctx.call(true, 10.0))["decision"] == null, "and false 1")
	check(and_c.evaluate(ctx.call(false, 90.0))["decision"] == null, "and false 2")
	check(or_c.evaluate(ctx.call(true, 10.0))["decision"] != null, "or true")
	check(or_c.evaluate(ctx.call(true, 90.0))["decision"] == null, "or false")


func test_memoised_conditions() -> void:
	var b := GraphBuilder.new()
	var sel: String = b.n("selector", {"slots": 2})
	var hp: String = b.n("selfHpBelow", {"pct": 50})
	var a1: String = b.n("sprint")
	var a2: String = b.n("retreat")
	var ad: String = b.n("advance")
	var s2: String = b.n("selector", {"slots": 2})
	b.w(s2, "root", "in"); b.w(sel, s2, "b1"); b.w(ad, s2, "b2"); b.w(a1, sel, "b1"); b.w(a2, sel, "b2"); b.w(hp, a1, "when"); b.w(hp, a2, "when")
	var ctx: FakeCtx = _ctx(90)
	CompiledGambit.compile(b.g).evaluate(ctx)
	eq(ctx.calls.get("selfHpPct"), 1, "evaluated once")


func test_active_path() -> void:
	var t: Dictionary = _three_row()
	var g: Dictionary = t["g"]
	var r: Dictionary = CompiledGambit.compile(g).evaluate(_ctx(90, 3))
	eq(r["activeNodes"], ["root", t["sel"], t["at"], t["tw"]], "active nodes")
	var e := func(from: String, to: String) -> String:
		for x: Dictionary in g["edges"]:
			if x["from"]["node"] == from and x["to"]["node"] == to:
				return x["id"]
		return ""
	eq(r["activeEdges"], [e.call(t["sel"], "root"), e.call(t["at"], t["sel"]), e.call(t["tw"], t["at"])], "active edges")
	eq(r["trace"][t["hp"]], "false", "hp false")
	eq(r["trace"][t["r"]], "invalid", "retreat invalid")


func test_null_decision_and_invalid_compile() -> void:
	var b := GraphBuilder.new()
	var a: String = b.n("attack")
	b.w(a, "root", "in")
	check(CompiledGambit.compile(b.g).evaluate(_ctx(100, 0, func(_d: Dictionary) -> bool: return false))["decision"] == null, "null decision")
	check(not CompiledGambit.compile(GraphModel.empty_graph("drone")).ok, "empty graph refuses to compile")


func test_default_graph_decides() -> void:
	var r: Dictionary = CompiledGambit.compile(GambitDefaults.default_graph("disruptor")).evaluate(_ctx(100, 1))
	eq(r["decision"]["action"], "emp", "disruptor EMPs")


func test_tower_gambit_priority() -> void:
	var g: Dictionary = GambitDefaults.build_priority_graph("gun", [
		{"when": {"type": "healerInRange"}, "action": "targetHealer"},
		{"when": {"type": "enemiesAtLeast", "params": {"n": 4}}, "action": "overcharge"},
		{"action": "targetFirst"}], "tower")
	var c: CompiledGambit = CompiledGambit.compile(g, {"abilities": DB.tower("gun")["abilities"]})
	check(c.ok, "tower graph compiles: " + c.error_text())
	var x := FakeTowerCtx.new()
	x.counts = {"healer": 1}
	eq(c.evaluate(x)["decision"]["action"], "targetHealer", "healer focus")
	x = FakeTowerCtx.new()
	x.enemies = 5
	eq(c.evaluate(x)["decision"]["action"], "overcharge", "overcharge")
	x.feasible = func(d: Dictionary) -> bool: return d["action"] != "overcharge"
	eq(c.evaluate(x)["decision"]["action"], "targetFirst", "infeasible overcharge")
	eq(c.evaluate(FakeTowerCtx.new())["decision"]["action"], "targetFirst", "default")
