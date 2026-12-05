class_name StrategyRepository
extends RefCounted
## Where uploaded (verified) defenses live. The Godot build ships LocalRepository only; a shared
## online service can drop in by implementing this interface (e.g. an HTTPRequest-backed class
## using the web version's REST contract: GET /defenses, POST /defenses, POST /defenses/:id/result).
## Records: { id, defense, verification, uploadedAt, attempts, clears, byRace: {race: {attempts, clears}}, local }

var display_name: String = "abstract"


func list() -> Array:
	return []


func get_record(_id: String) -> Dictionary:
	return {}


## Returns { ok, record, error }. Implementations MUST call accept_upload().
func upload(_defense: Dictionary, _verification: Dictionary, _local: bool = false) -> Dictionary:
	return {"ok": false, "error": "not implemented"}


## r: { cleared: bool, race: String, talents: bool }. Returns { ok, record, error }.
func record_result(_id: String, _r: Dictionary) -> Dictionary:
	return {"ok": false, "error": "not implemented"}


## Shared acceptance check: only verified defenses are accepted.
static func accept_upload(_defense: Dictionary, verification: Dictionary) -> String:
	if not bool(verification.get("held", false)):
		return "defense is not verified (it must hold against every test swarm)"
	return ""


## Optional stronger check: re-run verification and compare the proof.
static func reverify(defense: Dictionary, verification: Dictionary, swarms: Array) -> bool:
	var r: Dictionary = Defense.verify(defense, swarms, verification.get("rules", Rules.NORMALIZED))
	return bool(r["held"]) and r["proof"] == verification["proof"]


static func apply_result(rec: Dictionary, r: Dictionary) -> void:
	rec["attempts"] = int(rec["attempts"]) + 1
	if bool(r["cleared"]):
		rec["clears"] = int(rec["clears"]) + 1
	var by: Dictionary = rec["byRace"]
	if not by.has(r["race"]):
		by[r["race"]] = {"attempts": 0, "clears": 0}
	by[r["race"]]["attempts"] = int(by[r["race"]]["attempts"]) + 1
	if bool(r["cleared"]):
		by[r["race"]]["clears"] = int(by[r["race"]]["clears"]) + 1
