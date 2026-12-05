class_name CompiledGambit
extends RefCounted
## A validated gambit graph compiled for fast per-tick evaluation (unit or tower domain).
##
## Semantics (same as the web version):
##  - Evaluation starts at the Brain and pulls its action wire.
##  - An Action node is a VALID branch iff its optional `when` input is true (or unwired) AND
##    the context says the action is feasible (ability ready, target exists, ...).
##  - A Priority Selector tries slots #1..#N in order; the FIRST valid branch wins. Selectors nest;
##    a selector whose `when` is false is invalid as a whole.
##  - Nothing valid → decision null (units advance, towers target first).
##  - Condition values are memoised per evaluation; AND/OR short-circuit.
## evaluate() returns { decision: Dictionary|null, activeNodes: Array, activeEdges: Array, trace: Dictionary }
## with trace states "true" | "false" | "chosen" | "rejected" | "skipped" | "invalid".

var graph: Dictionary
var domain: String
var ok: bool = false
var errors: Array = []
var _reg: Dictionary
var _by_id: Dictionary = {}
var _src: Dictionary = {}  # "node:port" -> [node Dictionary, edge id]
var _root: Dictionary = {}


static func compile(g: Dictionary, opts: Dictionary = {}) -> CompiledGambit:
	var c := CompiledGambit.new()
	c.graph = g
	c.domain = NodeRegistry.graph_domain(g)
	var v: Dictionary = GraphModel.validate(g, opts)
	if not v["ok"]:
		c.errors = v["errors"]
		return c
	c.ok = true
	c._reg = NodeRegistry.registry(c.domain)
	for n: Dictionary in g["nodes"]:
		c._by_id[n["id"]] = n
		if n["type"] == "root":
			c._root = n
	for e: Dictionary in g["edges"]:
		c._src["%s:%s" % [e["to"]["node"], e["to"]["port"]]] = [c._by_id[e["from"]["node"]], e["id"]]
	return c


func error_text() -> String:
	var parts: PackedStringArray = []
	for e: Dictionary in errors:
		parts.append(String(e["message"]))
	return "; ".join(parts)


func _src_of(n: Dictionary, port: String) -> Array:
	return _src.get("%s:%s" % [n["id"], port], [])


func evaluate(ctx: Object) -> Dictionary:
	var trace: Dictionary = {}
	var memo: Dictionary = {}
	var s: Array = _src_of(_root, "in")
	var r: Dictionary = _eval_action(s[0], ctx, trace, memo)
	trace[_root["id"]] = "chosen" if not r.is_empty() else "invalid"
	if r.is_empty():
		return {"decision": null, "activeNodes": [_root["id"]], "activeEdges": [], "trace": trace}
	var nodes: Array = [_root["id"]]
	nodes.append_array(r["nodes"])
	var edges: Array = [s[1]]
	edges.append_array(r["edges"])
	return {"decision": r["decision"], "activeNodes": nodes, "activeEdges": edges, "trace": trace}


func _eval_bool(n: Dictionary, ctx: Object, trace: Dictionary, memo: Dictionary, nodes: Array, edges: Array) -> bool:
	nodes.append(n["id"])
	if memo.has(n["id"]):
		return memo[n["id"]]
	var r: bool = false
	match String(n["type"]):
		"and":
			r = _input(n, "a", ctx, trace, memo, nodes, edges) and _input(n, "b", ctx, trace, memo, nodes, edges)
		"or":
			r = _input(n, "a", ctx, trace, memo, nodes, edges) or _input(n, "b", ctx, trace, memo, nodes, edges)
		"not":
			r = not _input(n, "a", ctx, trace, memo, nodes, edges)
		_:
			r = NodeRegistry.eval_condition(domain, String(n["type"]), ctx, n["params"])
	memo[n["id"]] = r
	trace[n["id"]] = "true" if r else "false"
	return r


func _input(n: Dictionary, port: String, ctx: Object, trace: Dictionary, memo: Dictionary, nodes: Array, edges: Array) -> bool:
	var s: Array = _src_of(n, port)
	edges.append(s[1])
	return _eval_bool(s[0], ctx, trace, memo, nodes, edges)


func _gate(n: Dictionary, ctx: Object, trace: Dictionary, memo: Dictionary, nodes: Array, edges: Array) -> bool:
	var s: Array = _src_of(n, "when")
	if s.is_empty():
		return true
	edges.append(s[1])
	return _eval_bool(s[0], ctx, trace, memo, nodes, edges)


## Returns {} when invalid, else { decision, nodes, edges }.
func _eval_action(n: Dictionary, ctx: Object, trace: Dictionary, memo: Dictionary) -> Dictionary:
	var nodes: Array = [n["id"]]
	var edges: Array = []
	if not _gate(n, ctx, trace, memo, nodes, edges):
		trace[n["id"]] = "invalid"
		return {}
	if n["type"] == "selector":
		var slots: int = NodeRegistry.clamp_int(n["params"].get("slots"), 1, 8, 3)
		for i: int in range(1, slots + 1):
			var s: Array = _src_of(n, "b%d" % i)
			if s.is_empty():
				continue
			var r: Dictionary = _eval_action(s[0], ctx, trace, memo)
			if not r.is_empty():
				trace[n["id"]] = "chosen"
				for j: int in range(i + 1, slots + 1):
					var t: Array = _src_of(n, "b%d" % j)
					if not t.is_empty() and not trace.has(t[0]["id"]):
						trace[t[0]["id"]] = "skipped"
				var all_nodes: Array = nodes.duplicate()
				all_nodes.append_array(r["nodes"])
				var all_edges: Array = edges.duplicate()
				all_edges.append(s[1])
				all_edges.append_array(r["edges"])
				return {"decision": r["decision"], "nodes": all_nodes, "edges": all_edges}
		trace[n["id"]] = "invalid"
		return {}
	if String(_reg.get(n["type"], {}).get("category", "")) != "action":
		return {}
	var d: Dictionary = {"action": n["type"], "params": n["params"], "nodeId": n["id"]}
	if not ctx.call("can_do", d):
		trace[n["id"]] = "rejected"
		return {}
	trace[n["id"]] = "chosen"
	return {"decision": d, "nodes": nodes, "edges": edges}
