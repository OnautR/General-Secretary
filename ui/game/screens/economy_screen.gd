extends "res://ui/game/screens/screen_base.gd"
## Economy screen (modal): statistics as tiles and charts, plus the core levers.
##   Overview · Income & growth · Budget & debt · Population & living · Plan & levers

const Chart := preload("res://ui/game/chart.gd")
const C_BLUE := Color("#1f4e9e")
const C_RED := Color("#c62828")
const C_GREEN := Color("#2e7d32")
const C_ORANGE := Color("#ef6c00")
const C_PURPLE := Color("#6a3d9a")
const C_GREY := Color("#6f6a5f")

const LEVERS := [
	["c", "Consumption share", 0.005, "%.1f%%", 100.0, "Share of resources for consumption. More = happier now, less investment. Sudden cuts cause unrest."],
	["h", "Housing & social investment", 0.005, "%.1f%%", 100.0, "Housing programme: flats, living conditions."],
	["X", "Western credit per year", 0.1, "%.1f bn VM", 1.0, "New net credit from the West. Negative = repayment through export surplus."],
	["q", "Credit share for Western machines", 0.1, "%.0f%%", 100.0, "How much of the credit buys Western machines instead of consumer goods."],
	["m", "Machine-upgrade share of investment", 0.05, "%.0f%%", 100.0, "Share of productive investment spent on modernisation."],
	["j", "Logistics & infrastructure", 0.005, "%.1f%%", 100.0, "Transport, energy, supply chains. Neglect causes bottlenecks."],
]


func build() -> void:
	title = "Economy"; icon_name = "economy"; subtitle = "State Planning Commission – statistics and levers"
	add_page("overview", "Overview", _overview)
	add_page("income", "Income & growth", _income)
	add_page("budget", "Budget & debt", _budget)
	add_page("living", "Population & living", _living)
	add_page("plan", "Plan & levers", _plan)


# ---------- helpers ----------
## Weekly samples: time axis and one series per key.
func _years() -> Array:
	var y := []
	for s in game.weekly(): y.append(float(s["t"]))
	return y


func _s(key: String, name: String, color: Color, scale: float = 1.0) -> Dictionary:
	var v := []
	for s in game.weekly(): v.append(float(s.get(key, 0.0)) * scale)
	return {"name": name, "values": v, "color": color}


func _chart(parent: Control, title_text: String, series: Array, fmt: String = "%.1f", ref = null, ref_label: String = "") -> void:
	var ch = Chart.new(title_text)
	ch.reference = ref; ch.reference_label = ref_label
	ch.set_data(_years(), series, fmt)
	parent.add_child(ch)


func _grid(parent: Control) -> GridContainer:
	var g := GridContainer.new(); g.columns = 2
	g.add_theme_constant_override("h_separation", 10); g.add_theme_constant_override("v_separation", 10)
	parent.add_child(g); return g


## Latest weekly estimate (falls back to last year-end values).
func _cur() -> Dictionary:
	var m: Dictionary = game.macro().duplicate()
	if game.weekly().size() > 0: m.merge(game.weekly()[-1], true)
	return m


func _tiles(parent: Control, items: Array) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6); parent.add_child(h)
	for it in items: h.add_child(T.tile(it[0], it[1], it[2] if it.size() > 2 else T.INK, 118, it[3] if it.size() > 3 else ""))


# ---------- pages ----------
func _overview(c: Control) -> void:
	var m := _cur()
	c.add_child(T.label("Current-year values are estimates, updated every week; they are settled on 31 December.", 11, T.MUTED))
	_tiles(c, [["National income", "%.1f" % m["NI"], T.INK, "income"], ["Growth", "%.1f%%" % (float(m.get("g", 0.0)) * 100.0), T.GOOD if float(m.get("g", 0.0)) >= 0.03 else T.BAD, "growth"],
		["Satisfaction", "%.0f" % m["Z"], T.INK, "satisfaction"], ["Population", "%.2f m" % m["Pop"], T.INK, "population"],
		["Budget", "%+.1f" % m.get("Bal", 0.0), T.GOOD if float(m.get("Bal", 0.0)) >= 0.0 else T.BAD, "budget"],
		["Debt ratio", "%.2f" % m["DQ"], T.BAD if float(m["DQ"]) >= 1.0 else T.INK, "debt_ratio"]])
	var g := _grid(c)
	_chart(g, "National income (bn M)", [_s("NI", "NI", C_BLUE)])
	_chart(g, "Growth of gross output (%)", [_s("g", "growth", C_GREEN, 100.0)], "%.1f")
	_chart(g, "Satisfaction & loyalty", [_s("Z", "satisfaction", C_GREEN), _s("Loy", "loyalty", C_PURPLE)], "%.0f", 35.0, "unrest risk")
	_chart(g, "Debt / export earnings", [_s("DQ", "debt ratio", C_RED)], "%.2f", 1.5, "credit freeze")


func _income(c: Control) -> void:
	var m := _cur()
	var g := _grid(c)
	_chart(g, "Output (bn M)", [_s("GO", "gross output", C_GREY), _s("NI", "national income", C_BLUE)])
	_chart(g, "Consumption & investment (bn M)", [_s("C", "consumption", C_ORANGE), _s("I", "productive investment", C_BLUE)])
	_chart(g, "Modernisation & logistics", [_s("MG", "modernisation", C_PURPLE), _s("LS", "logistics", C_GREY)], "%.0f")
	_chart(g, "Plan fulfilment (%)", [_s("PE", "plan", C_RED, 100.0)], "%.0f", 100.0, "plan target")
	section(c, "Where growth came from last year (percentage points)")
	m = game.history()[-1] if game.history().size() > 0 else {}
	if not m.has("growth_parts"):
		c.add_child(T.label("Available after the first full year.", 13, T.MUTED)); return
	var parts: Dictionary = m["growth_parts"]
	for k in parts:
		var v: float = float(parts[k]) * 100.0
		var h := HBoxContainer.new(); c.add_child(h)
		var l := T.label(k.capitalize(), 13); l.custom_minimum_size.x = 150; h.add_child(l)
		var neg := Control.new(); neg.custom_minimum_size.x = 200; h.add_child(neg)
		var bar := ColorRect.new(); bar.color = T.GOOD if v >= 0.0 else T.BAD
		var w := clampf(absf(v) * 45.0, 1.0, 200.0); bar.custom_minimum_size = Vector2(w, 14)
		if v < 0.0:
			bar.position = Vector2(200 - w, 2); neg.add_child(bar); h.add_child(Control.new())
		else:
			h.add_child(bar)
		h.add_child(T.label("  %+.2f" % v, 13, T.GOOD if v >= 0.0 else T.BAD))


func _budget(c: Control) -> void:
	var m := _cur()
	var acc: Dictionary = game.state["accounts"]
	_tiles(c, [["Revenue", "%.1f bn M" % m.get("Rev", 0.0)], ["Spending", "%.1f bn M" % m.get("Exp", 0.0)],
		["Subsidies", "%.1f bn M" % m.get("Sub", 0.0)], ["Overhang", "%.1f bn M" % m.get("KU", 0.0), T.BAD if float(m.get("KU", 0.0)) > 5.0 else T.INK],
		["VM reserves", "%.2f" % acc["vm_reserves"], T.GOOD], ["RGW balance", "%.2f XTR" % acc["rgw_balance"], T.BAD if float(acc["rgw_balance"]) < 0.0 else T.INK]])
	var g := _grid(c)
	_chart(g, "State budget (bn M)", [_s("Rev", "revenue", C_GREEN), _s("Exp", "spending", C_RED)])
	_chart(g, "Budget balance & purchasing-power overhang", [_s("Bal", "balance", C_BLUE), _s("KU", "overhang", C_ORANGE)])
	_chart(g, "Western debt & export earnings (bn VM)", [_s("D", "debt", C_RED), _s("Ex", "export earnings", C_GREEN)])
	_chart(g, "Subsidies (bn M)", [_s("Sub", "subsidies", C_ORANGE)])


func _living(c: Control) -> void:
	var m := _cur()
	_tiles(c, [["Population", "%.3f m" % m["Pop"]], ["Emigration", "%.0f /yr" % m["O"], T.BAD],
		["Living conditions", "%.0f" % m.get("LL", 100.0)], ["Expectations", "%.0f" % m.get("E", 100.0)],
		["Flats built", "%.0fk" % m.get("W", 0.0)], ["Housing shortage", "%.0fk" % m.get("WF", 1000.0)]])
	var g := _grid(c)
	_chart(g, "Population (million)", [_s("Pop", "population", C_BLUE)], "%.2f")
	_chart(g, "Emigration to the West (persons/yr)", [_s("O", "emigration", C_RED)], "%.0f")
	_chart(g, "Quality of life: living conditions vs. expectations", [_s("LL", "living conditions", C_GREEN), _s("E", "expectations", C_ORANGE)], "%.0f")
	_chart(g, "Housing (thousand flats)", [_s("W", "built per year", C_BLUE), _s("WF", "shortage ÷10", C_RED, 0.1)], "%.0f")
	c.add_child(T.label("Satisfaction rises when living conditions grow faster than expectations. Western TV and promises push expectations up.", 12, T.MUTED))


func _plan(c: Control) -> void:
	section(c, "Core levers")
	c.add_child(T.label("Changes apply from the next simulated year.", 12, T.MUTED))
	for d in LEVERS:
		var card := T.card(T.ACCENT); c.add_child(card)
		var h := HBoxContainer.new(); card.add_child(h)
		var v := VBoxContainer.new(); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(v)
		v.add_child(T.label(d[1], 14))
		v.add_child(T.label(d[5], 11, T.MUTED))
		var val: float = game.state["levers"][d[0]]
		h.add_child(T.button("−", func(): game.execute({"type": "set_lever", "key": d[0], "value": snappedf(val - d[2], 0.0001)}), 36))
		var l := T.label(d[3] % (val * d[4]), 16); l.custom_minimum_size.x = 100; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; h.add_child(l)
		h.add_child(T.button("+", func(): game.execute({"type": "set_lever", "key": d[0], "value": snappedf(val + d[2], 0.0001)}), 36))
