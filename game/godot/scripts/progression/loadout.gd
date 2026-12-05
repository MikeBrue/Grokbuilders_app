class_name Loadout
extends RefCounted
## One race's effective attacker setup for a battle: modifiers, usable gambit nodes,
## available unit types, action-slot limit and budget bonus.

var race: String
var modifiers: ModifierStack
var allowed_node_types: Dictionary = {}  # set: type -> true
var unit_types: Array[String] = []
var max_actions: int = 4
var budget_bonus: int = 0


func _init(r: String) -> void:
	race = r
	modifiers = ModifierStack.new(r)


func allowed_list() -> Array[String]:
	var out: Array[String] = []
	for k: String in allowed_node_types.keys():
		out.append(k)
	return out
