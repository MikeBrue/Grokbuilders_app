class_name ScriptedDefender
extends DefenderController
## The procedural campaign layouts.


func _init() -> void:
	kind = "scripted"


func level(req: Dictionary) -> Dictionary:
	return Levels.generate(int(req["seed"]), int(req.get("depth", 0)), String(req.get("kind", "battle")))
