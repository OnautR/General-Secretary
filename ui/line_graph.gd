
extends Control
## Minimal line graph: one series, auto-scaled, with title and last value.

var title := ""
var values: PackedFloat32Array = []
var color := Color(0.15, 0.35, 0.75)
var fmt := "%.1f"

func _init(t: String = "", c: Color = Color(0.15, 0.35, 0.75), f: String = "%.1f") -> void:
	title = t; color = c; fmt = f
	custom_minimum_size = Vector2(300, 130)

func set_values(v: PackedFloat32Array) -> void:
	values = v
	queue_redraw()

func _draw() -> void:
	var font := get_theme_default_font()
	var r := Rect2(Vector2(40, 22), size - Vector2(50, 36))
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1))
	draw_rect(r, Color(0.85, 0.85, 0.85), false, 1.0)
	var label := title
	if values.size() > 0:
		label += "   " + (fmt % values[values.size() - 1])
	draw_string(font, Vector2(4, 15), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.BLACK)
	if values.size() < 2:
		return
	var lo := values[0]; var hi := values[0]
	for v in values:
		lo = minf(lo, v); hi = maxf(hi, v)
	if is_equal_approx(lo, hi):
		lo -= 1.0; hi += 1.0
	draw_string(font, Vector2(2, r.position.y + 10), fmt % hi, HORIZONTAL_ALIGNMENT_LEFT, 36, 10, Color(0.4, 0.4, 0.4))
	draw_string(font, Vector2(2, r.end.y), fmt % lo, HORIZONTAL_ALIGNMENT_LEFT, 36, 10, Color(0.4, 0.4, 0.4))
	var pts := PackedVector2Array()
	for i in values.size():
		var x := r.position.x + r.size.x * i / float(values.size() - 1)
		var y := r.end.y - r.size.y * (values[i] - lo) / (hi - lo)
		pts.append(Vector2(x, y))
	draw_polyline(pts, color, 2.0, true)
