extends Node
## Persistence of the versioned save (user://save.json) and the active run (user://run.json).
## Override the directory with `--save-dir=<path>` (user args) for tests / autoplay.

var dir: String = "user://"


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--save-dir="):
			dir = a.substr(11)
			if not dir.ends_with("/"):
				dir += "/"
			DirAccess.make_dir_recursive_absolute(dir)


func save_path() -> String:
	return dir + "save.json"


func run_path() -> String:
	return dir + "run.json"


func repo_path() -> String:
	return dir + "community.json"


func _read(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f != null else ""


func _write(path: String, text: String) -> void:
	var tmp: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("cannot write %s" % path)
		return
	f.store_string(text)
	f.close()
	DirAccess.rename_absolute(tmp, path)


func load_save() -> Dictionary:
	return SaveModel.load_text(_read(save_path()))


func write_save(data: Dictionary) -> void:
	_write(save_path(), SaveModel.to_text(data))


func load_run() -> Dictionary:
	var t: String = _read(run_path())
	if t == "":
		return {}
	var v: Variant = Util.parse_json(t)
	if v is Dictionary and String((v as Dictionary).get("status", "")) not in ["", "over"]:
		return Util._normalize(v)
	return {}


func write_run(run: Dictionary) -> void:
	if run.is_empty():
		if FileAccess.file_exists(run_path()):
			DirAccess.remove_absolute(run_path())
	else:
		_write(run_path(), Util.json(run))


func reset() -> Dictionary:
	for p: String in [save_path(), run_path()]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	return SaveModel.fresh()
