extends Camera2D
## Pan (right/middle drag or WASD/arrows) and zoom (mouse wheel, towards the cursor).
## Zooming out far enough switches the map view to the Europe overview.
## The view never leaves the Europe map (zoom-out stops there), and the camera centre is kept
## on the GDR: the free area shrinks as you zoom out, so zooming in at one spot and out at
## another only drifts the view a little.

const ZOOM_MAX := 2.0
const START_ZOOM := 0.33
const PAN_SPEED := 900.0
const GDR_MARGIN := 300.0       # world units the view may reach past the GDR border when zoomed in
var dragging := false
var map_view
var gdr_rect := Rect2()


func setup(mv) -> void:
	map_view = mv
	gdr_rect = Rect2(Vector2.ZERO, mv.MAP_SIZE)
	position = gdr_rect.get_center()
	zoom = Vector2.ONE * START_ZOOM
	get_viewport().size_changed.connect(_after_move)
	_after_move()


## Smallest zoom at which the view still fits inside the Europe map (no map edge visible).
func zoom_min() -> float:
	var view := get_viewport_rect().size
	var e: Rect2 = map_view.europe_rect
	return maxf(view.x / e.size.x, view.y / e.size.y)


func _zoom_at(factor: float) -> void:
	var before := get_global_mouse_position()
	var z := clampf(zoom.x * factor, zoom_min(), ZOOM_MAX)
	if is_equal_approx(z, zoom.x): return
	zoom = Vector2.ONE * z
	force_update_scroll()
	position += before - get_global_mouse_position()
	_after_move()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(1.12)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(1.0 / 1.12)
	elif event is InputEventMouseMotion and dragging:
		position -= event.relative / zoom
		_after_move()


func _process(delta: float) -> void:
	var dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if dir != Vector2.ZERO:
		position += dir * PAN_SPEED * delta / zoom.x
		_after_move()


## Keeps the view on the map: the centre may only move as far as the (grown) GDR still reaches the
## screen edge, and the visible area never leaves the Europe map.
func _after_move() -> void:
	if map_view == null: return
	zoom = Vector2.ONE * clampf(zoom.x, zoom_min(), ZOOM_MAX)
	map_view.set_zoom(zoom.x)
	var half := get_viewport_rect().size * 0.5 / zoom.x
	position = _clamp_centre(position, gdr_rect.grow(GDR_MARGIN), half)
	position = _clamp_centre(position, map_view.europe_rect, half)


## Centre clamped so that a view of half-size `half` stays inside `r`; centred on `r` where it is too small.
static func _clamp_centre(p: Vector2, r: Rect2, half: Vector2) -> Vector2:
	var lo := r.position + half
	var hi := r.end - half
	var c := r.get_center()
	return Vector2(clampf(p.x, lo.x, hi.x) if lo.x <= hi.x else c.x,
		clampf(p.y, lo.y, hi.y) if lo.y <= hi.y else c.y)
