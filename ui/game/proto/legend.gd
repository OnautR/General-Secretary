extends Control
## Map legend of the prototype: 14 swatches from low to high with the end values below;
## categorical modes show one swatch per category with its name.

const BODY_FONT := preload("res://art/fonts/PTSans-Regular.ttf")

var data: Dictionary = {}


func set_legend(lg: Dictionary) -> void:
	data = lg; queue_redraw()


func _draw() -> void:
	var f: Font = BODY_FONT
	var ink := Color("#5a4f40")
	if data.has("categories"):
		var x := 0.0; var y := 0.0
		for k in data["categories"]:
			var name: String = str(k).capitalize()
			var w := 14.0 + f.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10.0
			if x + w > size.x and x > 0.0: x = 0.0; y += 16.0
			draw_rect(Rect2(x, y + 2, 10, 10), Color(data["categories"][k]))
			draw_rect(Rect2(x, y + 2, 10, 10), Color("#8a7a5c"), false, 0.5)
			draw_string(f, Vector2(x + 14, y + 11), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
			x += w
		return
	if not data.has("colors"): return
	var c0: Color = data["colors"][0]; var c1: Color = data["colors"][1]
	var n := 14; var sw := 17.0
	var x0 := size.x - n * sw
	for i in n:
		draw_rect(Rect2(x0 + i * sw, 0, sw, 12), c0.lerp(c1, i / float(n - 1)))
	draw_rect(Rect2(x0, 0, n * sw, 12), Color("#8a7a5c"), false, 0.5)
	draw_string(f, Vector2(x0, 27), str(data["min_label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
	var mx: String = str(data["max_label"])
	draw_string(f, Vector2(size.x - f.get_string_size(mx, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x, 27), mx, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
