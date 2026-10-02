extends Node2D
## Trade routes on the Europe map (shown while the Trade panel is open): a curved, dashed,
## glowing line from East Berlin to each partner's capital, coloured by bloc.
##   idle partner        – faint, still dashes
##   traded this / last year – brighter; the dashes flow towards the GDR for imports, away for exports
##   focus (hovered in the panel) – full strength, wider glow
##   trade value (this + last year, roubles at compare_vm_per_xtr) – wider lines and up to four parallel
##   lanes fanning out between Berlin and the partner (VALUE_LANES)
## Capitals outside the view end at the view edge with an arrow and the name ("→ Moscow").
## Line widths and labels are in screen pixels, so they look the same at every zoom.

const Flags := preload("res://ui/game/flags.gd")
const T := preload("res://ui/game/game_theme.gd")
const BERLIN := [13.40, 52.52]
# bloc colours: [core, glow]
const COLORS := {"WEST": [Color("#ffe08a"), Color("#ffb300")], "EAST": [Color("#fff1dc"), Color("#ff5236")],
	"THIRD": [Color("#d6fff3"), Color("#18b894")]}
const DASH := 22.0
const GAP := 13.0
const SPEED := 34.0             # px per second along the route
const VALUE_LANES := [0.15, 0.5, 1.2]   # VM-equivalent traded for a 2nd, 3rd, 4th lane
const LANE_BOW := 0.07          # extra bow per lane (fraction of the route length)

var view                        # map_view.gd
var active := false
var focus := ""                 # country id highlighted from the Trade panel
var left_inset := 0.0           # screen px covered by the side panel on the left
var partners: Array = []
var _t := 0.0
var _bottom := 0.0              # lowest y a label may reach (world)
var _labels: Array = []         # label rects placed this frame (world), to keep names apart


func refresh() -> void:
	if active and view != null: partners = view.game.trade_partners()
	queue_redraw()


func set_active(on: bool, inset: float = 0.0) -> void:
	active = on; left_inset = inset
	if not on: focus = ""
	refresh()


func set_focus(id: String) -> void:
	if id == focus: return
	focus = id; queue_redraw()


func _process(delta: float) -> void:
	if active:
		_t += delta; queue_redraw()


func _draw() -> void:
	if not active or partners.is_empty(): return
	var fade := smoothstep(0.0, 1.0, float(view.europe_weight))
	if fade <= 0.01: return
	var ct := get_viewport().get_canvas_transform()
	var z := ct.get_scale().x
	var inv := ct.affine_inverse()
	var scr := get_viewport_rect().size
	# free map area: right of the side panel, below the top bar, above the map-mode panel;
	# the clock (top right) gets its own, narrower rectangle
	var vis := Rect2(inv * Vector2(left_inset + 18.0, 96.0), Vector2.ZERO).expand(inv * (scr - Vector2(40.0, 150.0)))
	var clock := Rect2(inv * Vector2(scr.x - 210.0, 0.0), Vector2.ZERO).expand(inv * Vector2(scr.x, 260.0))
	_labels.clear()
	_bottom = vis.end.y
	var origin: Vector2 = view.project(BERLIN)
	var font: Font = T.font("head")
	# idle routes first, the focused one last (on top)
	var order := partners.duplicate()
	order.sort_custom(func(a, b): return _weight(a) < _weight(b))
	for p in order:
		var target: Vector2 = view.project(p["lonlat"])
		var off := not vis.has_point(target)
		var end := _clip(origin, target, vis) if off else target
		if clock.has_point(end):
			off = true; end = _clip(origin, end, Rect2(vis.position, vis.size - Vector2(clock.size.x, 0)))
		var col: Array = COLORS.get(p["market"], COLORS["WEST"])
		var traded := _traded(p)
		var foc: bool = p["id"] == focus
		var a := (1.0 if foc else (0.8 if traded else 0.38)) * fade
		var flow := 0.0
		if traded:
			var imp := float(p["now"]["bought"]) + float(p["prev"]["bought"])
			var sold := float(p["now"]["sold"]) + float(p["prev"]["sold"])
			flow = -1.0 if imp >= sold else 1.0
		if foc and flow == 0.0: flow = 1.0
		var value := _value(p)
		var lanes := 1
		for v in VALUE_LANES: if value >= v: lanes += 1
		var width := (1.35 if foc else 1.0) * (1.0 + minf(value, 2.0) * 0.35)
		for l in lanes:                     # lanes fan out around the main curve, dashes staggered
			var bow := 0.16 + (float(l) - (lanes - 1) * 0.5) * LANE_BOW
			_route(origin, end, z, col, a * (1.0 if l == 0 else 0.85), width, flow, bow, l * 0.37)
		_endpoint(p, end, off, target, z, font, col, a, foc)
	# East Berlin: pin and the GDR flag
	var k := 1.0 / z
	draw_circle(origin, 7.0 * k, Color(T.BAND, fade))
	draw_arc(origin, 7.0 * k, 0.0, TAU, 24, Color(1, 0.9, 0.6, fade), 2.0 * k, true)
	var gr := Rect2(origin + Vector2(-16.0, -40.0) * k, Vector2(33.0, 22.0) * k)
	draw_rect(gr.grow(1.5 * k), Color(0, 0, 0, 0.3 * fade))
	draw_texture_rect(Flags.texture("GDR", Flags.GDR), gr, false, Color(1, 1, 1, fade))


## First place for `box` that overlaps no label placed so far, moving down (dir 1) or up (−1).
func _free_spot(box: Rect2, dir: float, k: float) -> Rect2:
	var moved := true
	while moved:
		moved = false
		for r in _labels:
			if r.intersects(box):
				box.position.y = (r.end.y + 2.0 * k) if dir > 0.0 else (r.position.y - box.size.y - 2.0 * k)
				moved = true
	return box


func _weight(p: Dictionary) -> int:
	return 2 if p["id"] == focus else (1 if _traded(p) else 0)


## Value traded with the partner this and last year, in VM (roubles at the comparison rate).
func _value(p: Dictionary) -> float:
	var v := 0.0
	for k in ["now", "prev"]: v += float(p[k]["bought"]) + float(p[k]["sold"])
	return v * (1.0 if p["currency"] == "VM" else float(view.game.reg.market_cfg.get("compare_vm_per_xtr", 1.0)))


func _traded(p: Dictionary) -> bool:
	for k in ["now", "prev"]:
		if float(p[k]["bought"]) + float(p[k]["sold"]) > 1e-9: return true
	return false


## Last point of the straight line origin → target that is still inside `r`.
func _clip(o: Vector2, t: Vector2, r: Rect2) -> Vector2:
	var lo := 0.0; var hi := 1.0
	for i in 24:
		var m := (lo + hi) * 0.5
		if r.has_point(o.lerp(t, m)): lo = m
		else: hi = m
	return o.lerp(t, lo)


## Quadratic curve bowed "upwards", drawn as dashes with a soft three-layer glow.
func _route(o: Vector2, e: Vector2, z: float, col: Array, a: float, width: float, flow: float, bow: float = 0.16, phase: float = 0.0) -> void:
	var d := e - o
	if d.length() < 1.0: return
	var perp := Vector2(-d.y, d.x).normalized()
	if perp.y > 0.0: perp = -perp
	var c := (o + e) * 0.5 + perp * d.length() * bow
	var pts := PackedVector2Array(); var acc := PackedFloat32Array()
	var n := 64
	var total := 0.0
	for i in n + 1:
		var s := float(i) / n
		var p := o.lerp(c, s).lerp(c.lerp(e, s), s)
		if i > 0: total += pts[i - 1].distance_to(p) * z
		pts.append(p); acc.append(total)
	var period := DASH + GAP
	var shift := fposmod(_t * SPEED * flow + phase * period, period)
	var start := shift - period
	while start < total:
		var s0 := maxf(start, 0.0); var s1 := minf(start + DASH, total)
		if s1 > s0:
			var seg := _sub(pts, acc, s0, s1)
			if seg.size() >= 2:
				draw_polyline(seg, Color(col[1], 0.10 * a), 13.0 * width / z, true)
				draw_polyline(seg, Color(col[1], 0.26 * a), 6.5 * width / z, true)
				draw_polyline(seg, Color(col[0], 0.95 * a), 2.4 * width / z, true)
		start += period


## Part of a polyline between two arc lengths (screen px).
func _sub(pts: PackedVector2Array, acc: PackedFloat32Array, s0: float, s1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(1, pts.size()):
		if acc[i] < s0: continue
		var a0 := acc[i - 1]; var a1 := acc[i]
		if out.is_empty():
			out.append(pts[i - 1].lerp(pts[i], clampf((s0 - a0) / maxf(a1 - a0, 1e-6), 0.0, 1.0)))
		if a1 >= s1:
			out.append(pts[i - 1].lerp(pts[i], clampf((s1 - a0) / maxf(a1 - a0, 1e-6), 0.0, 1.0)))
			break
		out.append(pts[i])
	return out


func _endpoint(p: Dictionary, end: Vector2, off: bool, target: Vector2, z: float, font: Font, col: Array, a: float, foc: bool) -> void:
	var k := 1.0 / z
	var fa := clampf(a + 0.25, 0.0, 1.0)
	draw_circle(end, (6.0 if foc else 4.5) * k, Color(col[1], 0.35 * a))
	draw_circle(end, 3.2 * k, Color(0.12, 0.1, 0.08, fa))
	if off:                     # arrow pointing on towards the capital
		var dir := (target - end).normalized()
		var tip := end + dir * 16.0 * k
		var side := Vector2(-dir.y, dir.x) * 6.0 * k
		draw_colored_polygon(PackedVector2Array([tip, end + dir * 6.0 * k + side, end + dir * 6.0 * k - side]), Color(col[0], fa))
	var fs := int(round((16.0 if foc else 14.0) * k))
	var fsz := Vector2(30.0, 20.0) * (1.2 if foc else 1.0) * k
	var label: String = ("→ " if off else "") + (p["capital"] if off else p["name"])
	var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	# flag + name to the right of the pin; left of it when that would leave the view
	var right := end.x + (fsz.x + tw + 16.0 * k) < (get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect().size).x - 20.0 * k
	var fx := end.x + 9.0 * k if right else end.x - 9.0 * k - fsz.x
	var frect := Rect2(Vector2(fx, end.y - fsz.y * 0.5), fsz)
	var tx := frect.end.x + 6.0 * k if right else frect.position.x - 6.0 * k - tw
	# keep names apart: shift down past labels already placed (the pin stays where it is)
	var box := Rect2(Vector2(minf(frect.position.x, tx), end.y - fsz.y * 0.5), Vector2(fsz.x + tw + 6.0 * k, fsz.y))
	var down := _free_spot(box, 1.0, k)
	box = down if down.end.y <= _bottom else _free_spot(box, -1.0, k)
	_labels.append(box)
	var dy := box.position.y - (end.y - fsz.y * 0.5)
	if absf(dy) > 0.5 * k:
		draw_line(end, end + Vector2(0, dy), Color(0.12, 0.1, 0.08, 0.5 * fa), 1.0 * k)
		frect.position.y += dy
	var tp := Vector2(tx, end.y + dy + fs * 0.34)
	draw_rect(frect.grow(1.5 * k), Color(0, 0, 0, 0.25 * fa))
	draw_texture_rect(Flags.texture(p["id"], p["flag"]), frect, false, Color(1, 1, 1, fa))
	draw_string_outline(font, tp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(round(5.0 * k)), Color(0.12, 0.09, 0.07, 0.75 * fa))
	draw_string(font, tp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.96, 0.88, fa))
