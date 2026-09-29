extends StyleBox
## Paper panel from the UI prototype: tiled paper texture, slightly ragged edges,
## hard drop shadow (2 px / 4 px), 1 px rim and a soft inner glow.
## Used for bars, menus, windows, notification cards and tooltips (never the map).

const PAPER := preload("res://art/ui/paper.jpg")
const TILE := 512.0

var jitter := 0.8                 # max inward offset of the ragged edge (px)
var step := 22.0                  # distance between edge points (px)
var ragged_bottom := Vector2.ZERO # top bar: bottom edge between size.y - x and size.y - y (px)
var shadow := Vector2(2, 4)
var shadow_color := Color(70 / 255.0, 52 / 255.0, 32 / 255.0, 0.32)
var rim := Color("#a88f66")
var rim_width := 1.0
var glow := true
var only_bottom := false          # top bar: only the bottom edge is ragged


func _init(margin: float = 14.0) -> void:
	set_content_margin_all(margin)


func _outline(r: Rect2) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(r.size.x * 7.0 + r.size.y * 131.0)
	var pts := PackedVector2Array()
	var x0 := r.position.x; var y0 := r.position.y; var x1 := r.end.x; var y1 := r.end.y
	if only_bottom:
		pts.append(Vector2(x0, y0)); pts.append(Vector2(x1, y0))
		var x := x1
		while x > x0:
			pts.append(Vector2(x, y1 - rng.randf_range(ragged_bottom.y, ragged_bottom.x)))
			x -= 12.0
		pts.append(Vector2(x0, y1 - ragged_bottom.x))
		return pts
	var x := x0
	while x < x1 - 1.0:
		pts.append(Vector2(x, y0 + rng.randf() * jitter)); x += step
	var y := y0
	while y < y1 - 1.0:
		pts.append(Vector2(x1 - rng.randf() * jitter, y)); y += step
	x = x1
	while x > x0 + 1.0:
		pts.append(Vector2(x, y1 - rng.randf() * jitter)); x -= step
	y = y1
	while y > y0 + 1.0:
		pts.append(Vector2(x0 + rng.randf() * jitter, y)); y -= step
	return pts


func _draw(ci: RID, rect: Rect2) -> void:
	var pts := _outline(rect)
	if shadow != Vector2.ZERO:
		var sh := PackedVector2Array()
		for p in pts: sh.append(p + shadow)
		RenderingServer.canvas_item_add_polygon(ci, sh, PackedColorArray([shadow_color]))
	RenderingServer.canvas_item_set_default_texture_repeat(ci, RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_ENABLED)
	var uv := PackedVector2Array()
	for p in pts: uv.append(p / TILE)
	RenderingServer.canvas_item_add_polygon(ci, pts, PackedColorArray([Color.WHITE]), uv, PAPER.get_rid())
	if glow:
		for i in 6:
			var c := rim; c.a = 0.16 * (1.0 - i / 6.0)
			var rr := rect.grow(-1.0 - i * 2.0)
			if rr.size.x < 4 or rr.size.y < 4: break
			if only_bottom:
				RenderingServer.canvas_item_add_line(ci, Vector2(rr.position.x, rr.end.y - 3), Vector2(rr.end.x, rr.end.y - 3), c, 2.0)
			else:
				RenderingServer.canvas_item_add_polyline(ci, PackedVector2Array([rr.position, Vector2(rr.end.x, rr.position.y), rr.end, Vector2(rr.position.x, rr.end.y), rr.position]), PackedColorArray([c]), 2.0)
	if rim_width > 0.0:
		if only_bottom:
			var bl := PackedVector2Array()
			for i in range(2, pts.size()): bl.append(pts[i] - Vector2(0, 0.5))
			RenderingServer.canvas_item_add_polyline(ci, bl, PackedColorArray([rim]), rim_width, true)
		else:
			var loop := pts.duplicate(); loop.append(pts[0])
			RenderingServer.canvas_item_add_polyline(ci, loop, PackedColorArray([rim]), rim_width, true)
