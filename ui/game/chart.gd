extends Control
## Line chart over continuous time (e.g. weekly samples, t = 1971.25 …).
##   chart.set_data(times: Array[float], series: [{name, values: Array, color}], format)
## The time axis starts at the first sample and ends at least 5 years later; the line
## grows from the left as the game runs and the axis extends when it reaches the end.
## Optional zero line and a reference line (e.g. a threshold).

var title := ""
var years := []
var series := []
var fmt := "%.1f"
var reference = null        # value for a dashed reference line
var reference_label := ""


func _init(t: String = "", min_size: Vector2 = Vector2(430, 200)) -> void:
	title = t
	custom_minimum_size = min_size


func set_data(y: Array, s: Array, f: String = "%.1f") -> void:
	years = y; series = s; fmt = f
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var ink := Color("#2b2b2b"); var muted := Color("#6f6a5f"); var grid := Color(0, 0, 0, 0.08)
	draw_rect(Rect2(Vector2.ZERO, size), Color("#f6f1e5"))
	draw_rect(Rect2(Vector2.ZERO, size), Color("#c7bca5"), false, 1.0)
	draw_string(preload("res://ui/game/game_theme.gd").font("head"), Vector2(10, 18), title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#a11c1c"))
	# legend: own row under the title
	var lx := 8.0
	for s in series:
		var last: String = (fmt % float(s["values"][-1])) if s["values"].size() > 0 else ""
		var txt := "%s %s" % [s["name"], last]
		draw_rect(Rect2(lx, 24, 8, 8), s["color"])
		draw_string(font, Vector2(lx + 12, 32), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, s["color"])
		lx += 12.0 + font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 14.0
	var plot := Rect2(Vector2(52, 42), size - Vector2(62, 62))
	if years.size() < 2:
		draw_string(font, plot.position + Vector2(10, plot.size.y / 2), "Data appears after the first week.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, muted)
		return
	var x0: float = floorf(float(years[0]))
	var x1: float = maxf(x0 + 5.0, floorf(float(years[-1])) + 2.0)
	var lo := INF; var hi := -INF
	for s in series:
		for v in s["values"]:
			lo = minf(lo, float(v)); hi = maxf(hi, float(v))
	if reference != null:
		lo = minf(lo, float(reference)); hi = maxf(hi, float(reference))
	if is_equal_approx(lo, hi): lo -= 1.0; hi += 1.0
	var pad := (hi - lo) * 0.08; lo -= pad; hi += pad
	var to_y := func(v: float) -> float: return plot.end.y - plot.size.y * (v - lo) / (hi - lo)
	var to_x := func(i: int) -> float: return plot.position.x + plot.size.x * (float(years[i]) - x0) / (x1 - x0)
	var tx := func(t: float) -> float: return plot.position.x + plot.size.x * (t - x0) / (x1 - x0)
	for k in 5:
		var v := lo + (hi - lo) * k / 4.0
		var y: float = to_y.call(v)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), grid)
		draw_string(font, Vector2(2, y + 4), fmt % v, HORIZONTAL_ALIGNMENT_RIGHT, 46, 10, muted)
	var step := maxi(1, int(ceil((x1 - x0) / 8.0)))
	var yr := int(x0)
	while yr <= int(x1):
		var x: float = tx.call(float(yr))
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), grid)
		draw_string(font, Vector2(x - 14, plot.end.y + 14), str(yr), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, muted)
		yr += step
	# "now" marker at the latest sample
	var nx: float = tx.call(float(years[-1]))
	draw_line(Vector2(nx, plot.position.y), Vector2(nx, plot.end.y), Color(0.62, 0.11, 0.11, 0.35), 1.0)
	if lo < 0.0 and hi > 0.0:
		draw_line(Vector2(plot.position.x, to_y.call(0.0)), Vector2(plot.end.x, to_y.call(0.0)), Color(0, 0, 0, 0.35), 1.0)
	if reference != null:
		var ry: float = to_y.call(float(reference))
		draw_dashed_line(Vector2(plot.position.x, ry), Vector2(plot.end.x, ry), Color("#c62828"), 1.5, 6.0)
		draw_string(font, Vector2(plot.end.x - 120, ry - 4), reference_label, HORIZONTAL_ALIGNMENT_RIGHT, 118, 10, Color("#c62828"))
	for s in series:
		var pts := PackedVector2Array()
		for i in s["values"].size():
			pts.append(Vector2(to_x.call(i), to_y.call(float(s["values"][i]))))
		if pts.size() >= 2:
			draw_polyline(pts, s["color"], 2.0, true)
