class_name GambitContext
extends RefCounted
## What a unit's gambit graph can ask the world. The sim implements it; tests use fakes.
## Decisions are Dictionaries: { action: String, params: Dictionary, nodeId: String }.


func self_hp_pct() -> float:
	return 100.0


func allies_in_range(_range: float) -> int:
	return 0


## 100 if there is no ally in range.
func lowest_ally_hp_pct(_range: float) -> float:
	return 100.0


func towers_in_range(_range: float, _tower_type: String) -> int:
	return 0


## "" when the unit has not been hit yet.
func last_damage_type() -> String:
	return ""


func ability_ready(_ability: String) -> bool:
	return false


func shield_active() -> bool:
	return false


func distance_to_exit() -> float:
	return 1000.0


func random() -> float:
	return 0.5


func can_do(_decision: Dictionary) -> bool:
	return true
