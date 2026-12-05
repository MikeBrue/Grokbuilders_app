class_name GraphBuilder
extends RefCounted
## b.n(type, params) -> id;  b.w(from, to, port)

var g: Dictionary
var _i: int = 0


func _init(unit_type: String = "drone", domain: String = "unit") -> void:
	g = GraphModel.empty_graph(unit_type, domain)


func n(type: String, params: Dictionary = {}) -> String:
	_i += 1
	var id: String = "%s%d" % [type, _i]
	var p: Dictionary = NodeRegistry.default_params(NodeRegistry.graph_registry(g), type)
	p.merge(params, true)
	(g["nodes"] as Array).append({"id": id, "type": type, "x": 0.0, "y": 0.0, "params": p})
	return id


func w(from: String, to: String, port: String, from_port: String = "out") -> void:
	(g["edges"] as Array).append({"id": "e%d" % ((g["edges"] as Array).size() + 1), "from": {"node": from, "port": from_port}, "to": {"node": to, "port": port}})
