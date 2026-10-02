extends RefCounted
## Small national flags, drawn in code from the "flag" entries in data/markets.json:
##   type  h (horizontal stripes) · plain · nordic (cross) · triangle (stripes + hoist triangle)
##   emblem star · star_yu (gold-edged red star) · star2 · wheel · hammer_sickle (Soviet canton) ·
##          eagle (Federal eagle shield) · gdr (hammer, compass and rye wreath) · pl_eagle (white eagle
##          on a red shield) · cs_lion (Czechoslovak lion arms with star) · hu_kadar (Hungarian arms
##          of 1957: shield in a wheat wreath under a red star); emblem_center: middle, else canton
## Shapes are given in flag units (height = 1, width = 1.5), drawn 4× larger and scaled down, so
## small emblems stay smooth. Textures are cached per key (3:2, 90×60, thin dark rim).

const W := 90
const H := 60
const SS := 4                       # supersampling
## The GDR itself (map origin, not a trading partner).
const GDR := {"type": "h", "colors": ["#000000", "#dd0000", "#ffce00"], "emblem": "gdr"}

static var _cache := {}


static func texture(key: String, f: Dictionary) -> Texture2D:
	if _cache.has(key): return _cache[key]
	var img := Image.create(W * SS, H * SS, false, Image.FORMAT_RGBA8)
	var cols: Array = f.get("colors", ["#ffffff"])
	match f.get("type", "h"):
		"plain":
			img.fill(Color(cols[0]))
		"nordic":
			img.fill(Color(cols[0]))
			_rect(img, Rect2(0.36, 0.0, 0.18, 1.0), Color(cols[1]))
			_rect(img, Rect2(0.0, 0.41, 1.5, 0.18), Color(cols[1]))
		_:
			for i in cols.size():
				_rect(img, Rect2(0.0, float(i) / cols.size(), 1.5, 1.0 / cols.size() + 0.01), Color(cols[i]))
			if f.get("type", "h") == "triangle":
				_fill(img, [Vector2(0, 0), Vector2(0.75, 0.5), Vector2(0, 1)], Color(f["hoist"]))
	if f.has("emblem"): _emblem(img, f)
	img.resize(W, H, Image.INTERPOLATE_LANCZOS)
	var rim := Color(0.1, 0.08, 0.06, 0.6)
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


# ---------------- emblems (flag units) ----------------
static func _emblem(img: Image, f: Dictionary) -> void:
	var centre: bool = f.get("emblem_center", false)
	var c := Vector2(0.75, 0.5) if centre else Vector2(0.25, 0.25)
	var col := Color(f.get("emblem_color", "#ffd700"))
	match f["emblem"]:
		"star": _fill(img, _star(c, 0.2 if centre else 0.15), col)
		"star_yu":
			_fill(img, _star(c, 0.24), Color("#ffce00")); _fill(img, _star(c, 0.205), Color("#de0000"))
		"pl_eagle": _pl_eagle(img)
		"cs_lion": _cs_lion(img)
		"hu_kadar": _hu_kadar(img)
		"star2":
			_fill(img, _star(c - Vector2(0.24, 0), 0.13), col); _fill(img, _star(c + Vector2(0.24, 0), 0.13), col)
		"wheel":
			_ring(img, c, 0.12, 0.155, col)
			_disc(img, c, 0.03, col)
			for i in 12:
				var d := Vector2.from_angle(TAU * i / 12.0)
				_fill(img, _seg(c + d * 0.03, c + d * 0.125, 0.012), col)
		"hammer_sickle": _hammer_sickle(img, col)
		"eagle": _eagle(img)
		"gdr": _gdr(img)


## Soviet canton: outlined star above a crossed hammer and sickle.
static func _hammer_sickle(img: Image, col: Color) -> void:
	var bg := img.get_pixel(1, 1)
	_fill(img, _star(Vector2(0.27, 0.12), 0.075), col)
	_fill(img, _star(Vector2(0.27, 0.125), 0.042), bg)
	# sickle: a crescent blade opening to the upper right, handle to the lower left
	var sc := Vector2(0.27, 0.36)
	_fill(img, _arc_band(sc, 0.105, 0.145, deg_to_rad(-35.0), deg_to_rad(215.0)), col)
	_fill(img, _seg(sc + Vector2.from_angle(deg_to_rad(215.0)) * 0.125, Vector2(0.13, 0.5), 0.042), col)
	# hammer: handle from lower right to upper left, head across its upper end
	var a := Vector2(0.39, 0.5); var b := Vector2(0.2, 0.27)
	_fill(img, _seg(a, b, 0.04), col)
	var dir := (b - a).normalized(); var n := Vector2(-dir.y, dir.x)
	_fill(img, _seg(b - n * 0.075, b + n * 0.06, 0.07), col)


## Federal eagle: black eagle on a gold shield across the stripes (Bundesdienstflagge).
static func _eagle(img: Image) -> void:
	var gold := Color("#ffce00"); var black := Color("#000000"); var red := Color("#dd0000")
	var shield := [Vector2(0.5, 0.18), Vector2(1.0, 0.18), Vector2(1.0, 0.56), Vector2(0.97, 0.68),
		Vector2(0.9, 0.77), Vector2(0.75, 0.84), Vector2(0.6, 0.77), Vector2(0.53, 0.68), Vector2(0.5, 0.56)]
	_fill(img, _grow(shield, 0.025), black)
	_fill(img, shield, gold)
	_fill(img, [Vector2(0.71, 0.33), Vector2(0.79, 0.33), Vector2(0.81, 0.58), Vector2(0.75, 0.7), Vector2(0.69, 0.58)], black)
	_disc(img, Vector2(0.75, 0.29), 0.045, black)
	_fill(img, [Vector2(0.77, 0.28), Vector2(0.82, 0.3), Vector2(0.78, 0.31)], red)
	for s in [-1.0, 1.0]:
		var w := [Vector2(0.75 + s * 0.04, 0.36), Vector2(0.75 + s * 0.23, 0.25), Vector2(0.75 + s * 0.22, 0.34),
			Vector2(0.75 + s * 0.21, 0.42), Vector2(0.75 + s * 0.18, 0.5), Vector2(0.75 + s * 0.13, 0.56), Vector2(0.75 + s * 0.05, 0.55)]
		_fill(img, w, black)
		_fill(img, _seg(Vector2(0.75 + s * 0.04, 0.66), Vector2(0.75 + s * 0.08, 0.72), 0.03), red)
	_fill(img, [Vector2(0.7, 0.68), Vector2(0.8, 0.68), Vector2(0.75, 0.76)], black)


## GDR emblem: hammer and compass in a wreath of rye (gold), in the middle of the flag.
static func _gdr(img: Image) -> void:
	var gold := Color("#ffce00"); var edge := Color("#6b4b00")
	var c := Vector2(0.75, 0.5)
	for s in [-1.0, 1.0]:                       # wreath: two arcs of ears, open at the top
		for i in 9:
			var ang := deg_to_rad(90.0 + s * (20.0 + i * 16.0))
			var p := c + Vector2.from_angle(ang) * 0.3
			_fill(img, _ellipse(p + Vector2.from_angle(ang) * 0.02, 0.058, 0.027, ang + PI / 2.0 + s * 0.5), gold)
		_fill(img, _arc_band(c, 0.255, 0.275, deg_to_rad(90.0 + minf(s * 20.0, s * 150.0)), deg_to_rad(90.0 + maxf(s * 20.0, s * 150.0))), edge)
	_rect(img, Rect2(0.66, 0.74, 0.18, 0.05), Color("#dd0000"))            # ribbon
	# compass: legs from the apex, then the hammer across
	_disc(img, Vector2(0.75, 0.28), 0.045, gold)
	_fill(img, _seg(Vector2(0.75, 0.28), Vector2(0.61, 0.66), 0.055), gold)
	_fill(img, _seg(Vector2(0.75, 0.28), Vector2(0.89, 0.66), 0.055), gold)
	_fill(img, _seg(Vector2(0.75, 0.42), Vector2(0.75, 0.7), 0.05), gold)
	_rect(img, Rect2(0.66, 0.37, 0.18, 0.08), gold)


## Polish People's Republic: white crownless eagle on a red shield, in the white stripe.
static func _pl_eagle(img: Image) -> void:
	var red := Color("#dc143c"); var white := Color("#ffffff"); var gold := Color("#e8b400")
	var shield := [Vector2(0.6, 0.05), Vector2(0.9, 0.05), Vector2(0.9, 0.33), Vector2(0.86, 0.41), Vector2(0.75, 0.47),
		Vector2(0.64, 0.41), Vector2(0.6, 0.33)]
	_fill(img, _grow(shield, 0.018), Color("#7a0c1e"))
	_fill(img, shield, red)
	var c := Vector2(0.75, 0.24)
	_fill(img, [c + Vector2(-0.03, -0.09), c + Vector2(0.03, -0.09), c + Vector2(0.035, 0.08), c + Vector2(0.0, 0.12), c + Vector2(-0.035, 0.08)], white)
	_disc(img, c + Vector2(0.0, -0.115), 0.028, white)
	_fill(img, [c + Vector2(0.02, -0.125), c + Vector2(0.055, -0.11), c + Vector2(0.025, -0.1)], gold)
	for sd in [-1.0, 1.0]:
		_fill(img, [c + Vector2(sd * 0.025, -0.07), c + Vector2(sd * 0.13, -0.13), c + Vector2(sd * 0.14, -0.04),
			c + Vector2(sd * 0.11, 0.03), c + Vector2(sd * 0.06, 0.07), c + Vector2(sd * 0.02, 0.05)], white)
		_fill(img, _seg(c + Vector2(sd * 0.02, 0.09), c + Vector2(sd * 0.05, 0.14), 0.02), gold)
	_fill(img, [c + Vector2(-0.04, 0.1), c + Vector2(0.04, 0.1), c + Vector2(0.0, 0.17)], white)


## Czechoslovak arms (1960): white double-tailed lion on a red shield, red star above, Slovak shield on its chest.
static func _cs_lion(img: Image) -> void:
	var red := Color("#d7141a"); var white := Color("#ffffff"); var gold := Color("#ffce00"); var blue := Color("#11457e")
	var shield := [Vector2(1.06, 0.07), Vector2(1.34, 0.07), Vector2(1.34, 0.3), Vector2(1.2, 0.47), Vector2(1.06, 0.3)]
	_fill(img, _grow(shield, 0.016), Color("#6b0a0d"))
	_fill(img, shield, red)
	_fill(img, _star(Vector2(1.2, 0.12), 0.05), gold); _fill(img, _star(Vector2(1.2, 0.122), 0.03), red)
	_fill(img, [Vector2(1.14, 0.22), Vector2(1.2, 0.18), Vector2(1.25, 0.22), Vector2(1.24, 0.34), Vector2(1.16, 0.36), Vector2(1.13, 0.3)], white)
	_disc(img, Vector2(1.16, 0.2), 0.035, white)                                          # head
	_fill(img, _seg(Vector2(1.12, 0.24), Vector2(1.09, 0.18), 0.022), white)              # raised paws
	_fill(img, _seg(Vector2(1.15, 0.27), Vector2(1.1, 0.24), 0.02), white)
	_fill(img, _seg(Vector2(1.17, 0.35), Vector2(1.14, 0.41), 0.022), white)              # legs
	_fill(img, _seg(Vector2(1.22, 0.35), Vector2(1.24, 0.41), 0.022), white)
	_fill(img, _seg(Vector2(1.24, 0.3), Vector2(1.3, 0.2), 0.016), white)                 # the two tails
	_fill(img, _seg(Vector2(1.25, 0.32), Vector2(1.31, 0.27), 0.016), white)
	_fill(img, [Vector2(1.175, 0.25), Vector2(1.225, 0.25), Vector2(1.225, 0.29), Vector2(1.2, 0.31), Vector2(1.175, 0.29)], blue)
	_fill(img, [Vector2(1.18, 0.29), Vector2(1.2, 0.265), Vector2(1.22, 0.29)], white)


## Hungarian arms of 1957: red–white bars and the tricolour on a shield, wheat wreath, red star with rays.
static func _hu_kadar(img: Image) -> void:
	var gold := Color("#e8b400"); var red := Color("#ce2939"); var white := Color("#ffffff"); var green := Color("#477050")
	var c := Vector2(0.75, 0.52)
	_fill(img, _ellipse(c + Vector2(0, -0.01), 0.2, 0.25, 0.0), Color("#8fb8e0"))          # sky-blue field
	for sd in [-1.0, 1.0]:
		for i in 7:
			var ang := deg_to_rad(90.0 + sd * (25.0 + i * 20.0))
			var p := c + Vector2.from_angle(ang) * Vector2(0.21, 0.26)
			_fill(img, _ellipse(p, 0.045, 0.02, ang + PI / 2.0 + sd * 0.5), gold)
	var sh := [Vector2(0.67, 0.38), Vector2(0.83, 0.38), Vector2(0.83, 0.56), Vector2(0.75, 0.66), Vector2(0.67, 0.56)]
	_fill(img, _grow(sh, 0.012), Color("#3a2a00"))
	_fill(img, sh, red)
	for i in 3: _rect(img, Rect2(0.67, 0.4 + i * 0.07, 0.08, 0.03), white)                # Árpád stripes
	_rect(img, Rect2(0.75, 0.38, 0.08, 0.1), red); _rect(img, Rect2(0.75, 0.48, 0.08, 0.06), white)
	_fill(img, [Vector2(0.75, 0.54), Vector2(0.83, 0.54), Vector2(0.83, 0.56), Vector2(0.75, 0.66)], green)
	for i in 9:                                                                             # star with rays
		var d := Vector2.from_angle(-PI / 2.0 + (i - 4) * 0.28)
		_fill(img, _seg(Vector2(0.75, 0.25) + d * 0.04, Vector2(0.75, 0.25) + d * 0.1, 0.012), gold)
	_fill(img, _star(Vector2(0.75, 0.25), 0.065), red)


# ---------------- rasteriser ----------------
static func _px(p: Vector2) -> Vector2:
	return p * float(H * SS)


static func _rect(img: Image, r: Rect2, col: Color) -> void:
	var a := _px(r.position); var b := _px(r.end)
	img.fill_rect(Rect2i(int(a.x), int(a.y), int(ceil(b.x - a.x)), int(ceil(b.y - a.y))).intersection(Rect2i(0, 0, img.get_width(), img.get_height())), col)


static func _fill(img: Image, poly_units: Array, col: Color) -> void:
	var poly := PackedVector2Array()
	for p in poly_units: poly.append(_px(p))
	var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
	for p in poly: lo = lo.min(p); hi = hi.max(p)
	for y in range(maxi(0, int(lo.y)), mini(img.get_height(), int(ceil(hi.y)) + 1)):
		for x in range(maxi(0, int(lo.x)), mini(img.get_width(), int(ceil(hi.x)) + 1)):
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), poly): img.set_pixel(x, y, col)


static func _disc(img: Image, c: Vector2, r: float, col: Color) -> void:
	_fill(img, _ellipse(c, r, r, 0.0), col)


static func _ring(img: Image, c: Vector2, r0: float, r1: float, col: Color) -> void:
	_fill(img, _arc_band(c, r0, r1, 0.0, PI * 0.999), col)
	_fill(img, _arc_band(c, r0, r1, PI, TAU * 0.9995), col)


static func _star(c: Vector2, r: float) -> Array:
	var pts := []
	for i in 10:
		var a := -PI / 2.0 + i * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.4))
	return pts


static func _ellipse(c: Vector2, rx: float, ry: float, rot: float) -> Array:
	var pts := []
	for i in 24:
		pts.append(c + Vector2(cos(TAU * i / 24.0) * rx, sin(TAU * i / 24.0) * ry).rotated(rot))
	return pts


## Band between radii r0 and r1 from angle a0 to a1 (radians, y down).
static func _arc_band(c: Vector2, r0: float, r1: float, a0: float, a1: float) -> Array:
	var outer := []; var inner := []
	for i in 25:
		var a := lerpf(a0, a1, i / 24.0)
		outer.append(c + Vector2.from_angle(a) * r1); inner.push_front(c + Vector2.from_angle(a) * r0)
	return outer + inner


## Thick line from a to b (width w).
static func _seg(a: Vector2, b: Vector2, w: float) -> Array:
	var n := (b - a).normalized().orthogonal() * w * 0.5
	return [a + n, b + n, b - n, a - n]


## Polygon pushed outwards from its centre (outline).
static func _grow(poly: Array, d: float) -> Array:
	var c := Vector2.ZERO
	for p in poly: c += p
	c /= poly.size()
	var out := []
	for p in poly: out.append(p + (p - c).normalized() * d)
	return out
