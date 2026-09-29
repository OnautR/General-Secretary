extends Control
## Quarter disc of paper in the lower left corner (prototype "Bau-Menü"): holds the
## big BUILD button and the four lens buttons. Only the disc itself catches the mouse.

const PAPER := preload("res://art/ui/paper.jpg")
const R := 224.0


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED


func _has_point(p: Vector2) -> bool:
	return p.distance_to(Vector2(0, R)) <= R


func _draw() -> void:
	var c := Vector2(0, R)
	var pts := PackedVector2Array([c])
	for i in 65:
		var a := -PI * 0.5 + PI * 0.5 * i / 64.0
		pts.append(c + Vector2(cos(a), sin(a)) * R)
	var uv := PackedVector2Array()
	for p in pts: uv.append((p + global_position) / 512.0)
	draw_colored_polygon(pts, Color.WHITE, uv, PAPER)
	for i in 7:
		var col := Color("#a88f66"); col.a = 0.16 * (1.0 - i / 7.0)
		draw_arc(c, R - 2.0 - i * 2.0, -PI * 0.5, 0.0, 64, col, 2.0)
	draw_arc(c, R - 0.75, -PI * 0.5, 0.0, 64, Color("#a88f66"), 1.5, true)
