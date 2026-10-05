extends RefCounted
## Small national flags drawn from data/race.json ("flag": {type, colors, emblem}).
## Types: h (horizontal stripes), v (vertical stripes), nordic (cross), usa, gbr, csr, sun.


static func draw(ci: CanvasItem, r: Rect2, spec: Dictionary) -> void:
	var cols := []
	for c in spec.get("colors", ["#888888"]): cols.append(Color(c))
	match str(spec.get("type", "h")):
		"h":
			var h := r.size.y / cols.size()
			for i in cols.size(): ci.draw_rect(Rect2(r.position + Vector2(0, h * i), Vector2(r.size.x, h + 0.5)), cols[i])
		"v":
			var w := r.size.x / cols.size()
			for i in cols.size(): ci.draw_rect(Rect2(r.position + Vector2(w * i, 0), Vector2(w + 0.5, r.size.y)), cols[i])
		"nordic":
			ci.draw_rect(r, cols[0])
			var t := r.size.y * 0.22
			ci.draw_rect(Rect2(r.position + Vector2(r.size.x * 0.32, 0), Vector2(t, r.size.y)), cols[1])
			ci.draw_rect(Rect2(r.position + Vector2(0, (r.size.y - t) * 0.5), Vector2(r.size.x, t)), cols[1])
		"usa":
			var sh := r.size.y / 7.0
			for i in 7: ci.draw_rect(Rect2(r.position + Vector2(0, sh * i), Vector2(r.size.x, sh + 0.5)), cols[0] if i % 2 == 0 else cols[1])
			ci.draw_rect(Rect2(r.position, Vector2(r.size.x * 0.42, sh * 4)), cols[2])
		"gbr":
			ci.draw_rect(r, cols[0])
			ci.draw_line(r.position, r.end, cols[1], r.size.y * 0.2)
			ci.draw_line(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), cols[1], r.size.y * 0.2)
			var t := r.size.y * 0.3
			ci.draw_rect(Rect2(r.position + Vector2((r.size.x - t) * 0.5, 0), Vector2(t, r.size.y)), cols[1])
			ci.draw_rect(Rect2(r.position + Vector2(0, (r.size.y - t) * 0.5), Vector2(r.size.x, t)), cols[1])
			ci.draw_rect(Rect2(r.position + Vector2((r.size.x - t * 0.55) * 0.5, 0), Vector2(t * 0.55, r.size.y)), cols[2])
			ci.draw_rect(Rect2(r.position + Vector2(0, (r.size.y - t * 0.55) * 0.5), Vector2(r.size.x, t * 0.55)), cols[2])
		"csr":
			ci.draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.5)), cols[0])
			ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.5), Vector2(r.size.x, r.size.y * 0.5)), cols[1])
			ci.draw_colored_polygon(PackedVector2Array([r.position, Vector2(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5),
				Vector2(r.position.x, r.end.y)]), cols[2])
		"sun":
			ci.draw_rect(r, cols[0])
			ci.draw_circle(r.position + Vector2(r.size.x * 0.2, r.size.y * 0.28), r.size.y * 0.1, cols[1])
	if spec.has("emblem"):
		ci.draw_circle(r.get_center(), r.size.y * 0.2, Color(spec["emblem"]))
		ci.draw_arc(r.get_center(), r.size.y * 0.2, 0, TAU, 16, Color(0, 0, 0, 0.35), 1.0, true)
	ci.draw_rect(r, Color(0, 0, 0, 0.35), false, 1.0)
