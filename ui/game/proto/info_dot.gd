extends "res://ui/game/proto/tip_area.gd"
## The little "i": a round gold badge next to a caption that explains it on hover.
## Created with `T.info(text)`; set `builder` for a rich explanation.

const FONT := preload("res://art/fonts/PTSans-Bold.ttf")


func _init(tip: String = "", d: float = 16.0) -> void:
	tooltip_text = tip
	custom_minimum_size = Vector2(d, d); size = custom_minimum_size
	size_flags_vertical = Control.SIZE_SHRINK_CENTER; size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	mouse_filter = Control.MOUSE_FILTER_STOP; mouse_default_cursor_shape = Control.CURSOR_HELP
	mouse_entered.connect(queue_redraw); mouse_exited.connect(queue_redraw)


func _draw() -> void:
	var r := minf(size.x, size.y) * 0.5
	var c := size * 0.5
	var hov := get_global_rect().has_point(get_global_mouse_position())
	draw_circle(c, r, Color("#e3a13a"))
	draw_circle(c, r - 1.3, Color("#ffeabf") if hov else Color("#fde3aa"))
	var fs := int(r * 1.5)
	var w := FONT.get_string_size("i", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(FONT, Vector2(c.x - w * 0.5, c.y + fs * 0.36), "i", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#983a33"))
