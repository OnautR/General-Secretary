extends HBoxContainer
## Placeholder map: regions as coloured circles at their centroid, factories as dots.
## Only consumes game.map_modes(), game.map_mode(id) and game.factory_markers().
## A real map replaces SchematicMap but keeps the same calls (docs/MAP_INTERFACE.md).

const U := preload("res://ui/ui_util.gd")

var game
var mode_pick: OptionButton
var canvas: Control
var legend: RichTextLabel
var current := {}


class SchematicMap extends Control:
	var data := {}
	var markers := []
	var deposits := []
	var regions := []
	const RES_COLORS := {"lignite": "#8d6e63", "hard_coal": "#424242", "iron_ore": "#b71c1c", "oil": "#000000", "gas": "#0277bd", "copper": "#ef6c00", "potash": "#ad1457"}
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.96, 0.97, 0.99))
		var font := get_theme_default_font()
		for r in regions:
			var pos := _project(r["centroid"])
			var v: Dictionary = data["regions"][r["id"]]
			var rad := 34.0 + 14.0 * sqrt(float(r["population_1970"]))
			draw_circle(pos, rad, v["color"])
			draw_arc(pos, rad, 0, TAU, 48, Color(0.3, 0.3, 0.3), 1.0)
			draw_string(font, pos + Vector2(-rad, -rad - 6), r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.BLACK)
			draw_string(font, pos + Vector2(-20, 5), str(v["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.BLACK)
		var gc := {"MACH": Color("#1565c0"), "RAW": Color("#6d4c41"), "CONS": Color("#ef6c00"), "ARMS": Color("#4a5a2a")}
		for m in markers:
			draw_circle(_project(m["coords"]), 3.0 + sqrt(float(m["output"])), gc[m["good"]])
		var per_bezirk := {}
		for d in deposits:
			var n: int = per_bezirk.get(d["bezirk"], 0)
			per_bezirk[d["bezirk"]] = n + 1
			var p := _project(d["coords"]) + Vector2(14, 10 + 14 * n)
			draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), Color(RES_COLORS[d["resource"]]))
			draw_string(font, p + Vector2(8, 4), d["resource"], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.2, 0.2, 0.2))
	func _project(ll: Array) -> Vector2:
		# lon 9.8–15.2, lat 50.1–54.8 → canvas
		return Vector2((float(ll[0]) - 9.8) / 5.4 * (size.x - 80) + 40, (54.8 - float(ll[1])) / 4.7 * (size.y - 80) + 40)


func setup(g) -> void:
	game = g
	var side := VBoxContainer.new(); side.custom_minimum_size.x = 320; add_child(side)
	side.add_child(U.label("Map mode", 16))
	mode_pick = OptionButton.new()
	for m in game.map_modes(): mode_pick.add_item(m["name"])
	mode_pick.item_selected.connect(func(_i): refresh())
	side.add_child(mode_pick)
	legend = U.rich(300, 13); side.add_child(legend)
	var hint := U.label("Dots = works (blue machines, brown raw materials, orange consumer goods), size = output. Squares = deposits at their Bezirk.", 12, Color(0.4, 0.4, 0.4))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD; hint.custom_minimum_size.x = 300
	side.add_child(hint)
	canvas = SchematicMap.new(); canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.custom_minimum_size = Vector2(700, 700); add_child(canvas)


func refresh() -> void:
	var id: String = game.map_modes()[mode_pick.selected]["id"]
	var res: Dictionary = game.map_mode(id)
	canvas.data = res; canvas.markers = game.factory_markers(); canvas.regions = game.reg.regions
	canvas.deposits = game.deposit_markers()
	canvas.queue_redraw()
	var lg: Dictionary = res["legend"]
	var lines := ["[b]%s[/b]" % res["name"]]
	if lg.has("categories"):
		for k in lg["categories"]:
			lines.append("[color=%s]■[/color] %s" % [lg["categories"][k], k])
	else:
		lines.append("[color=#%s]■[/color] %s   →   [color=#%s]■[/color] %s" % [lg["colors"][0].to_html(false), lg["min_label"], lg["colors"][1].to_html(false), lg["max_label"]])
	for r in game.reg.regions:
		lines.append("%s: %s" % [r["name"], res["regions"][r["id"]]["label"]])
	legend.text = "\n".join(lines)
