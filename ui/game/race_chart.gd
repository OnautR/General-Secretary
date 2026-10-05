extends Control
## Race chart: one category of the race with the West over the years 1970–1990 for all thirteen countries.
## Emphasis, not a rainbow: the GDR in red (thick, glowing, end dot), the Federal Republic in blue, every
## other country a quiet grey line (West solid, East dotted). Pinned countries and the line under the
## mouse turn dark and get an end label. Hover: crosshair on the nearest year and a ranked tooltip of all
## countries. A legend row names the encodings. `compact` = sparkline (GDR vs FRG only, no axes).
##   set_data(cat from game.race_view(), countries, pinned ids); animate() draws the lines in.

signal country_clicked(id: String)

const T := preload("res://ui/game/game_theme.gd")
const GDR_COL := Color("#c0392b")
const FRG_COL := Color("#1f5fa8")
const PIN_COL := Color("#3a2f24")
const OTHER_COL := Color("#b3aa98")
const X0 := 1970
const X1 := 1990

var cat: Dictionary = {}
var countries: Array = []
var pinned: Array = []
var compact := false
var show_legend := true
var reveal := 1.0
var _hover_i := -1
var _hover_c := ""
var _plot := Rect2()
var _lo := 0.0
var _hi := 1.0


func _init(min_size: Vector2 = Vector2(600, 300)) -> void:
	custom_minimum_size = min_size
	mouse_filter = Control.MOUSE_FILTER_STOP if not compact else Control.MOUSE_FILTER_IGNORE


func set_data(c: Dictionary, cs: Array, pins: Array = []) -> void:
	cat = c; countries = cs; pinned = pins
	if compact: mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func animate() -> void:
	reveal = 0.0
	var tw := create_tween()
	tw.tween_property(self, "reveal", 1.0, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_method(func(_v): queue_redraw(), 0.0, 1.0, 0.9)


func _bloc(id: String) -> String:
	for c in countries:
		if c["id"] == id: return c["bloc"]
	return "west"


func _name(id: String) -> String:
	for c in countries:
		if c["id"] == id: return c["short"]
	return id


func _series(id: String) -> Array:
	return cat.get("history", {}).get(id, [])


func _shown(id: String) -> bool:
	return not compact or id in ["GDR", "FRG"]


func _x(i: int) -> float:
	return _plot.position.x + _plot.size.x * float(i) / float(X1 - X0)


func _y(v: float) -> float:
	return _plot.end.y - _plot.size.y * (v - _lo) / maxf(_hi - _lo, 1e-6)


func _style(id: String) -> Array:
	if id == "GDR": return [GDR_COL, 3.0 if not compact else 2.5]
	if id == "FRG": return [FRG_COL, 2.4 if not compact else 2.0]
	if id in pinned or id == _hover_c: return [PIN_COL, 2.0]
	return [OTHER_COL, 1.2]


func _draw() -> void:
	if cat.is_empty(): return
	var font: Font = T.font("body"); var bold: Font = T.font("bold")
	var muted := Color("#6f6a5f"); var grid := Color(0, 0, 0, 0.07)
	if not compact:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#f6f1e5"))
		draw_rect(Rect2(Vector2.ZERO, size), Color("#c7bca5"), false, 1.0)
		draw_string(T.font("head"), Vector2(12, 21), str(cat["name"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#a11c1c"))
		draw_string(font, Vector2(12, 38), str(cat["unit"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, muted)
		if show_legend: _legend(font)
		_plot = Rect2(Vector2(54, 50), size - Vector2(54 + 74, 50 + 26))
	else:
		_plot = Rect2(Vector2(2, 4), size - Vector2(4, 8))
	# value range over everything shown so far
	_lo = INF; _hi = -INF
	for c in countries:
		if not _shown(c["id"]): continue
		for v in _series(c["id"]): _lo = minf(_lo, float(v)); _hi = maxf(_hi, float(v))
	if _lo == INF: return
	if cat["id"] in ["cars", "medals", "living", "tech"] and not compact: _lo = 0.0
	if is_equal_approx(_lo, _hi): _lo -= 1.0; _hi += 1.0
	var pad := (_hi - _lo) * 0.06; _hi += pad
	if _lo < 0.0 or cat["id"] == "growth": _lo -= pad
	if not compact:
		for k in 5:
			var v := _lo + (_hi - _lo) * k / 4.0
			draw_line(Vector2(_plot.position.x, _y(v)), Vector2(_plot.end.x, _y(v)), grid)
			draw_string(font, Vector2(2, _y(v) + 4), _fmt(v, true), HORIZONTAL_ALIGNMENT_RIGHT, 48, 10, muted)
		for yr in range(X0, X1 + 1, 5):
			var x := _x(yr - X0)
			draw_line(Vector2(x, _plot.position.y), Vector2(x, _plot.end.y), grid)
			draw_string(font, Vector2(x - 14, _plot.end.y + 16), str(yr), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, muted)
		if _lo < 0.0 and _hi > 0.0: draw_line(Vector2(_plot.position.x, _y(0.0)), Vector2(_plot.end.x, _y(0.0)), Color(0, 0, 0, 0.3), 1.0)
	# lines: others, pinned / hovered, FRG, GDR on top
	var order := []
	for c in countries:
		if c["id"] in ["GDR", "FRG"] or not _shown(c["id"]): continue
		if c["id"] in pinned or c["id"] == _hover_c: continue
		order.append(c["id"])
	for c in countries:
		if (c["id"] in pinned or c["id"] == _hover_c) and not c["id"] in ["GDR", "FRG"] and _shown(c["id"]): order.append(c["id"])
	order.append("FRG"); order.append("GDR")
	var ends := []
	for id in order:
		var pts := _points(id)
		if pts.size() < 1: continue
		var st := _style(id)
		if id == "GDR" and pts.size() >= 2:
			draw_polyline(pts, Color(GDR_COL, 0.16), 9.0, true)
		if pts.size() >= 2:
			if _bloc(id) == "east" and st[0] == OTHER_COL:
				for i in pts.size() - 1: draw_dashed_line(pts[i], pts[i + 1], st[0], st[1], 3.0)
			else:
				draw_polyline(pts, st[0], st[1], true)
		if id in ["GDR", "FRG"] or id in pinned or id == _hover_c:
			ends.append([id, pts[-1], st[0]])
	for e in ends:
		if e[0] == "GDR":
			draw_circle(e[1], 6.0 if not compact else 3.5, Color.WHITE); draw_circle(e[1], 4.5 if not compact else 2.6, GDR_COL)
		elif not compact:
			draw_circle(e[1], 3.5, e[2])
	if not compact: _end_labels(ends, bold)
	if not compact and _hover_i >= 0: _tooltip(font, bold)


func _points(id: String) -> PackedVector2Array:
	var s := _series(id)
	var pts := PackedVector2Array()
	if s.is_empty(): return pts
	var n := s.size()
	var upto := reveal * float(n - 1)
	for i in n:
		if float(i) > upto + 1e-6:
			var f := upto - floorf(upto)
			if f > 0.0: pts.append(Vector2(_x(i - 1), _y(float(s[i - 1]))).lerp(Vector2(_x(i), _y(float(s[i]))), f))
			break
		pts.append(Vector2(_x(i), _y(float(s[i]))))
	return pts


func _fmt(v: float, axis: bool = false) -> String:
	if cat["id"] == "living" and axis and absf(v) >= 1000.0: return "%.0fk" % (v / 1000.0)
	if cat["id"] == "living": return T.thousands(v)
	return str(cat["fmt"]) % v


func _legend(font: Font) -> void:
	var items := [["GDR", GDR_COL, "solid3"], ["FRG", FRG_COL, "solid"], ["West", OTHER_COL, "solid"], ["East", OTHER_COL, "dotted"]]
	var x := size.x - 12.0
	for k in range(items.size() - 1, -1, -1):
		var it: Array = items[k]
		var w := font.get_string_size(it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		x -= w
		draw_string(font, Vector2(x, 22), it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, PIN_COL)
		x -= 22.0
		var a := Vector2(x, 18); var b := Vector2(x + 16, 18)
		if it[2] == "dotted": draw_dashed_line(a, b, it[1], 1.5, 3.0)
		else: draw_line(a, b, it[1], 3.0 if it[2] == "solid3" else 2.0)
		x -= 12.0


## End labels just right of each line's last point, pushed apart so they never overlap. Text in ink.
func _end_labels(ends: Array, bold: Font) -> void:
	ends.sort_custom(func(a, b): return a[1].y < b[1].y)
	var last := -INF
	for e in ends:
		var y: float = maxf(float(e[1].y), last + 14.0)
		last = y
		var x: float = float(e[1].x) + 10.0
		if absf(y - float(e[1].y)) > 2.0: draw_line(e[1], Vector2(x - 3, y), Color(e[2], 0.5), 1.0)
		draw_string(bold, Vector2(x, y + 4), _name(e[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, PIN_COL)


func _tooltip(font: Font, bold: Font) -> void:
	var i := _hover_i
	var x := _x(i)
	draw_line(Vector2(x, _plot.position.y), Vector2(x, _plot.end.y), Color(0, 0, 0, 0.35), 1.0)
	var rows := []
	for c in countries:
		var s := _series(c["id"])
		if i < s.size(): rows.append([c["id"], float(s[i])])
	rows.sort_custom(func(a, b): return a[1] > b[1])
	for r in rows:
		var col: Color = _style(r[0])[0]
		draw_circle(Vector2(x, _y(r[1])), 3.0 if r[0] not in ["GDR", "FRG"] else 4.5, col)
	var w := 178.0; var lh := 16.0
	var h := 26.0 + rows.size() * lh
	var px := x + 14.0 if x + 14.0 + w < size.x else x - 14.0 - w
	var py := clampf(get_local_mouse_position().y - h * 0.5, 4.0, size.y - h - 4.0)
	var box := Rect2(px, py, w, h)
	draw_rect(Rect2(box.position + Vector2(2, 3), box.size), Color(0, 0, 0, 0.18))
	draw_rect(box, Color("#fbf6ea")); draw_rect(box, Color("#a88f66"), false, 1.0)
	draw_string(bold, Vector2(px + 10, py + 17), "%d" % (X0 + i), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#a11c1c"))
	for k in rows.size():
		var r: Array = rows[k]
		var yy := py + 26.0 + lh * k + 11.0
		var me: bool = r[0] == "GDR"
		if me: draw_rect(Rect2(px + 3, yy - 12, w - 6, lh), Color(GDR_COL, 0.12))
		var f: Font = bold if me or r[0] == _hover_c else font
		draw_string(f, Vector2(px + 10, yy), "%d" % (k + 1), HORIZONTAL_ALIGNMENT_RIGHT, 16, 11, PIN_COL)
		draw_circle(Vector2(px + 36, yy - 4), 3.5, _style(r[0])[0] if r[0] in ["GDR", "FRG"] else (PIN_COL if r[0] in pinned else OTHER_COL))
		draw_string(f, Vector2(px + 46, yy), _name(r[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, PIN_COL)
		draw_string(f, Vector2(px + 100, yy), _fmt(r[1]), HORIZONTAL_ALIGNMENT_RIGHT, 68, 11, PIN_COL)


func _gui_input(event: InputEvent) -> void:
	if compact or cat.is_empty(): return
	if event is InputEventMouseMotion:
		var p: Vector2 = event.position
		var n: int = _series("GDR").size()
		var i := -1
		if p.x >= _plot.position.x - 6 and p.x <= _plot.end.x + 6 and p.y >= _plot.position.y and p.y <= _plot.end.y:
			i = clampi(roundi((p.x - _plot.position.x) / _plot.size.x * float(X1 - X0)), 0, n - 1)
		var best := ""; var bd := 12.0
		if i >= 0:
			for c in countries:
				var s := _series(c["id"])
				if i < s.size() and absf(_y(float(s[i])) - p.y) < bd: bd = absf(_y(float(s[i])) - p.y); best = c["id"]
		if i != _hover_i or best != _hover_c:
			_hover_i = i; _hover_c = best; queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _hover_c != "":
		country_clicked.emit(_hover_c)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover_i >= 0:
		_hover_i = -1; _hover_c = ""; queue_redraw()
