extends Control
## Bar from the UI prototype (Vic3 style): dark sunken trough, glossy three-stop fill,
## optional centred text with a shadow. kind: gold (reserves), red (debt), green (employment).

const BOLD_FONT := preload("res://art/fonts/PTSans-Bold.ttf")
const FILLS := {
	"gold": [Color("#f7df95"), Color("#d8a93b"), Color("#a8781c")],
	"red": [Color("#e5705f"), Color("#b8322a"), Color("#7e1712")],
	"green": [Color("#a9d27a"), Color("#6f9f3c"), Color("#4a7524")],
}

var value := 0.0:
	set(v): value = clampf(v, 0.0, 1.0); queue_redraw()
var kind := "gold":
	set(v): kind = v; queue_redraw()
var text := "":
	set(v): text = v; queue_redraw()
var font_size := 17


func _init(k: String = "gold", sz: Vector2 = Vector2(104, 9)) -> void:
	kind = k; custom_minimum_size = sz; size = sz
	mouse_filter = Control.MOUSE_FILTER_PASS


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color("#2a241d"))
	draw_rect(Rect2(1, 1, size.x - 2, minf(3.0, size.y - 2)), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(0, size.y, size.x, 1), Color(1, 1, 1, 0.35))
	var w := (size.x - 2.0) * value
	if w > 0.5:
		var c: Array = FILLS.get(kind, FILLS["gold"])
		var fr := Rect2(1, 1, w, size.y - 2)
		var mid := fr.position.y + fr.size.y * 0.45
		draw_polygon(PackedVector2Array([fr.position, Vector2(fr.end.x, fr.position.y), Vector2(fr.end.x, mid), Vector2(fr.position.x, mid)]),
			PackedColorArray([c[0], c[0], c[1], c[1]]))
		draw_polygon(PackedVector2Array([Vector2(fr.position.x, mid), Vector2(fr.end.x, mid), fr.end, Vector2(fr.position.x, fr.end.y)]),
			PackedColorArray([c[1], c[1], c[2], c[2]]))
		draw_rect(Rect2(fr.position, Vector2(w, 1)), Color(1, 1, 1, 0.45))
		draw_rect(Rect2(fr.end.x - 1, fr.position.y, 1, fr.size.y), Color(0, 0, 0, 0.35))
	draw_rect(r, Color("#14100b"), false, 1.0)
	if text != "":
		var f: Font = BOLD_FONT
		var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var p := Vector2((size.x - tw) * 0.5, (size.y + font_size * 0.72) * 0.5)
		for o in [Vector2(0, 1), Vector2(1, 1), Vector2(-1, 1), Vector2(0, 2)]:
			draw_string(f, p + o, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0, 0, 0, 0.55))
		draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("#fffaf0"))
