class_name FakeCtx
extends GambitContext
## Configurable unit gambit context for evaluator tests (mirrors tests/helpers.ts in the web version).

var hp: float = 100.0
var towers: int = 0
var shield: bool = false
var feasible: Callable = Callable()
var calls: Dictionary = {}


func _count(k: String) -> void:
	calls[k] = int(calls.get(k, 0)) + 1


func self_hp_pct() -> float:
	_count("selfHpPct")
	return hp


func towers_in_range(_range: float, _tower_type: String) -> int:
	_count("towersInRange")
	return towers


func shield_active() -> bool:
	return shield


func ability_ready(_a: String) -> bool:
	return true


func distance_to_exit() -> float:
	return 500.0


func random() -> float:
	return 0.5


func lowest_ally_hp_pct(_r: float) -> float:
	return 100.0


func can_do(d: Dictionary) -> bool:
	return true if not feasible.is_valid() else bool(feasible.call(d))
