class_name LocalRepository
extends StrategyRepository
## Local-only repository: a JSON file under user:// (default user://community.json).

var file_path: String


func _init(path: String = "user://community.json") -> void:
	display_name = "This device"
	file_path = path


func _read() -> Array:
	if not FileAccess.file_exists(file_path):
		return []
	var f: FileAccess = FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return []
	var v: Variant = Util.parse_json(f.get_as_text())
	return v if v is Array else []


func _write(rs: Array) -> void:
	var f: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if f != null:
		f.store_string(Util.json(rs))


func list() -> Array:
	return _read()


func get_record(id: String) -> Dictionary:
	for r: Dictionary in _read():
		if r["id"] == id:
			return r
	return {}


func upload(defense: Dictionary, verification: Dictionary, local: bool = false) -> Dictionary:
	var why: String = accept_upload(defense, verification)
	if why != "":
		return {"ok": false, "error": why}
	var err: Array = []
	var d: Dictionary = Defense.parse(defense, err)
	if d.is_empty():
		return {"ok": false, "error": String(err[0])}
	var rs: Array = _read()
	for r: Dictionary in rs:
		if r["id"] == d["id"]:
			r["defense"] = d
			r["verification"] = verification
			_write(rs)
			return {"ok": true, "record": r}
	var rec: Dictionary = {"id": d["id"], "defense": d, "verification": verification, "uploadedAt": int(Time.get_unix_time_from_system() * 1000.0),
		"attempts": 0, "clears": 0, "byRace": {}, "local": local}
	rs.push_front(rec)
	_write(rs)
	return {"ok": true, "record": rec}


func record_result(id: String, r: Dictionary) -> Dictionary:
	var rs: Array = _read()
	for rec: Dictionary in rs:
		if rec["id"] == id:
			apply_result(rec, r)
			_write(rs)
			return {"ok": true, "record": rec}
	return {"ok": false, "error": "no defense %s" % id}


func clear() -> void:
	_write([])
