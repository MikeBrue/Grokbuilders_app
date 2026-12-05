class_name Campaign
extends RefCounted
## Campaign → opposition hooks: record winning swarms and gate Defender Mode.


## Call after a run battle is recorded. Only a cleared boss records the swarm + unlocks Defender Mode.
## Returns { recorded: Dictionary ({} if none), unlockedNow: bool }.
static func on_battle(save: Dictionary, run: Dictionary, node_id: String, won: bool, roster: Array, graphs: Dictionary, now: int) -> Dictionary:
	var node: Dictionary = RunLogic.node_of(run, node_id)
	if not won or String(node.get("kind", "")) != "boss":
		return {"recorded": {}, "unlockedNow": false}
	var talents: Dictionary = (save["races"][run["race"]]["talents"] as Dictionary).duplicate()
	var sw: Dictionary = Swarms.record(run, talents, roster, graphs, "%s campaign winner" % run["race"], now)
	var lib: Array = [sw]
	for x: Dictionary in save["library"]:
		if x["id"] != sw["id"]:
			lib.append(x)
	save["library"] = lib.slice(0, int(DB.opposition()["libraryMax"]))
	return {"recorded": sw, "unlockedNow": DefenderProgress.unlock(save["defender"], "%s campaign win" % run["race"])}
