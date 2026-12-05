class_name GambitGraphEditor
extends HBoxContainer
## Node-graph gambit editor built on GraphEdit/GraphNode. Mutates only the graph Dictionary
## (scripts/gambit/graph_model.gd) and re-validates it; knows nothing about the sim.
## Live debug highlighting takes an evaluate() result from CompiledGambit.

signal graph_changed(graph: Dictionary, validation: Dictionary)

const PORT_BOOL := 0
const PORT_ACTION := 1
const COL_BOOL := Color("#66bb6a")
const COL_ACTION := Color("#ffb74d")
const CAT_ORDER := ["flow", "condition", "logic", "action"]
const CAT_LABEL := {"flow": "Flow", "condition": "Conditions", "logic": "Logic", "action": "Actions / targeting"}
const CAT_COLOR := {"root": Color("#ffb74d"), "flow": Color("#ba68c8"), "condition": Color("#4fc3f7"), "logic": Color("#90a4ae"), "action": Color("#ff8a65")}
const TRACE_COLOR := {"chosen": Color("#ffd54f"), "true": Color("#81c784"), "false": Color("#e57373"), "rejected": Color("#ffb74d"), "skipped": Color("#78909c"), "invalid": Color("#9e9e9e")}

var graph: Dictionary
var abilities: Array = []
var allowed: Dictionary = {}
var max_actions: int = 4
var read_only: bool = false
var on_reset: Callable = Callable()
var validation: Dictionary = {}

var ge: GraphEdit
var _palette: VBoxContainer
var _status: RichTextLabel
var _gnodes: Dictionary = {}  # node id -> GraphNode
var _ids: Dictionary = {}  # GraphNode name -> node id
var _highlight: Dictionary = {}


## opts: { graph, abilities, allowedTypes (set), maxActions, readOnly, onReset: Callable -> Dictionary, height }
func _init(opts: Dictionary) -> void:
	graph = opts["graph"]
	abilities = opts.get("abilities", [])
	allowed = opts.get("allowedTypes", {})
	max_actions = int(opts.get("maxActions", 99))
	read_only = bool(opts.get("readOnly", false))
	on_reset = opts.get("onReset", Callable())
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(0, int(opts.get("height", 460)))
	add_theme_constant_override("separation", 8)
	if not read_only:
		var ps := ScrollContainer.new()
		ps.custom_minimum_size = Vector2(190, 0)
		ps.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_palette = UI.vbox(3)
		_palette.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ps.add_child(_palette)
		add_child(ps)
	var main: VBoxContainer = UI.vbox(4)
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(main)
	var bar: HBoxContainer = UI.hbox(6)
	main.add_child(bar)
	if not read_only and on_reset.is_valid():
		bar.add_child(UI.button("Reset to default", _reset))
	bar.add_child(UI.button("Fit view", fit_view))
	if not read_only:
		bar.add_child(UI.muted("Drag from a port to wire - drag an input away to cut - right-click a wire to cut - Del deletes selected nodes", 12, false))
	ge = GraphEdit.new()
	ge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ge.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ge.right_disconnects = not read_only
	ge.show_arrange_button = false
	ge.minimap_enabled = false
	ge.connection_lines_thickness = 3.0
	ge.connection_lines_curvature = 0.5
	ge.zoom_min = 0.3
	ge.zoom_max = 1.6
	ge.add_theme_color_override("activity", Color("#ffd54f"))
	main.add_child(ge)
	_status = RichTextLabel.new()
	_status.bbcode_enabled = true
	_status.fit_content = true
	_status.scroll_active = false
	_status.custom_minimum_size = Vector2(0, 22)
	_status.add_theme_font_size_override("normal_font_size", 13)
	main.add_child(_status)
	if not read_only:
		ge.connection_request.connect(_on_connect)
		ge.disconnection_request.connect(_on_disconnect)
		ge.delete_nodes_request.connect(_on_delete)
		ge.end_node_move.connect(_on_moved)
		ge.gui_input.connect(_on_ge_input)
		_build_palette()
	_rebuild()
	ge.resized.connect(fit_view)


func set_graph(g: Dictionary) -> void:
	graph = g
	_rebuild()
	fit_view.call_deferred()


# ------------------------------------------------------------------ palette
func _build_palette() -> void:
	var reg: Dictionary = NodeRegistry.graph_registry(graph)
	_palette.add_child(UI.label("Palette", 15, UI.ACCENT))
	_palette.add_child(UI.muted("Click to add a node at the view centre.", 11))
	for cat: String in CAT_ORDER:
		_palette.add_child(UI.label(CAT_LABEL[cat], 13, CAT_COLOR[cat]))
		for def: Dictionary in reg.values():
			if def["category"] != cat:
				continue
			var t: String = def["type"]
			var locked: bool = not allowed.is_empty() and not allowed.has(t)
			var ab: String = String(def.get("ability", ""))
			var no_ab: bool = ab != "" and not abilities.has(ab)
			var tip: String = String(def["description"])
			if locked:
				tip += "\nLOCKED - unlock via this race's talents or in-run rewards."
			elif no_ab:
				tip += "\nThis unit lacks the %s ability." % ab
			var b: Button = UI.button(("[locked] " if locked else "") + String(def["label"]), add_node.bind(t), tip)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.disabled = locked or no_ab
			b.add_theme_font_size_override("font_size", 13)
			_palette.add_child(b)


func add_node(type: String) -> Dictionary:
	var center: Vector2 = (ge.scroll_offset + ge.size / 2.0) / ge.zoom - Vector2(90, 40)
	for i: int in 20:
		var clash: bool = false
		for n: Dictionary in graph["nodes"]:
			if Vector2(n["x"], n["y"]).distance_to(center) < 40.0:
				clash = true
		if not clash:
			break
		center += Vector2(30, 30)
	var n: Dictionary = GraphModel.add_node(graph, type, roundf(center.x), roundf(center.y))
	_changed(true)
	return n


# ------------------------------------------------------------------ build
func _rebuild() -> void:
	ge.clear_connections()
	for gn: Node in _gnodes.values():
		ge.remove_child(gn)
		gn.queue_free()
	_gnodes.clear()
	_ids.clear()
	var reg: Dictionary = NodeRegistry.graph_registry(graph)
	var i: int = 0
	for n: Dictionary in graph["nodes"]:
		var gn: GraphNode = _make_node(n, reg, i)
		i += 1
		ge.add_child(gn)
		_gnodes[n["id"]] = gn
		_ids[String(gn.name)] = n["id"]
	_connect_edges(reg)
	_validate()
	_apply_highlight()


func _make_node(n: Dictionary, reg: Dictionary, idx: int) -> GraphNode:
	var def: Dictionary = reg.get(n["type"], {})
	var gn := GraphNode.new()
	gn.name = "N%d_%d" % [idx, Time.get_ticks_usec() % 100000]
	gn.title = String(def.get("label", "?? %s" % n["type"]))
	gn.tooltip_text = String(def.get("description", ""))
	gn.position_offset = Vector2(float(n["x"]), float(n["y"]))
	gn.custom_minimum_size = Vector2(170, 0)
	gn.draggable = not read_only
	var cat: String = String(def.get("category", "unknown"))
	var tb: HBoxContainer = gn.get_titlebar_hbox()
	var stripe := ColorRect.new()
	stripe.color = CAT_COLOR.get(cat, Color.GRAY)
	stripe.custom_minimum_size = Vector2(6, 6)
	stripe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tb.add_child(stripe)
	tb.move_child(stripe, 0)
	if not read_only and n["type"] != "root":
		var del := Button.new()
		del.text = "x"
		del.flat = true
		del.tooltip_text = "Delete node"
		del.pressed.connect(_delete_ids.bind([n["id"]]))
		tb.add_child(del)
	var outs: Array = NodeRegistry.output_ports(n, reg)
	var row0 := Label.new()
	row0.text = ("%s  >" % outs[0]["label"]) if not outs.is_empty() else ""
	row0.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row0.add_theme_font_size_override("font_size", 12)
	row0.add_theme_color_override("font_color", UI.MUTED)
	gn.add_child(row0)
	if not outs.is_empty():
		var k: int = _kind(outs[0]["kind"])
		gn.set_slot(0, false, 0, Color.WHITE, true, k, _kcol(k))
	var ins: Array = NodeRegistry.input_ports(n, reg)
	var row: int = 1
	for p: Dictionary in ins:
		var l := Label.new()
		l.text = "< %s%s" % [p["label"], "" if bool(p.get("optional", false)) else "*"]
		l.add_theme_font_size_override("font_size", 12)
		gn.add_child(l)
		var k2: int = _kind(p["kind"])
		gn.set_slot(row, true, k2, _kcol(k2), false, 0, Color.WHITE)
		row += 1
	for pd: Dictionary in def.get("params", []):
		gn.add_child(_param_row(n, pd))
	if n["type"] == "selector":
		gn.add_child(UI.muted("#1 = highest priority", 11, false))
	return gn


func _param_row(n: Dictionary, pd: Dictionary) -> Control:
	var h: HBoxContainer = UI.hbox(4)
	var l: Label = UI.label(String(pd["label"]), 12, UI.MUTED)
	l.custom_minimum_size = Vector2(52, 0)
	h.add_child(l)
	var key: String = pd["key"]
	if String(pd["kind"]) == "select":
		var items: Array = []
		for o: Variant in pd["options"]:
			items.append([String(o), String(o)])
		var ob: OptionButton = UI.option(items, String(n["params"].get(key, "")), func(v: Variant) -> void:
			n["params"][key] = String(v)
			_changed(false))
		ob.disabled = read_only
		ob.add_theme_font_size_override("font_size", 12)
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(ob)
	else:
		var sb := SpinBox.new()
		sb.min_value = float(pd.get("min", 0))
		sb.max_value = float(pd.get("max", 1000))
		sb.step = float(pd.get("step", 1))
		sb.allow_greater = true
		sb.allow_lesser = true
		sb.value = float(n["params"].get(key, pd.get("default", 0)))
		sb.editable = not read_only
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.add_theme_font_size_override("font_size", 12)
		sb.value_changed.connect(func(v: float) -> void:
			n["params"][key] = int(v) if is_equal_approx(v, roundf(v)) else v
			if n["type"] == "selector" and key == "slots":
				GraphModel.prune_dangling_edges(graph)
				_changed.call_deferred(true)
			else:
				_changed(false))
		h.add_child(sb)
	return h


func _connect_edges(reg: Dictionary) -> void:
	for e: Dictionary in graph["edges"]:
		var a: GraphNode = _gnodes.get(e["from"]["node"])
		var b: GraphNode = _gnodes.get(e["to"]["node"])
		if a == null or b == null:
			continue
		var idx: int = _in_index(e["to"]["node"], e["to"]["port"], reg)
		if idx >= 0:
			ge.connect_node(a.name, 0, b.name, idx)


func _in_index(node_id: String, port: String, reg: Dictionary) -> int:
	var ins: Array = NodeRegistry.input_ports(GraphModel.node_by_id(graph, node_id), reg)
	for i: int in ins.size():
		if ins[i]["id"] == port:
			return i
	return -1


func _kind(k: String) -> int:
	return PORT_BOOL if k == "bool" else PORT_ACTION


func _kcol(k: int) -> Color:
	return COL_BOOL if k == PORT_BOOL else COL_ACTION


func _port_id(node_id: String, port_index: int) -> String:
	var ins: Array = NodeRegistry.input_ports(GraphModel.node_by_id(graph, node_id), NodeRegistry.graph_registry(graph))
	return String(ins[port_index]["id"]) if port_index < ins.size() else ""


# ------------------------------------------------------------------ edits (also used by autoplay/tests)
func _on_connect(from: StringName, _from_port: int, to: StringName, to_port: int) -> void:
	var a: String = _ids.get(String(from), "")
	var b: String = _ids.get(String(to), "")
	if a == "" or b == "":
		return
	connect_ids(a, b, _port_id(b, to_port))


func connect_ids(a: String, b: String, port: String) -> bool:
	var r: Dictionary = GraphModel.connect_ports(graph, {"node": a, "port": "out"}, {"node": b, "port": port})
	if not bool(r["ok"]):
		EventBus.toast.emit("Cannot connect: %s" % r.get("reason", "?"))
		return false
	_changed(true)
	return true


func _on_disconnect(from: StringName, _from_port: int, to: StringName, to_port: int) -> void:
	var b: String = _ids.get(String(to), "")
	disconnect_ids(_ids.get(String(from), ""), b, _port_id(b, to_port))


func disconnect_ids(a: String, b: String, port: String) -> void:
	for e: Dictionary in graph["edges"]:
		if e["from"]["node"] == a and e["to"]["node"] == b and e["to"]["port"] == port:
			GraphModel.remove_edge(graph, e["id"])
			_changed(true)
			return


func _on_delete(names: Array) -> void:
	var ids: Array = []
	for nm: Variant in names:
		if _ids.has(String(nm)):
			ids.append(_ids[String(nm)])
	_delete_ids(ids)


func _delete_ids(ids: Array) -> void:
	for id: Variant in ids:
		GraphModel.remove_node(graph, String(id))
	_changed(true)


func _on_moved() -> void:
	for id: String in _gnodes.keys():
		var n: Dictionary = GraphModel.node_by_id(graph, id)
		var gn: GraphNode = _gnodes[id]
		n["x"] = roundf(gn.position_offset.x)
		n["y"] = roundf(gn.position_offset.y)
	_changed(false)


func _on_ge_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		var c: Dictionary = ge.get_closest_connection_at_point((e as InputEventMouseButton).position, 8.0)
		if not c.is_empty():
			_on_disconnect(c["from_node"], c["from_port"], c["to_node"], c["to_port"])
			ge.accept_event()


func _reset() -> void:
	if on_reset.is_valid():
		var g: Dictionary = on_reset.call()
		graph["nodes"] = g["nodes"]
		graph["edges"] = g["edges"]
		_changed(true)
		fit_view.call_deferred()


func _changed(rebuild: bool) -> void:
	if rebuild:
		_rebuild()
	else:
		_validate()
	graph_changed.emit(graph, validation)


# ------------------------------------------------------------------ validation + highlight
func _validate() -> void:
	var opts: Dictionary = {"abilities": abilities, "maxActions": max_actions}
	if not allowed.is_empty():
		opts["allowedTypes"] = allowed
	validation = GraphModel.validate(graph, opts)
	var bad: Dictionary = {}
	for e: Dictionary in validation["errors"]:
		if e.has("nodeId"):
			bad[e["nodeId"]] = String(bad.get(e["nodeId"], "")) + "\n- " + String(e["message"])
	var reg: Dictionary = NodeRegistry.graph_registry(graph)
	for id: String in _gnodes.keys():
		var gn: GraphNode = _gnodes[id]
		var def: Dictionary = reg.get(GraphModel.node_by_id(graph, id).get("type", ""), {})
		gn.tooltip_text = String(def.get("description", "")) + (("\nErrors:" + String(bad[id])) if bad.has(id) else "")
		var tl: Label = _title_label(gn)
		if tl != null:
			tl.add_theme_color_override("font_color", UI.BAD if bad.has(id) else UI.TEXT)
	var actions: int = 0
	for n: Dictionary in graph["nodes"]:
		if String(reg.get(n["type"], {}).get("category", "")) == "action":
			actions += 1
	var s: String = ""
	if bool(validation["ok"]):
		s = "[color=#81c784]OK - graph compiles[/color]"
	else:
		s = "[color=#e57373]%d error(s) - %s[/color]" % [(validation["errors"] as Array).size(), "falls back to the default brain" if not read_only else "invalid"]
	if not read_only:
		s += "   [color=%s]Action slots %d/%d[/color]" % ["#e57373" if actions > max_actions else "#8b98a8", actions, max_actions]
	s += "   [color=#8b98a8]%d nodes - %d wires[/color]" % [(graph["nodes"] as Array).size(), (graph["edges"] as Array).size()]
	for e: Dictionary in (validation["errors"] as Array).slice(0, 4):
		s += "\n[color=#e57373]- %s[/color]" % e["message"]
	for w: Dictionary in (validation["warnings"] as Array).slice(0, 2):
		s += "\n[color=#ffca28]- %s[/color]" % w["message"]
	_status.text = s


func _title_label(gn: GraphNode) -> Label:
	for c: Node in gn.get_titlebar_hbox().get_children():
		if c is Label:
			return c
	return null


## r: evaluate() result ({decision, activeNodes, activeEdges, trace}) or {} to clear.
func set_highlight(r: Dictionary) -> void:
	_highlight = r
	_apply_highlight()


func _apply_highlight() -> void:
	var trace: Dictionary = _highlight.get("trace", {})
	var active: Array = _highlight.get("activeNodes", [])
	for id: String in _gnodes.keys():
		var gn: GraphNode = _gnodes[id]
		if _highlight.is_empty():
			gn.self_modulate = Color.WHITE
		elif active.has(id) and String(trace.get(id, "chosen")) == "chosen":
			gn.self_modulate = TRACE_COLOR["chosen"]
		elif trace.has(id):
			gn.self_modulate = TRACE_COLOR.get(trace[id], Color.WHITE)
		else:
			gn.self_modulate = Color(0.55, 0.55, 0.55)
	var act_edges: Array = _highlight.get("activeEdges", [])
	var reg: Dictionary = NodeRegistry.graph_registry(graph)
	for e: Dictionary in graph["edges"]:
		var a: GraphNode = _gnodes.get(e["from"]["node"])
		var b: GraphNode = _gnodes.get(e["to"]["node"])
		if a == null or b == null:
			continue
		var idx: int = _in_index(e["to"]["node"], e["to"]["port"], reg)
		if idx >= 0:
			ge.set_connection_activity(a.name, 0, b.name, idx, 1.0 if act_edges.has(e["id"]) else 0.0)


func fit_view() -> void:
	if (graph["nodes"] as Array).is_empty() or ge.size.x < 10:
		return
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for n: Dictionary in graph["nodes"]:
		var p := Vector2(n["x"], n["y"])
		mn = mn.min(p)
		mx = mx.max(p + Vector2(200, 150))
	var span: Vector2 = mx - mn
	var top: float = 48.0  # keep clear of GraphEdit's zoom toolbar
	var avail: Vector2 = ge.size - Vector2(0, top)
	var z: float = clampf(minf(avail.x / span.x, avail.y / span.y) * 0.95, ge.zoom_min, 1.0)
	ge.zoom = z
	ge.scroll_offset = mn * z - (avail - span * z) / 2.0 - Vector2(0, top)
