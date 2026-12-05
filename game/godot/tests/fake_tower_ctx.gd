class_name FakeTowerCtx
extends TowerGambitContext

var enemies: int = 3
var counts: Dictionary = {}
var feasible: Callable = Callable()


func enemies_in_range() -> int:
	return enemies


func hp_pct() -> float:
	return 100.0


func count_in_range(f: String) -> int:
	return int(counts.get(f, 0))


func cluster_size(_r: float) -> int:
	return 0


func attacker_race() -> String:
	return "biological"


func leader_distance_to_exit() -> float:
	return 999.0


func ability_ready() -> bool:
	return true


func random() -> float:
	return 0.5


func can_do(d: Dictionary) -> bool:
	return true if not feasible.is_valid() else bool(feasible.call(d))
