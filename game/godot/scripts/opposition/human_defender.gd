class_name HumanDefender
extends DefenderController
## A player-built defense (Defender Mode / community challenges).

var loadout: Dictionary


func _init(d: Dictionary) -> void:
	kind = "human"
	loadout = d


func level(_req: Dictionary = {}) -> Dictionary:
	return Defense.to_level(loadout)
