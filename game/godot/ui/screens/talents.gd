extends Screen
## Visual talent tree for ONE race: nodes positioned by (col,row), prerequisite edges drawn
## by the TalentTreeView widget. Click to select, double-click to buy, right-click to refund.

var race: String
var selected: String = ""
var _tree: TalentTreeView
var _side: VBoxContainer
var _chip_host: HBoxContainer


func setup(p: Dictionary) -> void:
	race = p.get("race", "biological")
	selected = String(Talents.tree(race)[0]["id"])
	var pg: Array = UI.page()
	add_child(pg[0])
	var v: VBoxContainer = pg[1]
	_chip_host = UI.hbox(6)
	v.add_child(topbar("%s Talent Tree" % UI.race_name(race), [_chip_host, UI.button("Refund all", refund_all)]))
	v.add_child(UI.muted("Talents, currency and unlocks are siloed to this race. Prerequisite wires light up when met; numbers on wires are required ranks."))
	var h: HBoxContainer = UI.hbox(12)
	v.add_child(h)
	_tree = TalentTreeView.new(race)
	_tree.talent_clicked.connect(func(id: String) -> void:
		selected = id
		_render())
	_tree.talent_buy.connect(buy)
	_tree.talent_refund.connect(refund)
	var tp: PanelContainer = UI.panel(_tree)
	tp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tp)
	_side = UI.vbox(10)
	_side.custom_minimum_size = Vector2(380, 0)
	h.add_child(_side)
	_render()


func _state() -> Dictionary:
	var p: Dictionary = Progression.progress(race)
	return {"race": race, "essence": p["essence"], "talents": p["talents"]}


func _write_back(ts: Dictionary) -> void:
	var p: Dictionary = Progression.progress(race)
	p["essence"] = ts["essence"]
	p["talents"] = ts["talents"]
	Progression.persist()


func buy(id: String) -> void:
	var ts: Dictionary = _state()
	var r: Dictionary = Talents.purchase(ts, id)
	if not bool(r["ok"]):
		toast(String(r["reason"]), true)
	else:
		_write_back(ts)
		toast("%s -> rank %d" % [Talents.def(race, id)["name"], int(ts["talents"][id])])
	selected = id
	_render()


func refund(id: String) -> void:
	var ts: Dictionary = _state()
	var r: Dictionary = Talents.refund(ts, id)
	if not bool(r["ok"]):
		toast(String(r["reason"]), true)
	else:
		_write_back(ts)
	selected = id
	_render()


func refund_all() -> void:
	var ts: Dictionary = _state()
	var n: int = Talents.refund_all(ts)
	_write_back(ts)
	toast("Refunded %d %s." % [n, DB.currency_name(race)])
	_render()


func _render() -> void:
	UI.clear(_chip_host)
	_chip_host.add_child(currency_chip(race))
	_tree.selected = selected
	_tree.refresh(Progression.progress(race))
	UI.clear(_side)
	var t: Dictionary = Talents.def(race, selected)
	var ts: Dictionary = _state()
	var rank: int = Talents.rank_of(ts, selected)
	var pv: Array = UI.vpanel(6)
	var d: VBoxContainer = pv[1]
	d.add_child(UI.label(String(t["name"]), 20, UI.ACCENT))
	d.add_child(UI.label(String(t["description"]), 14, UI.TEXT, true))
	var costs: PackedStringArray = []
	for c: Variant in t["cost"]:
		costs.append(str(int(c)))
	d.add_child(UI.muted("Rank %d/%d - costs %s %s" % [rank, Talents.max_rank(t), " / ".join(costs), DB.currency_name(race)]))
	if not (t["requires"] as Array).is_empty():
		var req: PackedStringArray = []
		for q: Dictionary in t["requires"]:
			req.append("%s %d" % [Talents.def(race, q["id"])["name"], int(q["rank"])])
		d.add_child(UI.muted("Requires: " + ", ".join(req)))
	var b: Dictionary = Talents.can_purchase(ts, selected)
	var rf: Dictionary = Talents.can_refund(ts, selected)
	var acts: HBoxContainer = UI.hbox(6)
	var bb: Button = UI.primary("Maxed" if rank >= Talents.max_rank(t) else "Buy rank %d" % (rank + 1), buy.bind(selected))
	bb.disabled = not bool(b["ok"])
	bb.tooltip_text = "" if bool(b["ok"]) else String(b["reason"])
	acts.add_child(bb)
	var rb: Button = UI.button("Refund rank", refund.bind(selected))
	rb.disabled = not bool(rf["ok"])
	rb.tooltip_text = "" if bool(rf["ok"]) else String(rf["reason"])
	acts.add_child(rb)
	d.add_child(acts)
	if not bool(b["ok"]) and rank < Talents.max_rank(t):
		d.add_child(UI.label(String(b["reason"]), 13, UI.WARN, true))
	d.add_child(UI.muted("Tip: double-click a node to buy, right-click to refund.", 12))
	_side.add_child(pv[0])
	_side.add_child(bonus_summary(race))
