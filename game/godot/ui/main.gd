extends Control
## Router + toasts + command-line driven autoplay / screenshots.
##   godot --path . -- --autoplay=run,verify,challenge --screenshots=res://screenshots --quit-after-autoplay
##   godot --path . -- --frames=300            (quit after N frames)
##   --save-dir=<dir>  keeps saves away from your real profile (handled by the Save autoload)

const SCREENS := {
	"home": "res://ui/screens/home.gd", "talents": "res://ui/screens/talents.gd", "lab": "res://ui/screens/lab.gd",
	"map": "res://ui/screens/run_map.gd", "setup": "res://ui/screens/setup.gd", "battle": "res://ui/screens/battle.gd",
	"reward": "res://ui/screens/reward.gd", "summary": "res://ui/screens/summary.gd", "skirmish": "res://ui/screens/skirmish.gd",
	"library": "res://ui/screens/library.gd", "community": "res://ui/screens/community.gd", "defender": "res://ui/screens/defender.gd",
	"settings": "res://ui/screens/settings.gd",
}

var current: Screen
var current_name: String = ""
var _host: Control
var _toasts: VBoxContainer
var _frames_left: int = -1
var _args: Dictionary = {}


func _ready() -> void:
	theme = UI.theme()
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_host = Control.new()
	_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_host)
	_toasts = UI.vbox(6)
	_toasts.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toasts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toasts.position = Vector2(-20, -20)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)
	EventBus.toast.connect(func(t: String) -> void: toast(t))
	for a: String in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if _args.has("check-scripts"):
		_check_scripts()
		return
	if _args.has("frames"):
		_frames_left = int(_args["frames"])
	go("home")
	if _args.has("autoplay"):
		var ap: Node = load("res://ui/autoplay.gd").new()
		add_child(ap)
		ap.call("start", self, _args)


func _process(_d: float) -> void:
	if _frames_left > 0:
		_frames_left -= 1
		if _frames_left == 0:
			print("[main] ran %s frames on screen '%s' without errors; quitting" % [_args["frames"], current_name])
			get_tree().quit(0)


func go(screen: String, p: Dictionary = {}) -> void:
	if current != null:
		_host.remove_child(current)
		current.queue_free()
	var s: Screen = load(SCREENS[screen]).new()
	s.main = self
	s.params = p
	current = s
	current_name = screen
	_host.add_child(s)
	s.setup(p)
	EventBus.screen_requested.emit(screen, p)


func toast(text: String, error: bool = false) -> void:
	var pc: PanelContainer = UI.panel(UI.label(text, 14, UI.BAD.lightened(0.3) if error else UI.TEXT))
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.add_child(pc)
	while _toasts.get_child_count() > 3:
		var old: Node = _toasts.get_child(0)
		_toasts.remove_child(old)
		old.queue_free()
	print("[toast] " + text)
	var tw: Tween = create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(pc, "modulate:a", 0.0, 0.6)
	tw.tween_callback(pc.queue_free)


func screenshot(path: String) -> bool:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return false
	var abs_path: String = ProjectSettings.globalize_path(path) if path.begins_with("res://") or path.begins_with("user://") else path
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	return img.save_png(abs_path) == OK


## --check-scripts: load + instantiate-check every screen and widget script, then quit.
func _check_scripts() -> void:
	var paths: Array = SCREENS.values() + ["res://ui/autoplay.gd"]
	for d: String in ["res://ui/widgets", "res://ui", "res://autoload", "res://scenes/battle", "res://scenes/fx", "res://scripts/render"]:
		for f: String in DirAccess.get_files_at(d):
			if f.ends_with(".gd") and not paths.has(d + "/" + f):
				paths.append(d + "/" + f)
	var bad: int = 0
	for p: String in paths:
		var s: Script = load(p)
		var ok: bool = s != null and s.can_instantiate()
		if not ok:
			bad += 1
		print("[check] %s %s" % ["ok  " if ok else "FAIL", p])
	for d2: String in ["res://shaders"]:
		for f2: String in DirAccess.get_files_at(d2):
			if f2.ends_with(".gdshader"):
				var sh: Shader = load(d2 + "/" + f2)
				var sok: bool = sh != null and sh.get_mode() >= 0 and not sh.code.is_empty()
				if not sok:
					bad += 1
				print("[check] %s %s" % ["ok  " if sok else "FAIL", d2 + "/" + f2])
	for sc: String in ["res://scenes/battle/battle_view_3d.tscn"] + Array(DirAccess.get_files_at("res://scenes/fx")).filter(func(f3: String) -> bool: return f3.ends_with(".tscn")).map(func(f3: String) -> String: return "res://scenes/fx/" + f3):
		var ps: PackedScene = load(sc)
		var inst: Node = ps.instantiate() if ps != null else null
		var iok: bool = inst != null
		if iok:
			inst.free()
		else:
			bad += 1
		print("[check] %s %s" % ["ok  " if iok else "FAIL", sc])
	print("[check] %d script(s) failed" % bad)
	get_tree().quit(1 if bad > 0 else 0)
