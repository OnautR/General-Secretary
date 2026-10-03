extends RefCounted
## Rich hover cards of the top bar: what a figure means, what it is made of, and its chart
## (the same weekly charts as the Economy / Foreign screens). Shown by proto/tip_area.gd after the
## tooltip delay; each builder returns a fresh Control, so the card shows the latest estimate.

const T := preload("res://ui/game/game_theme.gd")
const Chart := preload("res://ui/game/chart.gd")
const C_BLUE := Color("#1f4e9e")
const C_RED := Color("#c62828")
const C_GREEN := Color("#2e7d32")
const C_ORANGE := Color("#ef6c00")
const C_PURPLE := Color("#6a3d9a")
const W := 460.0
const PART_NAMES := {"base": "Base growth", "policies": "Reforms & science", "happiness": "Mood", "loyalty": "Loyalty", "events": "Events",
	"investment": "General investment", "modernisation": "Technology", "logistics": "Logistics", "wear": "Wear of plants", "local": "Bezirk projects"}
const SPEEDS := ["paused", "normal", "fast", "very fast"]


## Builder for the top-bar figure `key` (stat_boxes key in hud.gd); invalid Callable if none.
static func builder(hud, key: String) -> Callable:
	match key:
		"Bal": return budget.bind(hud)
		"D": return debt.bind(hud)
		"date": return date.bind(hud)
		"Z": return mood.bind(hud)
		"NI": return income.bind(hud)
		"PE": return plan.bind(hud)
		"MB": return moscow.bind(hud)
		"PB": return politburo.bind(hud)
	return Callable()


# ---------------- building blocks ----------------
static func _card(title: String, sub: String = "") -> VBoxContainer:
	var v := VBoxContainer.new(); v.custom_minimum_size.x = W; v.add_theme_constant_override("separation", 5)
	var h := HBoxContainer.new(); v.add_child(h)
	var t := T.head(title, 17, T.BAND); t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(t)
	if sub != "": h.add_child(T.label(sub, 12, T.MUTED))
	var r := ColorRect.new(); r.color = T.RULE; r.custom_minimum_size = Vector2(0, 1); v.add_child(r)
	return v


static func _text(v: Control, text: String, size: int = 13, color: Color = T.INK_SOFT) -> void:
	var l := T.label(text, size, color); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = W; v.add_child(l)


## name ........ value   (value coloured; bold for totals)
static func _row(v: Control, name: String, value: String, color: Color = T.INK, bold: bool = false, w: float = W) -> void:
	var h := HBoxContainer.new(); h.custom_minimum_size.x = w; v.add_child(h)
	var n := (T.label_bold(name, 13, color) if bold else T.label(name, 13, T.INK_SOFT))
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; n.clip_text = true; h.add_child(n)
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var x := T.num(value, 14, color); x.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; h.add_child(x)


## Two columns of lines, e.g. revenue | expenditure.
static func _columns(v: Control, left_title: String, left: Array, right_title: String, right: Array, unit: String, dec: int = 1) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 16); v.add_child(h)
	for side in [[left_title, left, C_GREEN], [right_title, right, C_RED]]:
		var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 1); h.add_child(col)
		col.add_child(T.label(side[0], 13, T.ACCENT))
		var tot := 0.0
		for l in side[1]:
			if absf(float(l["value"])) < 0.005: continue
			_row(col, str(l["name"]).get_slice(" (", 0), ("%." + str(dec) + "f") % float(l["value"]), T.INK, false, (W - 16.0) / 2.0)
			tot += float(l["value"])
		_row(col, "Total", ("%." + str(dec) + "f %s") % [tot, unit], side[2], true, (W - 16.0) / 2.0)


## Weekly chart as on the Economy / Foreign screens. Samples where the first key is still 0
## (not yet computed, e.g. the plan before the first settled year) are left out.
static func _chart(hud, title: String, series: Array, fmt: String = "%.1f", ref = null, ref_label: String = "") -> Control:
	var samples: Array = hud.game.weekly().filter(func(s): return absf(float(s.get(series[0][0], 0.0))) > 1e-9)
	var years := []
	for s in samples: years.append(float(s["t"]))
	var ss := []
	for e in series:
		var vals := []
		for s in samples: vals.append(float(s.get(e[0], 0.0)) * (float(e[3]) if e.size() > 3 else 1.0))
		ss.append({"name": e[1], "values": vals, "color": e[2]})
	var ch = Chart.new(title, Vector2(W, 190))
	ch.reference = ref; ch.reference_label = ref_label
	ch.set_data(years, ss, fmt)
	return ch


static func _footer(v: Control, text: String) -> void:
	var l := T.label(text, 12, T.FADED); l.custom_minimum_size.x = W; v.add_child(l)


static func _c(x: float, good_if_positive: bool = true) -> Color:
	return T.GOOD if (x >= 0.0) == good_if_positive else T.BAD


# ---------------- cards ----------------
static func budget(hud) -> Control:
	var b: Dictionary = hud.game.budget_view()
	var m: Dictionary = hud.game.macro()
	var v := _card("State budget", "estimate for %d" % (hud.game.year() + 1))
	_row(v, "Balance this year", "%s bn M" % T.signed(b["Bal"]), _c(b["Bal"]), true)
	_row(v, "Last year", "%s bn M" % T.signed(float(m.get("Bal", 0.0))))
	_columns(v, "Revenue – where the money comes from", b["revenue"], "Expenditure – what it pays for", b["spending"], "bn M")
	_row(v, "Purchasing-power overhang", "%.1f bn M" % b["KU"], T.BAD if b["KU"] > 10.0 else T.INK)
	_row(v, "State debt (sum of all deficits)", "%.1f bn M" % b["internal_debt"], T.BAD if b["internal_debt"] > 20.0 else T.INK)
	v.add_child(_chart(hud, "Revenue & spending (bn M)", [["Rev", "revenue", C_GREEN], ["Exp", "spending", C_RED]]))
	_text(v, "A deficit is covered by the State Bank: money without goods – the overhang grows, queues get longer, mood falls.", 12, T.MUTED)
	_footer(v, "Click: Economy → State budget")
	return v


static func debt(hud) -> Control:
	var b: Dictionary = hud.game.budget_view()
	var cur: Dictionary = hud._cur()
	var dq := float(cur.get("DQ", 0.0))
	var v := _card("Western debt", "hard currency (Valutamark)")
	_row(v, "Debt now", "%.2f bn VM" % float(cur.get("D", 0.0)), T.BAD if dq >= 1.0 else T.INK, true)
	_row(v, "Expected at the end of the year", "%.2f bn VM" % b["D"])
	_row(v, "Debt ratio (debt ÷ export earnings)", "%.2f  of 1.50" % dq, T.BAD if dq >= 1.0 else T.INK)
	_row(v, "Reserves", "%.2f bn VM" % b["reserves"], T.GOOD)
	_row(v, "Hard-currency balance this year", "%s bn VM" % T.signed(b["vm_balance"], 2), _c(b["vm_balance"]))
	_columns(v, "Income – from", b["vm_in"], "Spending – for", b["vm_out"], "VM", 2)
	v.add_child(_chart(hud, "Debt / export earnings", [["DQ", "debt ratio", C_RED]], "%.2f", 1.5, "credit freeze"))
	if b.get("credit_freeze", false):
		_text(v, "CREDIT FREEZE – no new Western credit.", 13, T.BAD)
	else:
		_text(v, "At a debt ratio of 1.5 Western banks stop lending. Export more or import less to bring it down.", 12, T.MUTED)
	_footer(v, "Click: Economy → Hard currency")
	return v


static func date(hud) -> Control:
	var d: Dictionary = hud.clock.date()
	var day: int = hud.clock.day_of_year()
	var v := _card(hud.date_long(), "year %.0f %% done" % (float(d["progress"]) * 100.0))
	_row(v, "Days until the year is settled", "%d" % (365 - day))
	_row(v, "Game speed", SPEEDS[clampi(int(hud.clock.speed), 0, 3)])
	_row(v, "State of the country", str(hud.game.macro()["status"]), T.INK if hud.game.macro()["status"] == "OK" else T.BAD, true)
	_text(v, "All figures in the top bar are weekly estimates for the running year. On 31 December the economy is settled and the new plan year begins.", 12, T.MUTED)
	_footer(v, "Space: pause / resume · 1, 2, 3: speed")
	return v


static func mood(hud) -> Control:
	var cur: Dictionary = hud._cur()
	var z := float(cur.get("Z", 0.0))
	var v := _card("Mood of the population", "unrest risk below 35")
	_row(v, "Satisfaction", "%.0f / 100" % z, T.BAD if z < 35.0 else (T.WARN if z < 45.0 else T.INK), true)
	_row(v, "Loyalty to the party", "%.0f" % float(cur.get("Loy", 0.0)))
	var ll := float(cur.get("LL", 100.0)); var e := float(cur.get("E", 100.0))
	_row(v, "Living conditions vs. expectations", "%.0f : %.0f" % [ll, e], _c(ll - e))
	_row(v, "Emigration to the West", "%s a year" % T.thousands(float(cur.get("O", 0.0))), T.BAD)
	_row(v, "Housing shortage", "%.0fk flats" % float(cur.get("WF", 0.0)))
	_row(v, "Purchasing-power overhang", "%.1f bn M" % float(cur.get("KU", 0.0)), T.BAD if float(cur.get("KU", 0.0)) > 10.0 else T.INK)
	v.add_child(_chart(hud, "Satisfaction & loyalty", [["Z", "satisfaction", C_GREEN], ["Loy", "loyalty", C_PURPLE]], "%.0f", 35.0, "unrest risk"))
	_text(v, "Mood rises when living conditions grow faster than expectations: consumer goods, flats, social policy. Empty shops, price rises and pollution cost mood.", 12, T.MUTED)
	_footer(v, "Click: Economy → Population & living")
	return v


static func income(hud) -> Control:
	var cur: Dictionary = hud._cur()
	var m: Dictionary = hud.game.macro()
	var g := float(cur.get("g", 0.0)) * 100.0
	var v := _card("National income", "estimate for %d" % (hud.game.year() + 1))
	_row(v, "National income", "%s bn M" % T.money(float(cur.get("NI", 0.0))), T.INK, true)
	_row(v, "Growth this year", "%s %%" % T.signed(g), _c(g))
	_row(v, "Last year", "%s bn M" % T.money(float(m.get("NI", 0.0))))
	_row(v, "Consumption · productive investment", "%.1f · %.1f bn M" % [float(cur.get("C", 0.0)), float(cur.get("I", 0.0))])
	v.add_child(_chart(hud, "National income (bn M)", [["NI", "NI", C_BLUE]]))
	var h: Array = hud.game.history()
	if h.size() > 0 and h[-1].has("growth_parts"):
		v.add_child(T.label("Where growth came from last year (percentage points)", 13, T.ACCENT))
		var parts: Dictionary = h[-1]["growth_parts"]
		var keys := parts.keys()
		keys.sort_custom(func(a, b): return absf(float(parts[a])) > absf(float(parts[b])))
		for k in keys.slice(0, 6):
			var x := float(parts[k]) * 100.0
			_row(v, PART_NAMES.get(k, str(k).capitalize()), "%+.2f" % x, _c(x))
	else:
		_text(v, "The sources of growth are shown after the first full year.", 12, T.MUTED)
	_footer(v, "Click: Economy → Growth & output")
	return v


static func plan(hud) -> Control:
	var pe: float = hud._plan()
	var pg := float(hud.game.reg.params["plan_g"]) * 100.0
	var v := _card("Plan fulfilment", "plan: +%.1f %% a year" % pg)
	_row(v, "National income against the plan path", "%.1f %%" % (pe * 100.0), T.INK if pe >= 1.0 else T.BAD, true)
	var ks: Array = hud.game.kombinate().filter(func(k): return k["id"] != "REST")
	ks.sort_custom(func(a, b): return float(a["plan"]) < float(b["plan"]))
	if ks.size() > 0:
		v.add_child(T.label("Kombinate furthest behind", 13, T.ACCENT))
		for k in ks.slice(0, 4):
			_row(v, k["name"], "%.0f %%" % (float(k["plan"]) * 100.0), T.INK if float(k["plan"]) >= 1.0 else T.BAD)
	v.add_child(_chart(hud, "Plan fulfilment (%)", [["PE", "plan", C_RED, 100.0]], "%.0f", 100.0, "plan target"))
	_text(v, "Falling behind the plan costs backing in the Politbüro. Shortages, worn plants and poor logistics hold the works back.", 12, T.MUTED)
	_footer(v, "Click: Economy → Growth & output")
	return v


static func moscow(hud) -> Control:
	var cw: Dictionary = hud.game.coldwar_view()
	var mb := float(hud._cur().get("MB", 0.0))
	var v := _card("Relations with Moscow", "0–100")
	_row(v, "Moscow relations", "%.0f" % mb, T.BAD if mb < 40.0 else T.INK, true)
	_row(v, "Soviet pressure", "%.0f of %.0f" % [float(cw["pressure"]), float(cw["pressure_limit"])], T.BAD if float(cw["pressure"]) > 50.0 else T.INK)
	_row(v, "Cold War tension", "%.0f" % float(cw["tension"]))
	v.add_child(_chart(hud, "Moscow relations", [["MB", "Moscow", C_RED]], "%.1f", 40.0, "pressure builds below"))
	if hud.game.year() + 1 >= int(cw["gorbachev_year"]):
		_text(v, "Gorbachev era: Moscow no longer threatens intervention – it now rewards reforms.", 12, T.MUTED)
	else:
		_text(v, "Moscow likes defence spending, a firm stance in crises and good relations in the bloc. It dislikes reforms, Western debt (debt ratio above 0.8) and RGW deficits. Below 40 with a reform course, Soviet pressure builds.", 12, T.MUTED)
	_footer(v, "Click: Foreign → Moscow")
	return v


static func politburo(hud) -> Control:
	var pb := float(hud._cur().get("PB", 0.0))
	var v := _card("Backing in the Politbüro", "political capital")
	_row(v, "Your backing", "%.0f / 100" % pb, T.BAD if pb < float(hud.game.reg.params["pbkrit"]) + 10.0 else T.INK, true)
	var fs: Dictionary = hud.pol.st()["factions"]
	var any := false
	for f in fs:
		var dem: Dictionary = fs[f]["demand"]
		_row(v, hud.pol.faction_name(f), "discontent %.0f" % float(fs[f]["discontent"]), T.BAD if float(fs[f]["discontent"]) >= float(hud.pol.p["demand_discontent"]) else T.INK)
		if not dem.is_empty():
			any = true
			_text(v, "   demands: %s (by end of %d)" % [dem["item"]["text"], int(dem["deadline"])], 12, T.BAD)
	var act: Array = hud.pol.bills_under_way()
	for b in act:
		var ph: Array = hud.pol.next_phase(b)
		_text(v, "Bill under way: %s – %s %s" % [hud.pol.bill_name(b), ph[0], hud.pol.date_text(int(ph[1]))], 12, T.INK_SOFT)
	v.add_child(_chart(hud, "Backing in the Politbüro", [["PB", "backing", C_ORANGE]]))
	var pbk := float(hud.game.reg.params["pbkrit"])
	_text(v, "Backing rises with plan fulfilment and a good mood, and falls with a debt ratio above 1. It is spent on lobbying and bills. Below %.0f you are ousted." % pbk
		+ (" Ignored demands raise discontent." if any else ""), 12, T.MUTED)
	_footer(v, "Click: Politbüro → Chamber")
	return v
