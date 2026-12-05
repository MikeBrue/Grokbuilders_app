class_name HD2DCamera
extends Node3D
## Tilted narrow-FOV perspective camera rig (HD-2D): smooth pan / zoom, optional slight orbit, and
## tilt-shift DOF focus that follows the look-at point. Input arrives via the host Control.

const PITCH_DEG := 40.0
const FOV := 26.0
const ORBIT_LIMIT := 28.0

var cam: Camera3D
var focus: Vector3 = Vector3.ZERO
var distance: float = 62.0
var yaw: float = 0.0
var t_focus: Vector3 = Vector3.ZERO
var t_distance: float = 62.0
var t_yaw: float = 0.0
var min_distance: float = 10.0
var max_distance: float = 80.0
var bounds: Rect2 = Rect2(-24, -14, 48, 28)
var attributes: CameraAttributesPractical
var dof_enabled: bool = true
var orbit_enabled: bool = true
var _drag: int = -1


func _ready() -> void:
	cam = Camera3D.new()
	cam.name = "Camera3D"
	cam.fov = FOV
	cam.near = 0.5
	cam.far = 300.0
	attributes = CameraAttributesPractical.new()
	cam.attributes = attributes
	add_child(cam)
	cam.current = true
	_apply(true)


## Frame the whole board for the current aspect ratio.
func fit_board(aspect: float) -> void:
	var vfov: float = deg_to_rad(FOV)
	var hfov: float = 2.0 * atan(tan(vfov / 2.0) * maxf(0.5, aspect))
	var need_w: float = (bounds.size.x * 0.5 + 1.0) / tan(hfov / 2.0)
	var need_h: float = (bounds.size.y * 0.5 + 2.5) / tan(vfov / 2.0) * sin(deg_to_rad(PITCH_DEG)) * 1.15
	# fit the board height; on narrow (portrait-ish) panels crop up to 25% of the width rather than
	# leaving a band of sky (the player can pan / zoom out)
	t_distance = clampf(maxf(need_h, need_w * (0.62 if aspect < 1.5 else 1.0)), min_distance, max_distance)
	t_focus = Vector3(0, 0, 0.6)
	t_yaw = 0.0


func snap() -> void:
	focus = t_focus
	distance = t_distance
	yaw = t_yaw
	_apply(true)


func look_at_point(p: Vector3, dist: float = 18.0) -> void:
	t_focus = Vector3(p.x, 0.0, p.z)
	t_distance = clampf(dist, min_distance, max_distance)


func pan(screen_delta: Vector2) -> void:
	var k: float = distance * 0.0016
	var right := Vector3(cos(deg_to_rad(yaw)), 0, -sin(deg_to_rad(yaw)))
	var fwd := Vector3(sin(deg_to_rad(yaw)), 0, cos(deg_to_rad(yaw)))
	t_focus -= right * screen_delta.x * k + fwd * screen_delta.y * k
	_clamp_focus()


func zoom(factor: float) -> void:
	t_distance = clampf(t_distance * factor, min_distance, max_distance)


func orbit(deg: float) -> void:
	if orbit_enabled:
		t_yaw = clampf(t_yaw + deg, -ORBIT_LIMIT, ORBIT_LIMIT)


func _clamp_focus() -> void:
	t_focus.x = clampf(t_focus.x, bounds.position.x, bounds.end.x)
	t_focus.z = clampf(t_focus.z, bounds.position.y, bounds.end.y)


func handle_input(e: InputEvent) -> bool:
	if e is InputEventMouseButton:
		var mb: InputEventMouseButton = e
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(0.88)
			return true
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.0 / 0.88)
			return true
		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_drag = mb.button_index if mb.pressed else -1
			return true
	elif e is InputEventMouseMotion and _drag != -1:
		var mm: InputEventMouseMotion = e
		if _drag == MOUSE_BUTTON_RIGHT and orbit_enabled and absf(mm.relative.x) > absf(mm.relative.y):
			orbit(-mm.relative.x * 0.25)
		else:
			pan(mm.relative)
		return true
	elif e is InputEventMagnifyGesture:
		zoom(1.0 / (e as InputEventMagnifyGesture).factor)
		return true
	elif e is InputEventPanGesture:
		pan((e as InputEventPanGesture).delta * 8.0)
		return true
	return false


func _process(delta: float) -> void:
	var kp: Vector2 = Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		kp.x -= 1
	if Input.is_key_pressed(KEY_RIGHT):
		kp.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		kp.y -= 1
	if Input.is_key_pressed(KEY_DOWN):
		kp.y += 1
	if kp != Vector2.ZERO:
		pan(-kp * 600.0 * delta)
	if Input.is_key_pressed(KEY_Q):
		orbit(-40.0 * delta)
	if Input.is_key_pressed(KEY_E):
		orbit(40.0 * delta)
	var k: float = 1.0 - exp(-delta * 8.0)
	focus = focus.lerp(t_focus, k)
	distance = lerpf(distance, t_distance, k)
	yaw = lerpf(yaw, t_yaw, k)
	_apply(false)


func _apply(_force: bool) -> void:
	if cam == null:
		return
	var pitch: float = deg_to_rad(PITCH_DEG)
	var y: float = deg_to_rad(yaw)
	var offset := Vector3(sin(y) * cos(pitch), sin(pitch), cos(y) * cos(pitch)) * distance
	cam.global_position = focus + offset
	cam.look_at(focus, Vector3.UP)
	# tilt-shift: keep the focus plane on the look-at point, blur the near (bottom) and far (top) bands.
	# Compatibility has no DOF (the post shader's screen-space tilt-shift is used instead).
	if Graphics.is_compat():
		return
	attributes.dof_blur_far_enabled = dof_enabled
	attributes.dof_blur_near_enabled = dof_enabled
	attributes.dof_blur_far_distance = distance + distance * 0.18
	attributes.dof_blur_far_transition = distance * 0.35
	attributes.dof_blur_near_distance = maxf(0.6, distance - distance * 0.22)
	attributes.dof_blur_near_transition = distance * 0.18
	attributes.dof_blur_amount = 0.09


func right_axis() -> Vector3:
	return cam.global_transform.basis.x if cam != null else Vector3.RIGHT
