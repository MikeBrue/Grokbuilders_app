class_name TowerGambitContext
extends RefCounted
## What a tower's gambit graph can ask the world (defender programming).


func enemies_in_range() -> int:
	return 0


func hp_pct() -> float:
	return 100.0


## filter: "healer", "shielded" or a unit type id.
func count_in_range(_filter: String) -> int:
	return 0


func cluster_size(_radius: float) -> int:
	return 0


func attacker_race() -> String:
	return ""


func leader_distance_to_exit() -> float:
	return INF


func ability_ready() -> bool:
	return false


func random() -> float:
	return 0.5


func can_do(_decision: Dictionary) -> bool:
	return true
