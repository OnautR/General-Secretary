extends StyleBox
## Field / tab / button box from the UI prototype: flat fill, 1.2 px border and a
## white highlight line along the inner top edge.

var bg := Color("#f6ecd9")
var border := Color("#cdbb99")
var border_width := 1.2
var highlight := Color(1, 1, 1, 0.45)
var radius := 0.0


func _init(fill: Color = Color("#f6ecd9"), line: Color = Color("#cdbb99"), margin_x: float = 10.0, margin_y: float = 3.0) -> void:
	bg = fill; border = line
	content_margin_left = margin_x; content_margin_right = margin_x
	content_margin_top = margin_y; content_margin_bottom = margin_y


func _draw(ci: RID, rect: Rect2) -> void:
	RenderingServer.canvas_item_add_rect(ci, rect, bg)
	if highlight.a > 0.0:
		RenderingServer.canvas_item_add_rect(ci, Rect2(rect.position + Vector2(1, 1), Vector2(rect.size.x - 2, 2)), highlight)
	if border_width > 0.0:
		var r := rect.grow(-border_width * 0.5)
		RenderingServer.canvas_item_add_polyline(ci, PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]), PackedColorArray([border]), border_width)
