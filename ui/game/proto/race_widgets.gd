extends RefCounted
## Drawn pieces of the race-with-the-West screen: medal discs, the big rank badge, the GDR–FRG duel bar,
## the prestige gauge, trophy badges, flags and count-up numbers. All static; each returns a Control.

const T := preload("res://ui/game/game_theme.gd")
const Flag := preload("res://ui/game/proto/flag.gd")
const GDR_COL := Color("#c0392b")
const FRG_COL := Color("#1f5fa8")
const MEDALS := [[Color("#f1c24b"), Color("#9c6a14")], [Color("#d3d6db"), Color("#7d838c")], [Color("#d08f52"), Color("#7c4a1e")]]


## Disc for a rank: gold, silver, bronze for 1–3, paper with a red rim otherwise.
static func draw_medal(ci: CanvasItem, c: Vector2, r: float, rank: int, text: String, size: int) -> void:
	var fill := T.PAPER_DARK; var rim := T.RULE; var ink := T.INK
	if rank >= 1 and rank <= 3:
		fill = MEDALS[rank - 1][0]; rim = MEDALS[rank - 1][1]; ink = Color("#3b2a10")
	ci.draw_circle(c + Vector2(0, 2), r, Color(0, 0, 0, 0.2))
	ci.draw_circle(c, r, rim)
	ci.draw_circle(c, r * 0.86, fill)
	if rank >= 1 and rank <= 3:
		ci.draw_arc(c, r * 0.7, 0, TAU, 32, Color(1, 1, 1, 0.35), 1.2, true)
		ci.draw_circle(c + Vector2(-r * 0.32, -r * 0.36), r * 0.18, Color(1, 1, 1, 0.45))
	var f: Font = T.font("head")
	ci.draw_string(f, c + Vector2(-r, size * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, size, ink)


static func medal(rank: int, d: float, text: String = "") -> Control:
	var c := Control.new(); c.custom_minimum_size = Vector2(d, d); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if text == "": text = str(rank)
	c.draw.connect(func(): draw_medal(c, Vector2(d, d) * 0.5, d * 0.5 - 1.0, rank, text, int(d * 0.42)))
	return c


static func flag(spec: Dictionary, w: float, h: float) -> Control:
	var c := Control.new(); c.custom_minimum_size = Vector2(w, h); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func(): Flag.draw(c, Rect2(Vector2.ZERO, Vector2(w, h)), spec))
	return c


## The overall rank: a big medal with a ribbon that pops in.
static func rank_badge(rank: int, of: int, d: float) -> Control:
	var c := Control.new(); c.custom_minimum_size = Vector2(d, d * 1.25); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_meta("scale", 0.6)
	c.draw.connect(func():
		var s: float = c.get_meta("scale")
		var ctr := Vector2(c.size.x * 0.5, d * 0.5)
		var rib := GDR_COL if rank > 3 else Color("#1f5fa8")
		c.draw_colored_polygon(PackedVector2Array([ctr + Vector2(-d * 0.3, 0), ctr + Vector2(-d * 0.05, 0), ctr + Vector2(-d * 0.14, d * 0.72), ctr + Vector2(-d * 0.26, d * 0.62), ctr + Vector2(-d * 0.38, d * 0.72)]), rib.darkened(0.15))
		c.draw_colored_polygon(PackedVector2Array([ctr + Vector2(d * 0.3, 0), ctr + Vector2(d * 0.05, 0), ctr + Vector2(d * 0.14, d * 0.72), ctr + Vector2(d * 0.26, d * 0.62), ctr + Vector2(d * 0.38, d * 0.72)]), rib)
		c.draw_set_transform(ctr, 0.0, Vector2(s, s))
		draw_medal(c, Vector2.ZERO, d * 0.42, rank, "#%d" % rank, int(d * 0.3))
		c.draw_string(T.font("bold"), Vector2(-d * 0.42, d * 0.3), "of %d" % of, HORIZONTAL_ALIGNMENT_CENTER, d * 0.84, int(d * 0.1), Color("#3b2a10") if rank <= 3 else T.MUTED)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE))
	c.ready.connect(func():
		var tw := c.create_tween()
		tw.tween_method(func(v): c.set_meta("scale", v); c.queue_redraw(), 0.6, 1.0, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	return c


## The duel with the Federal Republic: one segment per category, red = ours, blue = theirs.
static func duel_bar(cats: Array, duel: Dictionary, w: float) -> Control:
	var c := Control.new(); c.custom_minimum_size = Vector2(w, 52); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var n := cats.size()
		var gap := 4.0
		var sw := (c.size.x - gap * (n - 1)) / n
		for i in n:
			var won: bool = duel.get(cats[i]["id"], false)
			var r := Rect2(i * (sw + gap), 0, sw, 30)
			var col := GDR_COL if won else FRG_COL
			c.draw_rect(r, col)
			c.draw_rect(Rect2(r.position, Vector2(r.size.x, 9)), Color(1, 1, 1, 0.16))
			c.draw_string(T.font("bold"), r.position + Vector2(0, 21), ("GDR" if won else "FRG"), HORIZONTAL_ALIGNMENT_CENTER, sw, 13, T.CREAM)
			c.draw_string(T.font("body"), r.position + Vector2(0, 46), str(cats[i]["short"]), HORIZONTAL_ALIGNMENT_CENTER, sw, 12, T.MUTED))
	return c


## Prestige gauge: a half dial from −30 to +30 with a needle that swings in.
static func gauge(value: float, d: float) -> Control:
	var c := Control.new(); c.custom_minimum_size = Vector2(d, d * 0.62); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_meta("v", 0.0)
	c.draw.connect(func():
		var ctr := Vector2(c.size.x * 0.5, d * 0.54)
		var r := d * 0.44
		var segs := 40
		for i in segs:
			var a0 := PI + PI * i / segs; var a1 := PI + PI * (i + 1) / segs
			var t := (float(i) + 0.5) / segs
			var col := FRG_COL.lerp(T.PAPER_LINE, clampf(t * 2.0, 0, 1)) if t < 0.5 else T.PAPER_LINE.lerp(GDR_COL, clampf(t * 2.0 - 1.0, 0, 1))
			c.draw_arc(ctr, r, a0, a1 + 0.01, 3, col, d * 0.09, true)
		for k in [-30, -15, 0, 15, 30]:
			var a := PI + PI * (float(k) + 30.0) / 60.0
			c.draw_line(ctr + Vector2(cos(a), sin(a)) * (r - d * 0.07), ctr + Vector2(cos(a), sin(a)) * (r - d * 0.11), T.MUTED, 1.5)
		var v: float = clampf(float(c.get_meta("v")), -30.0, 30.0)
		var an := PI + PI * (v + 30.0) / 60.0
		c.draw_line(ctr, ctr + Vector2(cos(an), sin(an)) * (r - d * 0.04), T.INK, 3.0, true)
		c.draw_circle(ctr, d * 0.045, T.INK)
		c.draw_string(T.font("body"), ctr + Vector2(-r - 10, 16), "behind", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, T.MUTED)
		c.draw_string(T.font("body"), ctr + Vector2(r - 34, 16), "ahead", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, T.MUTED))
	c.ready.connect(func():
		var tw := c.create_tween()
		tw.tween_method(func(x): c.set_meta("v", x); c.queue_redraw(), 0.0, value, 0.9).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT))
	return c


## Trophy: a gold disc with the cup and sparkles once won, a grey ghost before.
static func trophy(won: bool, d: float) -> Control:
	var c := Control.new(); c.custom_minimum_size = Vector2(d, d); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = T.icon_texture("trophy")
	c.draw.connect(func():
		var ctr := Vector2(d, d) * 0.5
		if won:
			c.draw_circle(ctr, d * 0.5, Color(1.0, 0.8, 0.3, 0.25))
			c.draw_circle(ctr, d * 0.44, MEDALS[0][1])
			c.draw_circle(ctr, d * 0.39, MEDALS[0][0])
			c.draw_circle(ctr + Vector2(-d * 0.14, -d * 0.16), d * 0.08, Color(1, 1, 1, 0.5))
			for p in [Vector2(0.86, 0.14), Vector2(0.12, 0.8), Vector2(0.9, 0.72)]:
				var s: Vector2 = ctr * 2.0 * p
				c.draw_line(s + Vector2(-d * 0.06, 0), s + Vector2(d * 0.06, 0), Color(1, 0.95, 0.7), 2.0)
				c.draw_line(s + Vector2(0, -d * 0.06), s + Vector2(0, d * 0.06), Color(1, 0.95, 0.7), 2.0)
		else:
			c.draw_circle(ctr, d * 0.42, Color(T.PAPER_LINE, 0.55))
		if tex != null:
			var m := Color(1, 1, 1, 1) if won else Color(1, 1, 1, 0.3)
			c.draw_texture_rect(tex, Rect2(ctr - Vector2(d, d) * 0.26, Vector2(d, d) * 0.52), false, m))
	return c


## A label that counts up to its value when it appears.
static func count_up(text_fmt: String, to: float, size: int, col: Color, font_kind: String = "head") -> Label:
	var l := Label.new(); l.add_theme_font_override("font", T.font(font_kind)); l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col); l.text = text_fmt % to
	l.ready.connect(func():
		var tw := l.create_tween()
		tw.tween_method(func(v): l.text = text_fmt % v, 0.0, to, 0.8).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT))
	return l
