extends HBoxContainer
## Budget settings, key numbers with trend arrows, growth breakdown, graphs.

const U := preload("res://ui/ui_util.gd")
const Graph := preload("res://ui/line_graph.gd")

## Budget settings (data/economy.json): key, caption, step, format, scale
const LEVERS := [
	["levy", "Profit levy", 0.05, "%.0f%%", 100.0],
	["prices", "Price policy (0–3)", 1.0, "%.0f", 1.0],
	["social", "Social policy (% NI)", 0.01, "%.1f%%", 100.0],
	["housing", "Housing programme (% NI)", 0.005, "%.1f%%", 100.0],
	["infrastructure", "Transport & energy (% NI)", 0.005, "%.1f%%", 100.0],
	["maintenance", "Maintenance (% NI)", 0.005, "%.1f%%", 100.0],
	["modernisation", "Modernisation (% NI)", 0.005, "%.1f%%", 100.0],
	["construction", "Construction fund (% NI)", 0.005, "%.1f%%", 100.0],
	["cons_imports", "Western consumer imports (bn VM)", 0.25, "%.2f", 1.0],
]
const STATS := [
	["NI", "National income (bn M)", "%.1f", 1.0, true], ["g", "Gross output growth", "%.2f%%", 100.0, true],
	["MG", "Modernisation (1970=100)", "%.1f", 1.0, true], ["LS", "Logistics & supply", "%.1f", 1.0, true],
	["Z", "Satisfaction", "%.1f", 1.0, true], ["Loy", "Loyalty", "%.1f", 1.0, true],
	["O", "Emigration (persons)", "%.0f", 1.0, false], ["environment", "Environment", "%.1f", 1.0, true],
	["Bal", "Budget balance (bn M)", "%.1f", 1.0, true], ["KU", "Purchasing-power overhang", "%.1f", 1.0, false],
	["D", "Western debt (bn VM)", "%.1f", 1.0, false], ["DQ", "Debt / export earnings", "%.2f", 1.0, false],
	["hard_currency", "Hard currency from deals", "%.2f", 1.0, true], ["funds", "Enterprise funds (bn M)", "%.1f", 1.0, true],
	["private_share", "Private sector share", "%.1f%%", 100.0, true], ["PB", "Politbüro backing", "%.1f", 1.0, true],
	["MB", "Moscow relations", "%.1f", 1.0, true], ["VK", "Negotiating power", "%.1f", 1.0, true],
]

var game
var lever_labels := {}
var stat_labels := {}
var parts_label: Label
var graphs := {}


func setup(g) -> void:
	game = g
	add_theme_constant_override("separation", 30)
	var left := VBoxContainer.new(); add_child(left)
	left.add_child(U.label("Budget settings", 16))
	for i in LEVERS.size():
		var row := HBoxContainer.new(); left.add_child(row)
		var n := U.label(LEVERS[i][1]); n.custom_minimum_size.x = 300; row.add_child(n)
		row.add_child(U.button("−", _nudge.bind(i, -1)))
		var v := U.label(""); v.custom_minimum_size.x = 70; row.add_child(v)
		lever_labels[LEVERS[i][0]] = v
		row.add_child(U.button("+", _nudge.bind(i, 1)))
	left.add_child(U.label("State", 16))
	var grid := GridContainer.new(); grid.columns = 2; left.add_child(grid)
	for st in STATS:
		var n := U.label(st[1]); n.custom_minimum_size.x = 260; grid.add_child(n)
		var v := U.label(""); grid.add_child(v); stat_labels[st[0]] = v
	var right := VBoxContainer.new(); right.size_flags_horizontal = Control.SIZE_EXPAND_FILL; add_child(right)
	parts_label = U.label(""); parts_label.autowrap_mode = TextServer.AUTOWRAP_WORD; right.add_child(parts_label)
	var gg := GridContainer.new(); gg.columns = 2; right.add_child(gg)
	for spec in [["NI", "National income", Color(0.15, 0.35, 0.75), "%.1f"], ["Z", "Satisfaction", Color(0.1, 0.55, 0.2), "%.1f"],
			["MG", "Modernisation", Color(0.55, 0.3, 0.7), "%.1f"], ["DQ", "Debt / exports", Color(0.8, 0.2, 0.1), "%.2f"],
			["LS", "Logistics", Color(0.4, 0.4, 0.4), "%.1f"], ["Bal", "Budget balance", Color(0.1, 0.4, 0.4), "%.1f"]]:
		var gr = Graph.new(spec[1], spec[2], spec[3]); gg.add_child(gr); graphs[spec[0]] = gr


func _nudge(i: int, dir: int) -> void:
	var k: String = LEVERS[i][0]
	game.execute({"type": "set_budget", "key": k, "value": float(game.state["budget"][k]) + dir * LEVERS[i][2]})


func refresh() -> void:
	for d in LEVERS:
		lever_labels[d[0]].text = d[3] % (float(game.state["budget"][d[0]]) * d[4])
	var h: Array = game.history()
	var cur: Dictionary = h[-1] if h.size() > 0 else game.macro()
	var prev: Dictionary = h[-2] if h.size() >= 2 else {}
	for st in STATS:
		var v: float = float(cur.get(st[0], game.state["modules"].get(st[0], 0.0))) * st[3]
		var txt: String = st[2] % v
		var col := Color.BLACK
		if prev.has(st[0]):
			var dv: float = v - float(prev[st[0]]) * st[3]
			if absf(dv) > 1e-6:
				txt += "  " + ("▲" if dv > 0 else "▼")
				col = Color(0, 0.5, 0) if (dv > 0) == st[4] else Color(0.75, 0, 0)
		stat_labels[st[0]].text = txt; U.set_color(stat_labels[st[0]], col)
	if cur.has("growth_parts"):
		var lines := []
		for k in cur["growth_parts"]:
			lines.append("%s %+.2f" % [k, cur["growth_parts"][k] * 100.0])
		parts_label.text = "Growth parts (points): " + "   ".join(lines)
	else:
		parts_label.text = "Growth parts appear after the first year."
	for key in graphs:
		var arr := PackedFloat32Array()
		for s in h: arr.append(float(s[key]))
		graphs[key].set_values(arr)
