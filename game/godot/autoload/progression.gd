extends Node
## App state: the persistent save + active run, race-scoped graph access, library, repository.

var save: Dictionary = {}
var run: Dictionary = {}
var repo: StrategyRepository
## Transient hand-off between screens (battle spec, etc).
var spec: Dictionary = {}


func _ready() -> void:
	reload()


func reload() -> void:
	save = Save.load_save()
	run = Save.load_run()
	repo = LocalRepository.new(Save.repo_path())


func persist() -> void:
	Save.write_save(save)
	Save.write_run(run)
	EventBus.save_changed.emit()


func reset_all() -> void:
	save = Save.reset()
	run = {}
	if repo is LocalRepository:
		(repo as LocalRepository).clear()
	persist()


func progress(race: String) -> Dictionary:
	return save["races"][race]


## The race-scoped saved graph for a unit type (default if none saved).
func graph_for(unit_type: String) -> Dictionary:
	var race: String = DB.unit(unit_type)["race"]
	var gs: Dictionary = save["races"][race]["graphs"]
	return GraphModel.clone(gs[unit_type]) if gs.has(unit_type) else GambitDefaults.default_graph(unit_type)


func set_graph(unit_type: String, g: Dictionary) -> void:
	var race: String = DB.unit(unit_type)["race"]
	save["races"][race]["graphs"][unit_type] = GraphModel.clone(g)
	persist()


func reset_graph(unit_type: String) -> void:
	var race: String = DB.unit(unit_type)["race"]
	(save["races"][race]["graphs"] as Dictionary).erase(unit_type)
	persist()


func add_to_library(s: Dictionary) -> void:
	var lib: Array = [s]
	for x: Dictionary in save["library"]:
		if x["id"] != s["id"]:
			lib.append(x)
	save["library"] = lib.slice(0, int(DB.opposition()["libraryMax"]))
	persist()


func save_swarm_to_library(race: String, roster: Array, graphs: Dictionary, name: String) -> Dictionary:
	var now: int = int(Time.get_unix_time_from_system() * 1000.0)
	var same: bool = not run.is_empty() and run["race"] == race
	var s: Dictionary = Swarms.make({"id": "rec-%s" % GraphModel._base36(now), "name": name, "race": race, "roster": roster, "graphs": graphs,
		"source": "recorded", "talents": (progress(race)["talents"] as Dictionary).duplicate(), "boons": run["boons"] if same else [],
		"unlockedNodes": run["unlockedNodes"] if same else [], "unlockedUnits": run["unlockedUnits"] if same else [], "createdAt": now})
	add_to_library(s)
	return s


func now_ms() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)
