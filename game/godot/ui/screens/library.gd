extends Screen
## Swarm Library: recorded / saved / imported / sample swarms with share codes.

var _list: VBoxContainer


func setup(_p: Dictionary) -> void:
	var pg: Array = UI.page()
	add_child(pg[0])
	var v: VBoxContainer = pg[1]
	v.add_child(topbar("Swarm Library"))
	var pv: Array = UI.vpanel(6)
	pv[1].add_child(UI.muted("Swarm builds (race, composition, spawn order, gambit graphs, talent snapshot). Winning campaign swarms are recorded automatically; you can also save any winning wave from its result screen. They are the test enemies for Defender Mode."))
	pv[1].add_child(import_box("Import a swarm code (GSS1....)", import_code))
	v.add_child(pv[0])
	_list = UI.vbox(8)
	v.add_child(_list)
	render()


func import_code(dc: Dictionary) -> bool:
	if dc["kind"] != "swarm":
		toast("that is a defense code - import it in Community Challenges", true)
		return false
	var s: Dictionary = dc["value"]
	s["source"] = "imported"
	Progression.add_to_library(s)
	render()
	toast("Swarm imported.")
	return true


func render() -> void:
	UI.clear(_list)
	for s: Dictionary in all_swarms():
		var pv: Array = UI.vpanel(4)
		var hh: HBoxContainer = UI.hbox(8)
		hh.add_child(UI.label(String(s["name"]), 16, UI.ACCENT))
		hh.add_child(UI.chip(String(s["source"])))
		hh.add_child(UI.chip(UI.race_name(s["race"]), UI.race_color(s["race"])))
		pv[1].add_child(hh)
		var counts: Dictionary = {}
		for u: Variant in s["roster"]:
			counts[u] = int(counts.get(u, 0)) + 1
		var parts: PackedStringArray = []
		for u: Variant in counts.keys():
			parts.append("%dx %s" % [counts[u], DB.unit(String(u))["name"]])
		pv[1].add_child(UI.muted("%d units (%d cost): %s" % [(s["roster"] as Array).size(), Swarms.roster_cost(s["roster"]), ", ".join(parts)]))
		var tl: PackedStringArray = []
		for k: Variant in (s["talents"] as Dictionary).keys():
			tl.append("%s %s" % [k, s["talents"][k]])
		var bl: PackedStringArray = []
		for b: Dictionary in s.get("boons", []):
			bl.append(String(b["name"]))
		pv[1].add_child(UI.muted("Talent snapshot: %s%s" % [", ".join(tl) if not tl.is_empty() else "none", (" - boons: " + ", ".join(bl)) if not bl.is_empty() else ""], 12))
		var acts: HBoxContainer = UI.hbox(6)
		acts.add_child(UI.button("Copy share code", func() -> void: copy_code(Codes.encode_swarm(s), "Swarm code")))
		if s["source"] != "sample":
			acts.add_child(UI.danger("Delete", func() -> void:
				Progression.save["library"] = (Progression.save["library"] as Array).filter(func(x: Dictionary) -> bool: return x["id"] != s["id"])
				Progression.persist()
				render()))
		pv[1].add_child(acts)
		_list.add_child(pv[0])
