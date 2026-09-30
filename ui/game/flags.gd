extends RefCounted
## Small national flags, drawn from the "flag" entries in data/markets.json:
##   type h (horizontal stripes) · plain · nordic (cross) · triangle (stripes + hoist triangle),
##   optional emblem star / star2 / wheel / hammer_sickle (emblem_center: in the middle, else top-left).
## Textures are made once per country and cached (3:2, with a thin dark rim).

const W := 60
const H := 40

static var _cache := {}


static func texture(key: String, f: Dictionary) -> Texture2D:
	if _cache.has(key): return _cache[key]
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var cols: Array = f.get("colors", ["#ffffff"])
	match f.get("type", "h"):
		"plain":
			img.fill(Color(cols[0]))
		"nordic":
			img.fill(Color(cols[0]))
			img.fill_rect(Rect2i(16, 0, 7, H), Color(cols[1]))
			img.fill_rect(Rect2i(0, 16, W, 8), Color(cols[1]))
		_:
			for i in cols.size():
				var y0 := int(round(float(H) * i / cols.size())); var y1 := int(round(float(H) * (i + 1) / cols.size()))
				img.fill_rect(Rect2i(0, y0, W, y1 - y0), Color(cols[i]))
			if f.get("type", "h") == "triangle":
				_poly(img, PackedVector2Array([Vector2(0, 0), Vector2(W * 0.5, H * 0.5), Vector2(0, H)]), Color(f["hoist"]))
	if f.has("emblem"):
		var c := Vector2(W * 0.5, H * 0.5) if f.get("emblem_center", false) else Vector2(10, 9)
		var col := Color(f.get("emblem_color", "#ffd700"))
		match f["emblem"]:
			"star": _poly(img, _star(c, 7.0 if f.get("emblem_center", false) else 5.5), col)
			"star2":
				_poly(img, _star(c - Vector2(9, 0), 5.0), col); _poly(img, _star(c + Vector2(9, 0), 5.0), col)
			"hammer_sickle":        # small star above a sickle and a hammer (top-left)
				_poly(img, _star(Vector2(11, 5), 3.2), col)
				var sc := Vector2(11.5, 15.5)
				for y in H:
					for x in W:
						var q := Vector2(x + 0.5, y + 0.5) - sc
						if q.length() > 3.4 and q.length() < 5.0 and (q.y > -1.0 or q.x > 2.0) and not (q.x < -2.5 and q.y < 0.5): img.set_pixel(x, y, col)
				_poly(img, PackedVector2Array([Vector2(6.5, 19.5), Vector2(8, 21), Vector2(15, 13.5), Vector2(13.5, 12)]), col)
				_poly(img, PackedVector2Array([Vector2(12, 10.5), Vector2(15, 10.5), Vector2(17.5, 13), Vector2(15, 14.5)]), col)
			"wheel":
				for y in H:
					for x in W:
						var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
						if d > 4.2 and d < 6.0: img.set_pixel(x, y, col)
	var rim := Color(0.1, 0.08, 0.06, 0.55)
	for x in W: img.set_pixel(x, 0, rim); img.set_pixel(x, H - 1, rim)
	for y in H: img.set_pixel(0, y, rim); img.set_pixel(W - 1, y, rim)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


## Flag as a UI control (height h, 3:2).
static func rect(key: String, f: Dictionary, h: float = 16.0) -> TextureRect:
	var r := TextureRect.new(); r.texture = texture(key, f)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; r.stretch_mode = TextureRect.STRETCH_SCALE
	r.custom_minimum_size = Vector2(h * 1.5, h); r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func _star(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + i * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.42))
	return pts


static func _poly(img: Image, poly: PackedVector2Array, col: Color) -> void:
	var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
	for p in poly: lo = lo.min(p); hi = hi.max(p)
	for y in range(maxi(0, int(lo.y)), mini(img.get_height(), int(ceil(hi.y)) + 1)):
		for x in range(maxi(0, int(lo.x)), mini(img.get_width(), int(ceil(hi.x)) + 1)):
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), poly): img.set_pixel(x, y, col)
