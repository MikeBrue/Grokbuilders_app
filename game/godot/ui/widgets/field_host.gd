class_name FieldHost
extends Control
## Hosts a FieldView (Node2D) and scales it to fit; reports clicks in map coordinates.

signal map_clicked(pos: Vector2)

var view: FieldView


func _init(min_w: float = 480.0) -> void:
	custom_minimum_size = Vector2(min_w, min_w * Levels.MAP_H / Levels.MAP_W)
	clip_contents = true
	view = FieldView.new()
	add_child(view)
	resized.connect(_fit)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	_fit()


func _fit() -> void:
	var s: float = minf(size.x / Levels.MAP_W, size.y / Levels.MAP_H)
	if s <= 0.0:
		return
	view.scale = Vector2(s, s)
	view.position = (size - Vector2(Levels.MAP_W, Levels.MAP_H) * s) / 2.0


func to_map(local: Vector2) -> Vector2:
	return (local - view.position) / view.scale.x


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		map_clicked.emit(to_map((e as InputEventMouseButton).position))
		accept_event()
