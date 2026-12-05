class_name Codes
extends RefCounted
## Shareable codes: prefix + lz-string (URI-safe) of the loadout JSON. Same format as the web
## version, so codes can be pasted between the two.

const DEF := "GSD1."
const SWM := "GSS1."


static func encode_defense(d: Dictionary) -> String:
	return DEF + LZString.compress_uri(Util.json(d))


static func encode_swarm(s: Dictionary) -> String:
	return SWM + LZString.compress_uri(Util.json(s))


## { ok, kind: "defense"|"swarm", value, error }
static func decode(code: String) -> Dictionary:
	var c: String = code.strip_edges()
	var prefix: String = ""
	if c.begins_with(DEF):
		prefix = DEF
	elif c.begins_with(SWM):
		prefix = SWM
	else:
		return {"ok": false, "error": "not a Gambit Swarm code (expected GSD1. or GSS1. prefix)"}
	var json: Variant = LZString.decompress_uri(c.substr(prefix.length()))
	if json == null or not (json is String) or (json as String) == "":
		return {"ok": false, "error": "code is corrupt"}
	var raw: Variant = Util.parse_json(json)
	if raw == null:
		return {"ok": false, "error": "code is corrupt"}
	var err: Array = []
	if prefix == DEF:
		var d: Dictionary = Defense.parse(raw, err)
		return {"ok": not d.is_empty(), "kind": "defense", "value": d, "error": "" if not d.is_empty() else String(err[0])}
	var s: Dictionary = Swarms.parse(raw, err)
	return {"ok": not s.is_empty(), "kind": "swarm", "value": s, "error": "" if not s.is_empty() else String(err[0])}
