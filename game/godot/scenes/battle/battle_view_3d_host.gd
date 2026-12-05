class_name BattleView3DHost
extends SubViewportContainer
## UI-side host for the HD-2D battlefield: a SubViewport with its own World3D holding a
## BattleView3D, plus the screen-space post pass (grade / vignette / grain / tilt-shift fallback).
## Left click picks a unit/tower (signal `picked`), wheel/middle/right-drag drive the camera.

signal picked(kind: String, id: int)

const VIEW_SCENE := preload("res://scenes/battle/battle_view_3d.tscn")

var viewport: SubViewport
var view: BattleView3D
var post: ColorRect
var _post_mat: ShaderMaterial
var _press_pos: Vector2 = Vector2.ZERO


func _init(min_w: float = 480.0) -> void:
	custom_minimum_size = Vector2(min_w, min_w * Levels.MAP_H / Levels.MAP_W)
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.handle_input_locally = false
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED  # keep pixel edges crisp
	viewport.positional_shadow_atlas_size = 2048
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	view = VIEW_SCENE.instantiate()
	viewport.add_child(view)
	var layer := CanvasLayer.new()
	layer.layer = 1
	viewport.add_child(layer)
	post = ColorRect.new()
	post.set_anchors_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = load("res://shaders/post_hd2d.gdshader")
	post.material = _post_mat
	layer.add_child(post)
	resized.connect(_on_resized)


func _ready() -> void:
	Graphics.changed.connect(_apply_post)
	_apply_post()


func show_battle(b: Battle) -> void:
	view.show_battle(b)
	_apply_post()
	_on_resized()


func show_level(l: Dictionary) -> void:
	view.show_level(l)
	_apply_post()
	_on_resized()


func _on_resized() -> void:
	if size.y > 0.0 and view.terrain != null:
		view.rig.fit_board(size.x / size.y)


func _apply_post() -> void:
	var p: Dictionary = view.post_params()
	post.visible = Graphics.grain or Graphics.effective("dof_fallback")
	for k: String in p.keys():
		_post_mat.set_shader_parameter(k, p[k])
	if not Graphics.grain:
		_post_mat.set_shader_parameter("vignette", 0.0)
		_post_mat.set_shader_parameter("grain", 0.0)
		_post_mat.set_shader_parameter("saturation", 1.0)
		_post_mat.set_shader_parameter("contrast", 1.0)
		_post_mat.set_shader_parameter("lift", Vector3.ZERO)
		_post_mat.set_shader_parameter("gain", Vector3.ONE)
		_post_mat.set_shader_parameter("split_tone", 0.0)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb: InputEventMouseButton = e
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press_pos = mb.position
			elif mb.position.distance_to(_press_pos) < 6.0:
				var hit: Dictionary = view.pick(_to_viewport(mb.position))
				picked.emit(String(hit["kind"]), int(hit["id"]))
			accept_event()
			return
	if view.rig.handle_input(e):
		accept_event()


func _to_viewport(local: Vector2) -> Vector2:
	var vs: Vector2 = Vector2(viewport.size)
	return local * (vs / size) if size.x > 0.0 else local


## Screen-space (container local) position of a world point; used by autoplay/tests.
func world_to_local(p: Vector3) -> Vector2:
	var cam: Camera3D = view.rig.cam
	return cam.unproject_position(p) * (size / Vector2(viewport.size))
