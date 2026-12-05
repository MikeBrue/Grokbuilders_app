extends Node
## Scripted end-to-end driver (validation + screenshots). Drives the real screens through their
## public methods, exactly as button presses would:
##   --autoplay=run,verify,challenge,tour   --screenshots=<dir>   --race=biological   --seed=12345
## Prints "[autoplay] ..." lines and quits with exit code 0 on success, 1 on failure.

var main: Node
var args: Dictionary
var shots_dir: String = ""
var shot_n: int = 0
var failures: Array[String] = []


func start(m: Node, a: Dictionary) -> void:
	main = m
	args = a
	shots_dir = String(a.get("screenshots", ""))
	if DisplayServer.get_name() == "headless" and shots_dir != "":
		print("[autoplay] headless display: screenshots disabled")
		shots_dir = ""
	_run.call_deferred()


func log_(s: String) -> void:
	print("[autoplay] " + s)


func check(ok: bool, what: String) -> void:
	if not ok:
		failures.append(what)
		log_("FAIL: " + what)


func frames(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame


func shot(name: String, numbered: bool = true) -> void:
	await frames(4)
	if shots_dir == "":
		return
	shot_n += 1
	var p: String = ("%s/%02d_%s.png" % [shots_dir, shot_n, name]) if numbered else ("%s/%s.png" % [shots_dir, name])
	var ok: bool = await main.screenshot(p)
	log_("screenshot %s %s" % [p, "ok" if ok else "FAILED"])


func scr() -> Node:
	return main.current


func _run() -> void:
	var t0: int = Time.get_ticks_msec()
	var modes: PackedStringArray = String(args.get("autoplay", "run,verify,challenge")).split(",")
	await frames(3)
	if modes.has("tour") or (shots_dir != "" and not modes.has("hd2d")):
		await tour()
	if modes.has("hd2d"):
		await hd2d()
	if modes.has("run"):
		await play_run(String(args.get("race", "biological")), int(args.get("seed", "12345")))
	if modes.has("verify"):
		await verify()
	if modes.has("challenge"):
		await challenge()
	log_("done in %.1fs, %d failure(s)%s" % [(Time.get_ticks_msec() - t0) / 1000.0, failures.size(), (": " + "; ".join(failures)) if not failures.is_empty() else ""])
	get_tree().quit(1 if not failures.is_empty() else 0)


## Visit static screens (home, talent tree after buying, gambit lab with practice range).
func tour() -> void:
	main.go("home")
	await shot("home")
	var p: Dictionary = Progression.progress("biological")
	if int(p["essence"]) < 60:
		p["essence"] = int(p["essence"]) + 60  # demo currency for the screenshot (separate save dir)
		Progression.persist()
	main.go("talents", {"race": "biological"})
	var tree: Array = Talents.tree("biological")
	scr().call("buy", String(tree[0]["id"]))
	scr().call("buy", String(tree[0]["id"]))
	await shot("talent_tree")
	main.go("lab", {"race": "biological"})
	await frames(2)
	scr().call("practice", 0)
	await shot("gambit_lab")


func play_run(race: String, seed_value: int) -> void:
	log_("run: race=%s seed=%d" % [race, seed_value])
	main.go("home")
	scr().call("start_run", race, seed_value)
	check(main.current_name == "map", "run starts on the map")
	var first: bool = true
	var battles: int = 0
	while battles < 20:
		await frames(2)
		if main.current_name == "map":
			if first:
				await shot("run_map")
			var n: Dictionary = scr().call("first_selectable")
			check(not n.is_empty(), "map has a selectable node")
			if n.is_empty():
				return
			scr().call("choose", n)
		elif main.current_name == "setup":
			scr().call("auto_fill")
			if first:
				await shot("setup")
			scr().call("launch")
		elif main.current_name == "battle":
			battles += 1
			var b: Node = scr()
			if first:
				b.call("set_speed", 4)
				b.call("toggle_debug")
				await frames(150)
				var bt: Battle = b.get("battle")
				if not bt.units.is_empty():
					b.call("select", "unit", bt.units[0].id)
				await frames(12)
				await shot("battle_inspect")
				b.call("toggle_debug")
			b.call("skip")
			var r: Dictionary = b.get("battle").result
			log_("battle %d: %s %d/%d breached in %.1fs" % [battles, "WON" if bool(r["won"]) else "LOST", int(r["breached"]), int(r["quota"]), float(r["time"])])
			if first:
				await shot("battle_result")
			b.call("continue_run")
		elif main.current_name == "reward":
			if first:
				await shot("reward")
			scr().call("pick_first")
			first = false
		elif main.current_name == "summary":
			first = false
			await shot("summary")
			var pr: Dictionary = Progression.progress(race)
			log_("run over: %s, essence now %d, runs %d" % ["victory" if Progression.save["races"][race]["stats"]["wins"] > 0 else "defeat", int(pr["essence"]), int(pr["stats"]["runs"])])
			check(Progression.run.is_empty(), "run cleared after summary")
			check(int(pr["stats"]["runs"]) >= 1, "run banked")
			for other: String in DB.RACES:
				if other != race:
					check(int(Progression.progress(other)["stats"]["runs"]) == 0 or other == race, "other races untouched")
			return
		else:
			check(false, "unexpected screen " + main.current_name)
			return
	check(false, "run did not finish in 20 battles")


## Defender Mode: force-unlock (autoplay save dir only), AI suggest, verify, upload.
func verify() -> void:
	var dp: Dictionary = Progression.save["defender"]
	if not bool(dp["unlocked"]):
		DefenderProgress.unlock(dp, "autoplay")
		Progression.persist()
		log_("verify: defender mode force-unlocked for the autoplay profile")
	main.go("defender")
	var d: Node = scr()
	var report: Dictionary = {}
	for attempt: int in 6:
		if attempt > 0:
			d.get("draft")["seed"] = 1000 + attempt * 7919
			d.get("draft")["tier"] = ["standard", "standard", "skirmish", "skirmish", "standard", "skirmish"][attempt]
		d.call("ai_suggest")
		await frames(2)
		var t0: int = Time.get_ticks_msec()
		report = d.call("run_verify_sync")
		var held: int = (report["entries"] as Array).filter(func(e: Dictionary) -> bool: return not bool(e["attackerWon"])).size()
		log_("verify attempt %d: held=%s (%d/%d swarms) proof %s in %.1fs" % [attempt + 1, report["held"], held, (report["entries"] as Array).size(), report["proof"], (Time.get_ticks_msec() - t0) / 1000.0])
		if bool(report["held"]):
			break
	# determinism: the same draft verifies to the same proof
	var again: Dictionary = Defense.verify(d.get("draft"), d.call("chosen_swarms"), Rules.NORMALIZED)
	check(again["proof"] == report["proof"], "verification proof is deterministic")
	await frames(2)
	await shot("defender_verified")
	if bool(report["held"]):
		var up: Dictionary = d.call("upload")
		check(bool(up["ok"]), "upload verified defense")
		log_("uploaded defense %s" % d.get("draft")["id"])
	else:
		check(false, "no AI-suggested defense held in 6 attempts")
	var code: String = Codes.encode_defense(d.get("draft"))
	var dc: Dictionary = Codes.decode(code)
	check(bool(dc["ok"]) and dc["kind"] == "defense", "defense share code round-trips")


func challenge() -> void:
	main.go("community")
	await frames(2)
	var recs: Array = Progression.repo.list()
	check(not recs.is_empty(), "repository has a defense to attack")
	if recs.is_empty():
		return
	await shot("community")
	var rec: Dictionary = recs[0]
	var before: int = int(rec["attempts"])
	scr().call("attack", rec)
	check(main.current_name == "setup", "attack opens setup")
	scr().call("auto_fill")
	scr().call("launch")
	await frames(30)
	scr().call("skip")
	var r: Dictionary = scr().get("battle").result
	log_("challenge vs '%s': %s %d/%d" % [rec["defense"]["name"], "CLEARED" if bool(r["won"]) else "held", int(r["breached"]), int(r["quota"])])
	await shot("challenge_result")
	var after: Dictionary = Progression.repo.get_record(rec["id"])
	check(int(after["attempts"]) == before + 1, "challenge attempt recorded")
	main.go("community")
	await frames(2)
	await shot("community_after")
	main.go("skirmish")
	await shot("skirmish")
	main.go("library")
	await shot("library")


# ---------------------------------------------------------------------------------------------
# HD-2D graphics validation: drives BattleView3D directly (plus the real battle screen once),
# writes screenshots/hd2d_*.png and prints perf numbers. Headless: smoke test only (no shots).

const RACE_ROSTERS := {
	"biological": ["broodmother", "brute", "swarmling", "swarmling", "brute", "swarmling", "swarmling", "swarmling"],
	"adaptable": ["chimera", "morph", "splitter", "morph", "splitter", "morph"],
	"technological": ["aegis", "disruptor", "drone", "drone", "aegis", "drone", "disruptor"],
}

var _stage: Control


func _make_battle(race: String, roster: Array, level: Dictionary, seed_value: int) -> Battle:
	var r: Array[String] = []
	for u: Variant in roster:
		r.append(String(u))
	return Battle.new({"race": race, "level": level, "roster": r, "graphs": {}, "modifiers": ModifierStack.new(race), "seed": seed_value})


func _stage_host() -> BattleView3DHost:
	if _stage != null:
		_stage.queue_free()
		await frames(1)
	_stage = Control.new()
	_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	main.add_child(_stage)
	var h := BattleView3DHost.new(320)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage.add_child(h)
	await frames(2)
	return h


## Advance the sim in step with rendered frames so VFX are live when the shot is taken.
func _play(b: Battle, frames_n: int, steps_per_frame: int = 1) -> void:
	for i: int in frames_n:
		for k: int in steps_per_frame:
			if not b.done:
				b.step()
		await get_tree().process_frame


func _advance(b: Battle, sim_seconds: float) -> void:
	var n: int = int(sim_seconds / b.dt)
	for i: int in n:
		if b.done:
			return
		b.step()


func _units_center(h: BattleView3DHost, b: Battle, count: int = 6) -> Vector3:
	var acc := Vector3.ZERO
	var n: int = 0
	var us: Array = b.units.duplicate()
	us.sort_custom(func(a: Battle.SimUnit, c: Battle.SimUnit) -> bool: return a.s > c.s)
	for u: Battle.SimUnit in us.slice(0, count):
		acc += TerrainBuilder.to_world(u.x, u.y, h.view.height_at(u.x, u.y))
		n += 1
	return acc / maxf(1.0, float(n))


## Midpoint between the lead unit and the nearest live tower that has it in range (else the swarm front).
func _combat_focus(h: BattleView3DHost, b: Battle) -> Vector3:
	var best_d: float = 1e9
	var pick: Vector3 = _units_center(h, b, 3)
	for u: Battle.SimUnit in b.units:
		for t: Battle.SimTower in b.towers:
			if not t.alive:
				continue
			var d: float = Util.hypot(u.x - t.x, u.y - t.y)
			if d < float(t.stats["range"]) and d < best_d:
				best_d = d
				pick = TerrainBuilder.to_world((u.x + t.x) * 0.5, (u.y + t.y) * 0.5, 0.4)
	return pick


func _perf(label: String, n: int = 60) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var calls: float = 0.0
	var prims: float = 0.0
	for i: int in n:
		await get_tree().process_frame
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var ms: float = (Time.get_ticks_usec() - t0) / 1000.0 / float(n)
	var r := {"label": label, "frame_ms": ms, "fps": 1000.0 / ms, "draw_calls": calls / n, "primitives": prims / n, "video_mem_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0}
	log_("perf %s: %.1f ms/frame (%.1f fps), %.0f draw calls, %.0f primitives, %.0f MB video mem" % [label, ms, r["fps"], r["draw_calls"], r["primitives"], r["video_mem_mb"]])
	return r


func _lineup_level() -> Dictionary:
	var lvl: Dictionary = Levels.generate(4242, 0, "battle")
	lvl["template"] = 0
	# a simple straight lane along the front so the two tower rows sit on open ground
	lvl["path"] = [{"x": 0.0, "y": 450.0}, {"x": 960.0, "y": 450.0}]
	var types: Array = DB.tower_types()
	var towers: Array = []
	for i: int in types.size():
		var x: float = 230.0 + i * 100.0
		towers.append({"type": types[i], "x": x, "y": 330.0, "level": 1})
		towers.append({"type": types[i], "x": x, "y": 240.0, "level": 3, "path": "a" if i % 2 == 0 else "b"})
	lvl["towers"] = towers
	lvl["name"] = "Tower lineup"
	return lvl


func hd2d() -> void:
	log_("hd2d: %s" % Graphics.describe())
	var shots: bool = shots_dir != ""
	var perf: Array = []
	# 1) wide battlefield, mid-battle (boss level: all tower types)
	var lvl: Dictionary = Levels.generate(777, 6, "boss")
	var b: Battle = _make_battle("biological", RACE_ROSTERS["biological"] + RACE_ROSTERS["biological"], lvl, 99)
	var h: BattleView3DHost = await _stage_host()
	h.show_battle(b)
	_advance(b, 9.0)
	await _play(b, 40, 2)
	check(h.view.unit_count() > 0, "3D view mirrors live units")
	check(h.view.terrain != null, "terrain built")
	if shots:
		await shot("hd2d_battlefield_wide", false)
	perf.append(await _perf("wide battlefield (%s)" % Graphics.quality))
	# 2) combat VFX close-up on the swarm front. Engine.time_scale is lowered so particle lifetimes
	#    (real time) survive the slow software renderer; the sim is stepped once per frame.
	Engine.time_scale = 0.08
	var best: int = 0
	for i: int in 160:
		if not b.done:
			b.step()
		var live: int = b.fx.filter(func(f: Dictionary) -> bool: return String(f["kind"]) != "heal").size()
		if i % 8 == 0 or live > best:
			var c: Vector3 = _combat_focus(h, b)
			h.view.rig.look_at_point(c, 15.0)
			h.view.rig.t_yaw = 14.0
			h.view.rig.snap()
		await get_tree().process_frame
		if i > 30 and live >= 5 and live >= best:
			break
		best = maxi(best, live)
	if shots:
		var okc: bool = await main.screenshot(shots_dir + "/hd2d_combat_closeup.png")
		log_("screenshot %s/hd2d_combat_closeup.png %s (%d live fx events)" % [shots_dir, "ok" if okc else "FAILED", b.fx.size()])
	Engine.time_scale = 1.0
	perf.append(await _perf("combat close-up"))
	# debug overlay + selection still work in 3D (labels, range rings, selection ring)
	h.view.debug = true
	if not b.towers.is_empty():
		h.view.selected_tower = b.towers[0].id
	if not b.units.is_empty():
		h.view.selected_unit = b.units[0].id
	h.view.rig.look_at_point(_units_center(h, b, 8), 26.0)
	await _play(b, 30, 1)
	var hit: Dictionary = h.view.pick(h.view.rig.cam.unproject_position(_units_center(h, b, 1) + Vector3(0, 0.6, 0)), 60.0)
	check(String(hit["kind"]) != "", "3D picking finds a unit/tower under the cursor")
	if shots:
		await shot("hd2d_debug_overlay", false)
	h.view.debug = false
	# 3) each race's units
	for race: String in RACE_ROSTERS.keys():
		var lv2: Dictionary = {}
		for sd: int in range(1, 400):
			lv2 = Levels.generate(31337 + sd, 2, "battle")
			if int(lv2["template"]) == {"biological": 2, "adaptable": 0, "technological": 1}[race]:
				break
		var rb: Battle = _make_battle(race, RACE_ROSTERS[race], lv2, 5)
		h = await _stage_host()
		h.show_battle(rb)
		_advance(rb, 6.5)
		await _play(rb, 20, 1)
		h.view.rig.look_at_point(_units_center(h, rb, 4), 13.0)
		h.view.rig.t_yaw = -10.0
		await _play(rb, 40, 1)
		h.view.rig.look_at_point(_units_center(h, rb, 4), 13.0)
		await _play(rb, 20, 1)
		check(h.view.unit_count() > 0, "race %s units visible" % race)
		if shots:
			await shot("hd2d_race_" + race, false)
	# 4) tower lineup (T1 front row, T3 back row)
	h = await _stage_host()
	var ll: Dictionary = _lineup_level()
	h.show_level(ll)
	var mid: Vector3 = TerrainBuilder.to_world(480.0, 300.0, 0.6)
	h.view.rig.look_at_point(mid, 40.0)
	h.view.rig.snap()
	await frames(30)
	if shots:
		await shot("hd2d_tower_lineup", false)
	# 5) biomes (one wide shot per map template / EnvironmentPreset)
	for t: int in DB.map_count():
		var bl: Dictionary = {}
		for sd: int in range(1, 400):
			var cand: Dictionary = Levels.generate(sd, 5, "elite")
			if int(cand["template"]) == t:
				bl = cand
				break
		if bl.is_empty():
			continue
		var bb: Battle = _make_battle("technological", RACE_ROSTERS["technological"], bl, 11)
		h = await _stage_host()
		h.show_battle(bb)
		_advance(bb, 8.0)
		await _play(bb, 30, 1)
		if shots:
			await shot("hd2d_biome_%d_%s" % [t, EnvironmentPreset.for_template(t).biome_name.to_lower().replace(" ", "_")], false)
	# 6) quality levels perf (same scene)
	var keep: String = Graphics.quality
	var qb: Battle = _make_battle("biological", RACE_ROSTERS["biological"] + RACE_ROSTERS["biological"], lvl, 99)
	h = await _stage_host()
	h.show_battle(qb)
	_advance(qb, 9.0)
	for q: String in Graphics.QUALITIES:
		Graphics.set_option("quality", q)
		await _play(qb, 10, 1)
		perf.append(await _perf("quality=%s" % q, 40))
		if shots and q == "low":
			await shot("hd2d_quality_low", false)
	Graphics.set_option("quality", keep)
	# 7) before / after: classic 2D vs HD-2D, same battle state, side by side
	var ba: Battle = _make_battle("biological", RACE_ROSTERS["biological"] + RACE_ROSTERS["biological"], lvl, 99)
	_advance(ba, 11.0)
	h = await _stage_host()
	h.show_battle(ba)
	await _play(ba, 20, 1)
	var img3: Image = null
	var img2: Image = null
	if shots:
		await RenderingServer.frame_post_draw
		img3 = main.get_viewport().get_texture().get_image()
	h.visible = false
	var f2 := FieldHost.new(320)
	f2.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage.add_child(bg)
	_stage.add_child(f2)
	f2.view.show_battle(ba)
	await frames(6)
	if shots:
		await RenderingServer.frame_post_draw
		img2 = main.get_viewport().get_texture().get_image()
		var w: int = img2.get_width() / 2
		var hh: int = img2.get_height() / 2
		img2.resize(w, hh, Image.INTERPOLATE_LANCZOS)
		img3.resize(w, hh, Image.INTERPOLATE_LANCZOS)
		var out: Image = Image.create(w * 2 + 8, hh, false, img2.get_format())
		out.fill(Color(0.05, 0.05, 0.06))
		out.blit_rect(img2, Rect2i(0, 0, w, hh), Vector2i(0, 0))
		out.blit_rect(img3, Rect2i(0, 0, w, hh), Vector2i(w + 8, 0))
		var pth: String = shots_dir + "/hd2d_before_after.png"
		var abs_path: String = ProjectSettings.globalize_path(pth) if pth.begins_with("res://") else pth
		check(out.save_png(abs_path) == OK, "before/after composite saved")
		log_("screenshot %s ok" % pth)
	_stage.queue_free()
	_stage = null
	await frames(2)
	# 8) the real battle screen in HD-2D mode (toggle round-trip 3D -> 2D -> 3D)
	Graphics.set_option("view_3d", true)
	Progression.spec = {"mode": "skirmish", "title": "HD-2D check", "race": "biological", "level": lvl, "roster": RACE_ROSTERS["biological"], "graphs": {},
		"loadout": RunLogic.build_loadout("biological", Progression.progress("biological")), "seed": 99, "defenderLabel": "campaign"}
	Progression.spec["roster"] = RACE_ROSTERS["biological"] + RACE_ROSTERS["biological"]
	main.go("battle")
	var bs: Node = scr()
	check(bs.get("field3d").visible, "battle screen opens in HD-2D view")
	bs.call("set_speed", 1)
	await frames(30)
	bs.call("toggle_view")
	await frames(3)
	check(bs.get("field").visible and not bs.get("field3d").visible, "2D toggle works")
	bs.call("toggle_view")
	bs.call("toggle_debug")
	var bt: Battle = bs.get("battle")
	if not bt.units.is_empty():
		bs.call("select", "unit", bt.units[0].id)
	await frames(30)
	if shots:
		await shot("hd2d_battle_screen", false)
	bs.call("toggle_wide")
	await frames(20)
	if shots:
		await shot("hd2d_battle_screen_wide", false)
	bs.call("skip")
	await frames(3)
	main.go("settings")
	await frames(3)
	if shots:
		await shot("hd2d_settings", false)
	main.go("home")
	await frames(3)
	if shots:
		await shot("hd2d_home_theme", false)
	var lines: PackedStringArray = []
	for p: Dictionary in perf:
		lines.append("%s: %.1f ms (%.1f fps), %.0f draw calls, %.0f prims" % [p["label"], p["frame_ms"], p["fps"], p["draw_calls"], p["primitives"]])
	if shots:
		var f := FileAccess.open((ProjectSettings.globalize_path(shots_dir) if shots_dir.begins_with("res://") else shots_dir) + "/hd2d_perf.txt", FileAccess.WRITE)
		if f != null:
			f.store_string("%s\n%s\n" % [Graphics.describe(), "\n".join(lines)])
