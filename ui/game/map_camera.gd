extends Camera2D
## Pan (right/middle drag or WASD/arrows) and zoom (mouse wheel, towards the cursor).
## Zooming out far enough switches the map view to the Europe overview.

const ZOOM_MIN := 0.1
const ZOOM_MAX := 2.0
const START_ZOOM := 0.33
const PAN_SPEED := 900.0
var dragging := false
var map_view
var gdr_rect := Rect2()


func setup(mv) -> void:
	map_view = mv
	gdr_rect = Rect2(Vector2.ZERO, mv.MAP_SIZE)
	position = gdr_rect.get_center()
	zoom = Vector2.ONE * START_ZOOM
	map_view.set_zoom(zoom.x)


func _zoom_at(factor: float, screen_pos: Vector2) -> void:
	var before := get_global_mouse_position()
	zoom = (zoom * factor).clamp(Vector2.ONE * ZOOM_MIN, Vector2.ONE * ZOOM_MAX)
	force_update_scroll()
	position += before - get_global_mouse_position()
	_after_move()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(1.12, event.position)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(1.0 / 1.12, event.position)
	elif event is InputEventMouseMotion and dragging:
		position -= event.relative / zoom
		_after_move()


func _process(delta: float) -> void:
	var dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if dir != Vector2.ZERO:
		position += dir * PAN_SPEED * delta / zoom.x
		_after_move()


## Keeps the view on the map (the GDR when zoomed in, Europe when zoomed out).
func _after_move() -> void:
	if map_view == null: return
	map_view.set_zoom(zoom.x)
	var r: Rect2 = map_view.europe_rect if map_view.is_zoomed_out() else gdr_rect.grow(600)
	position = position.clamp(r.position, r.end)
