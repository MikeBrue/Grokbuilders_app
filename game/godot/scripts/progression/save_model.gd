class_name SaveModel
extends RefCounted
## Versioned, race-keyed save (JSON). Every piece of meta progression (currency, talents,
## permanent unlocks, saved gambit graphs, stats) lives under save.races[race].
## Version history (same as the web version):
##  v1: { version:1, essence, talents } — one shared pool (legacy prototype)
##  v2: { version:2, races: {race: RaceProgress} }
##  v3: v2 + { defender, library, settings }
## v1→v2 moves each talent into its owning tree and splits essence evenly; v2→v3 unlocks Defender
## Mode iff any race already has a campaign win.

const SAVE_VERSION := 3


static func fresh_race() -> Dictionary:
	return {"essence": 0, "talents": {}, "graphs": {}, "stats": {"runs": 0, "wins": 0, "bestDepth": 0, "totalEarned": 0}}


static func fresh() -> Dictionary:
	var races: Dictionary = {}
	for r: String in DB.RACES:
		races[r] = fresh_race()
	var def: Dictionary = DefenderProgress.fresh()
	def["drafts"] = []
	return {"version": SAVE_VERSION, "races": races, "defender": def, "library": [], "settings": {"author": "you", "repository": "local"}}


static func _num(v: Variant, d: int = 0) -> int:
	if (v is float or v is int) and is_finite(float(v)) and float(v) >= 0.0:
		return int(floor(float(v)))
	return d


## Sanitize one race: drop talents not in this race's tree, clamp ranks, drop foreign graphs.
static func sanitize_race(race: String, raw: Variant) -> Dictionary:
	var out: Dictionary = fresh_race()
	if not (raw is Dictionary):
		return out
	var r: Dictionary = raw
	out["essence"] = _num(r.get("essence"))
	var tal: Variant = r.get("talents", {})
	if tal is Dictionary:
		for id: Variant in (tal as Dictionary).keys():
			var t: Dictionary = Talents.def(race, String(id))
			if t.is_empty():
				continue
			var rank: int = mini(_num((tal as Dictionary)[id]), Talents.max_rank(t))
			if rank > 0:
				out["talents"][String(id)] = rank
	var gs: Variant = r.get("graphs", {})
	if gs is Dictionary:
		for ut: Variant in (gs as Dictionary).keys():
			if String(DB.unit(String(ut)).get("race", "")) != race:
				continue
			var g: Dictionary = GraphModel.parse((gs as Dictionary)[ut])
			if not g.is_empty():
				out["graphs"][String(ut)] = g
	var s: Dictionary = r.get("stats", {}) if r.get("stats") is Dictionary else {}
	out["stats"] = {"runs": _num(s.get("runs")), "wins": _num(s.get("wins")), "bestDepth": _num(s.get("bestDepth")), "totalEarned": _num(s.get("totalEarned"))}
	return out


static func migrate(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return fresh()
	var data: Dictionary = (raw as Dictionary).duplicate(true)
	if int(Util.to_num(data.get("version"), -1)) == 1:
		var races: Dictionary = {}
		var share: int = int(floor(float(_num(data.get("essence"))) / float(DB.RACES.size())))
		for r: String in DB.RACES:
			races[r] = {"essence": share, "talents": {}}
		var tal: Variant = data.get("talents", {})
		if tal is Dictionary:
			for id: Variant in (tal as Dictionary).keys():
				var owner: String = Talents.owner_race(String(id))
				if owner != "":
					races[owner]["talents"][String(id)] = (tal as Dictionary)[id]
		data = {"version": 2, "races": races}
	if int(Util.to_num(data.get("version"), -1)) == 2:
		var any_win: bool = false
		var rs: Dictionary = data.get("races", {}) if data.get("races") is Dictionary else {}
		for r: String in DB.RACES:
			if rs.get(r) is Dictionary and rs[r].get("stats") is Dictionary and _num(rs[r]["stats"].get("wins")) > 0:
				any_win = true
		var def: Dictionary = DefenderProgress.fresh()
		def["unlocked"] = any_win
		if any_win:
			def["unlockedBy"] = "campaign win (migrated)"
		def["drafts"] = []
		data["version"] = 3
		data["defender"] = def
		data["library"] = []
	if int(Util.to_num(data.get("version"), -1)) != 3:
		return fresh()  # unknown / future version: start clean rather than corrupt
	var out: Dictionary = fresh()
	var races_in: Dictionary = data.get("races", {}) if data.get("races") is Dictionary else {}
	for r: String in DB.RACES:
		out["races"][r] = sanitize_race(r, races_in.get(r))
	var d: Dictionary = data.get("defender", {}) if data.get("defender") is Dictionary else {}
	var od: Dictionary = {"unlocked": bool(d.get("unlocked", false)), "xp": _num(d.get("xp")), "verifiedIds": [], "drafts": []}
	if d.has("unlockedBy"):
		od["unlockedBy"] = str(d["unlockedBy"])
	for v: Variant in d.get("verifiedIds", []) if d.get("verifiedIds") is Array else []:
		(od["verifiedIds"] as Array).append(str(v))
	for x: Variant in d.get("drafts", []) if d.get("drafts") is Array else []:
		var pd: Dictionary = Defense.parse(x)
		if not pd.is_empty():
			(od["drafts"] as Array).append(pd)
	out["defender"] = od
	var lib: Array = data.get("library", []) if data.get("library") is Array else []
	for x: Variant in lib.slice(0, int(DB.opposition()["libraryMax"])):
		var ps: Dictionary = Swarms.parse(x)
		if not ps.is_empty():
			(out["library"] as Array).append(ps)
	var st: Dictionary = data.get("settings", {}) if data.get("settings") is Dictionary else {}
	out["settings"] = {"author": str(st.get("author", "you")).left(40), "repository": "local"}
	return out


static func load_text(text: String) -> Dictionary:
	if text.strip_edges() == "":
		return fresh()
	var raw: Variant = Util.parse_json(text)
	if raw == null:
		return fresh()
	return migrate(raw)


static func to_text(save: Dictionary) -> String:
	var s: Dictionary = save.duplicate(true)
	s["version"] = SAVE_VERSION
	return Util.json(s)
