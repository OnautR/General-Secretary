extends "res://ui/game/screens/screen_base.gd"
## Economy screen (modal) – the State Planning Commission.
##   Overview · State budget · Hard currency · Western machinery · Construction · Growth & output · Population & living
## Budget and Valuta pages show this year's estimate (game.budget_view() simulates the running year);
## every setting is changed with {"type": "set_budget"} and shows up in the estimate at once.

const Chart := preload("res://ui/game/chart.gd")
const C_BLUE := Color("#1f4e9e")
const C_RED := Color("#c62828")
const C_GREEN := Color("#2e7d32")
const C_ORANGE := Color("#ef6c00")
const C_PURPLE := Color("#6a3d9a")
const C_GREY := Color("#6f6a5f")
const FIN := [["credit", "Credit"], ["cash", "Cash"], ["compensation", "Compensation"]]
const PART_NAMES := {"base": "Base growth", "policies": "Reforms & science", "happiness": "Mood", "loyalty": "Loyalty", "events": "Events",
	"investment": "General investment", "modernisation": "Technology", "logistics": "Logistics", "wear": "Wear of plants", "local": "Bezirk projects"}

var sel_works := {}        # package id -> selected works id (machinery catalogue)
var plan_page               # PlanPage: keeps the draft selection between refreshes


func build() -> void:
	title = "Economy"; icon_name = "economy"; subtitle = "State Planning Commission – budget, hard currency, investment"
	add_page("overview", "Overview", _overview)
	add_page("budget", "State budget", _budget)
	add_page("valuta", "Hard currency", _valuta)
	add_page("machinery", "Western machinery", _machinery)
	add_page("construction", "Construction", _construction)
	add_page("income", "Growth & output", _income)
	add_page("living", "Population & living", _living)
	add_page("plan", "Five-Year Plan", _plan)


func _plan(c: Control) -> void:
	if plan_page == null: plan_page = load("res://ui/game/screens/plan_page.gd").new(self)
	plan_page.build(c)


# ---------- helpers ----------
func _hud():
	var n := get_parent()
	while n != null and not n.has_method("show_bezirk"): n = n.get_parent()
	return n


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


func _grid(parent: Control, cols: int = 2) -> GridContainer:
	var g := GridContainer.new(); g.columns = cols
	g.add_theme_constant_override("h_separation", 10); g.add_theme_constant_override("v_separation", 10)
	parent.add_child(g); return g


## Latest weekly estimate (falls back to last year-end values).
func _cur() -> Dictionary:
	var m: Dictionary = game.macro().duplicate()
	if game.weekly().size() > 0: m.merge(game.weekly()[-1], true)
	return m


func _tiles(parent: Control, items: Array, w: int = 118) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6); parent.add_child(h)
	for it in items: h.add_child(T.tile(it[0], it[1], it[2] if it.size() > 2 else T.INK, w, it[3] if it.size() > 3 else "", it[4] if it.size() > 4 else ""))


func _setting_text(s: Dictionary, v: float) -> String:
	match s["format"]:
		"percent": return "%.1f %%" % (v * 100.0)
		"level": return s["levels"][int(round(v))]
		"vm": return "%.2f bn VM" % v
	return "%.2f" % v


## −/+ control for one budget setting.
func _stepper(parent: Control, s: Dictionary) -> void:
	var v: float = float(game.state["budget"][s["key"]])
	var key: String = s["key"]; var step: float = float(s["step"])
	var minus := T.button("−", func(): game.execute({"type": "set_budget", "key": key, "value": v - step}), 30)
	minus.disabled = v <= float(s["min"]) + 1e-9; parent.add_child(minus)
	var l := T.label_bold(_setting_text(s, v), 14); l.custom_minimum_size.x = 128; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.tooltip_text = s["text"]; l.mouse_filter = Control.MOUSE_FILTER_STOP; parent.add_child(l)
	var plus := T.button("+", func(): game.execute({"type": "set_budget", "key": key, "value": v + step}), 30)
	plus.disabled = v >= float(s["max"]) - 1e-9; parent.add_child(plus)


func _setting(key: String) -> Dictionary:
	return game.reg.setting(key)


## Table row: name | value | share of NI | optional stepper.
func _line(parent: Control, name: String, value: float, ni: float, unit: String, setting_key: String = "", tip: String = "", color: Color = T.INK) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6); parent.add_child(h)
	var n := T.label(name, 14, color); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; n.tooltip_text = tip if tip != "" else name; n.mouse_filter = Control.MOUSE_FILTER_STOP
	h.add_child(n)
	var v := T.num("%.1f %s" % [value, unit] if unit == "bn M" else "%.2f %s" % [value, unit], 15, color); v.custom_minimum_size.x = 92
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; h.add_child(v)
	if ni > 0.0:
		var sh := T.label("%.1f %%" % (value / ni * 100.0), 12, T.MUTED); sh.custom_minimum_size.x = 50
		T.with_tip(sh, "Share of national income")
		sh.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; h.add_child(sh)
	if setting_key != "":
		_stepper(h, _setting(setting_key))


func _column(parent: Control, head_text: String, tip: String = "") -> VBoxContainer:
	var card := T.card(T.ACCENT); card.size_flags_horizontal = Control.SIZE_EXPAND_FILL; parent.add_child(card)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 6); card.add_child(v)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6); v.add_child(h)
	h.add_child(T.label(head_text, 16, T.ACCENT))
	if tip != "": h.add_child(T.info(tip))
	return v


# ---------- pages ----------
func _overview(c: Control) -> void:
	var m := _cur()
	c.add_child(T.label("Current-year values are estimates, updated every week; they are settled on 31 December.", 11, T.MUTED))
	_tiles(c, [["National income", "%.1f" % m["NI"], T.INK, "income"], ["Growth", "%.1f%%" % (float(m.get("g", 0.0)) * 100.0), T.GOOD if float(m.get("g", 0.0)) >= 0.03 else T.BAD, "growth"],
		["Satisfaction", "%.0f" % m["Z"], T.INK, "satisfaction"], ["Budget", "%+.1f" % m.get("Bal", 0.0), T.GOOD if float(m.get("Bal", 0.0)) >= 0.0 else T.BAD, "budget"],
		["Western debt", "%.1f VM" % m["D"], T.BAD if float(m["DQ"]) >= 1.0 else T.INK, "debt"], ["Wear", "%.0f %%" % float(m.get("VG", 44.0)), T.BAD if float(m.get("VG", 44.0)) > 50.0 else T.INK, "factory"]])
	var g := _grid(c)
	_chart(g, "National income (bn M)", [_s("NI", "NI", C_BLUE)])
	_chart(g, "State budget (bn M)", [_s("Rev", "revenue", C_GREEN), _s("Exp", "spending", C_RED)])
	_chart(g, "Satisfaction & loyalty", [_s("Z", "satisfaction", C_GREEN), _s("Loy", "loyalty", C_PURPLE)], "%.0f", 35.0, "unrest risk")
	_chart(g, "Debt / export earnings", [_s("DQ", "debt ratio", C_RED)], "%.2f", 1.5, "credit freeze")


func _budget(c: Control) -> void:
	var v: Dictionary = game.budget_view()
	var ni: float = v["NI"]
	c.add_child(T.label("Estimate for this year (settled on 31 December). Every change shows up here at once.", 12, T.MUTED))
	_tiles(c, [["Revenue", "%.1f bn M" % v["Rev"], T.INK, "income"], ["Spending", "%.1f bn M" % v["Exp"], T.INK, "budget"],
		["Balance", "%+.1f bn M" % v["Bal"], T.GOOD if v["Bal"] >= 0.0 else T.BAD, "budget"],
		["Overhang", "%.1f bn M" % v["KU"], T.BAD if v["KU"] > 10.0 else T.INK, "consumer"],
		["State debt", "%.1f bn M" % v["internal_debt"], T.BAD if v["internal_debt"] > 20.0 else T.INK, "debt"]], 170)
	var cols := HBoxContainer.new(); cols.add_theme_constant_override("separation", 10); c.add_child(cols)
	var left := _column(cols, "Revenue", "Where the state's money comes from. Hover a line for details; the grey figure is its share of national income.")
	for l in v["revenue"]:
		_line(left, l["name"], l["value"], ni, "bn M")
	left.add_child(HSeparator.new())
	_line(left, "Total revenue", v["Rev"], ni, "bn M", "", "", T.ACCENT)
	var rp := HBoxContainer.new(); rp.add_theme_constant_override("separation", 6); left.add_child(rp)
	rp.add_child(T.label("Revenue policy", 14, T.ACCENT))
	rp.add_child(T.info("Profit levy: how much of the enterprises' profit the state takes.\nPrice policy: raising shop prices cuts subsidies and the overhang – but costs mood."))
	for key in ["levy", "prices"]:
		var s := _setting(key)
		var h := HBoxContainer.new(); left.add_child(h)
		var n := T.label(s["name"], 14); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; n.tooltip_text = s["text"]; n.mouse_filter = Control.MOUSE_FILTER_STOP; h.add_child(n)
		_stepper(h, s)
	var lt := T.label("Enterprises keep %.0f %% of their profit for repairs and small upgrades. Price rises cut subsidies and soak up the overhang – and cost mood." % ((1.0 - float(game.state["budget"]["levy"])) * 100.0), 12, T.MUTED)
	lt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; left.add_child(lt)
	var right := _column(cols, "Expenditure", "What the state pays for. Lines with −/+ are set by you; the others follow from other decisions (defence level, prices, reforms).")
	for l in v["spending"]:
		var tip := ""
		if l["setting"] != "": tip = _setting(l["setting"])["text"]
		elif l["id"] == "defence": tip = "Set by the defence level (Foreign → Military)."
		elif l["id"] == "subsidies": tip = "Grow every year while shop prices stay frozen. Cut them with the price policy."
		elif l["id"] == "general_investment": tip = "The part of the construction fund your projects do not use. Grows all works a little."
		elif l["id"] == "administration": tip = "State apparatus plus the running costs of your reforms."
		_line(right, l["name"], l["value"], ni, "bn M", l["setting"], tip)
	right.add_child(HSeparator.new())
	_line(right, "Total spending", v["Exp"], ni, "bn M", "", "", T.ACCENT)
	var note := T.label("A deficit is covered by the State Bank: money without goods – the purchasing-power overhang grows, queues get longer, mood falls.", 12, T.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; c.add_child(note)
	var g := _grid(c)
	_chart(g, "Revenue & spending (bn M)", [_s("Rev", "revenue", C_GREEN), _s("Exp", "spending", C_RED)])
	_chart(g, "Balance & purchasing-power overhang", [_s("Bal", "balance", C_BLUE), _s("KU", "overhang", C_ORANGE)])


func _valuta(c: Control) -> void:
	var v: Dictionary = game.budget_view()
	var freeze: bool = v["credit_freeze"]
	c.add_child(T.label("Hard currency (Valutamark): everything bought in the West must be earned in the West – or borrowed. Estimate for this year.", 12, T.MUTED))
	_tiles(c, [["Western debt", "%.1f bn VM" % v["D"], T.BAD if v["DQ"] >= 1.0 else T.INK, "debt"],
		["Debt ratio", "%.2f" % v["DQ"], T.BAD if v["DQ"] >= 1.0 else T.INK, "debt_ratio"],
		["Reserves", "%.2f bn VM" % v["reserves"], T.GOOD, "budget"],
		["Balance", "%+.2f bn VM" % v["vm_balance"], T.GOOD if v["vm_balance"] >= 0.0 else T.BAD, "income"],
		["Export earnings", "%.1f bn VM" % v["Ex"], T.INK, "growth"]], 170)
	if freeze:
		c.add_child(T.label("CREDIT FREEZE – no new Western credit. Deficits cut consumer imports, spare parts and finally plan imports.", 14, T.BAD))
	var cols := HBoxContainer.new(); cols.add_theme_constant_override("separation", 10); c.add_child(cols)
	var left := _column(cols, "Income (bn VM)", "Hard currency earned in the West: plan exports, the export drive, special deals and sales on world markets.")
	var tot := 0.0
	for l in v["vm_in"]:
		var setting := "export_push" if l["id"] == "export_push" else ""
		_line(left, l["name"], l["value"], 0.0, "VM", setting, _setting("export_push")["text"] if setting != "" else ("Already booked on the day of the sale." if l["id"] == "market" else ""))
		tot += float(l["value"])
	left.add_child(HSeparator.new())
	_line(left, "Total income", tot, 0.0, "VM", "", "", T.ACCENT)
	var right := _column(cols, "Spending (bn VM)", "Hard currency paid to the West: plan imports, consumer imports, machinery, spare parts and interest.")
	tot = 0.0
	for l in v["vm_out"]:
		var setting := "cons_imports" if l["id"] == "cons_imports" else ""
		var tip: String = _setting("cons_imports")["text"] if setting != "" else ""
		if l["id"] == "machinery": tip = "Western machinery bought on credit is paid on delivery."
		if l["id"] == "spare_parts": tip = "Every installed Western package needs spare parts; without them it decays."
		_line(right, l["name"], l["value"], 0.0, "VM", setting, tip)
		tot += float(l["value"])
	right.add_child(HSeparator.new())
	_line(right, "Total spending", tot, 0.0, "VM", "", "", T.ACCENT)
	var g := _grid(c)
	_chart(g, "Western debt & export earnings (bn VM)", [_s("D", "debt", C_RED), _s("Ex", "export earnings", C_GREEN)])
	_chart(g, "Debt / export earnings", [_s("DQ", "debt ratio", C_RED)], "%.2f", 1.5, "credit freeze")


func _machinery(c: Control) -> void:
	var mv: Dictionary = game.machinery_view()
	_tiles(c, [["On order", "%d" % mv["orders"].size(), T.INK, "crate"], ["Installed", "%d" % mv["installed"].size(), T.INK, "machines"],
		["Spare parts", "%.2f VM/yr" % mv["spare"], T.INK, "budget"], ["KoKo heat", "%.0f %%" % (mv["heat"] * 100.0), T.BAD if mv["heat"] > 0.6 else T.INK, "border"],
		["Reserves", "%.2f VM" % mv["reserves"], T.GOOD, "debt"]], 160)
	var intro := T.label("Order complete Western packages for a works: pay cash from the reserves, on Western credit (paid on delivery), or in a compensation deal (the works pays back in goods). COCOM-listed technology only comes through KoKo front companies – dearer, slower, and each deal adds heat; at 100 % a deal is exposed. You can also order from a works in the Bezirk window (click a Bezirk on the map → Works).", 12, T.MUTED)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; c.add_child(intro)
	if mv["credit_freeze"]: c.add_child(T.label("Credit freeze: only cash and compensation deals are possible.", 13, T.BAD))
	section(c, "Catalogue", "Complete Western packages. Blue stripe = freely available, red = on the COCOM embargo list (only via KoKo).\nHover a Credit / Cash / Compensation button for price, delivery and conditions.")
	for pkg in mv["packages"]:
		var card := T.card(T.BAD if pkg["id"] in mv["embargoed"] else T.GOOD_COLORS["MACH"]); c.add_child(card)
		var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 4); card.add_child(v)
		var top := HBoxContainer.new(); v.add_child(top)
		var n := T.label_bold("%s  (%s)" % [pkg["name"], pkg["origin"]], 15); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(n)
		if pkg["id"] in mv["embargoed"]: top.add_child(T.label_bold("COCOM · via KoKo", 13, T.BAD))
		var ks := []
		for k in pkg["kombinate"]: ks.append(game.reg.kombinat(k)["name"])
		var d := T.label("%s  For: %s. Delivery %d yr · tech +%.0f · capacity +%.0f %% · wear %+.0f." % [pkg["text"], ", ".join(ks), pkg["lead"], pkg["tech"], float(pkg["capacity"]) * 100.0, pkg["wear"]], 12, T.MUTED)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(d)
		var eligible := []
		for fd in game.works():
			if fd["kombinat"] in pkg["kombinate"]: eligible.append(fd)
		if eligible.is_empty(): continue
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 6); v.add_child(row)
		var pick := OptionButton.new(); pick.custom_minimum_size.x = 360; pick.focus_mode = Control.FOCUS_NONE
		var cur: String = sel_works.get(pkg["id"], eligible[0]["id"])
		for i in eligible.size():
			pick.add_item("%s (%s)" % [eligible[i]["name"], game.reg.bezirk(eligible[i]["bezirk"])["name"]], i)
			if eligible[i]["id"] == cur: pick.select(i)
		var pid: String = pkg["id"]
		pick.item_selected.connect(func(i): sel_works[pid] = eligible[i]["id"]; refresh())
		row.add_child(pick)
		for f in FIN:
			var q: Dictionary = game.machinery_quote(pid, cur, f[0])
			var label_text: String = "%s %.2f" % [f[1], q["price"]] if f[0] != "compensation" else f[1]
			var b := T.button(label_text, _order.bind(pid, cur, f[0]))
			b.disabled = not q["ok"]
			b.tooltip_text = ("%.2f bn VM · arrives end of %d · spare parts %.3f VM/yr" % [q["price"], q["arrive_year"], q["spare"]]
				+ ("\nPaid back with goods: %.2f VM a year for %d years" % [q["comp_per_year"], q["comp_years"]] if f[0] == "compensation" else "")
				+ ("\nKoKo deal: +%.0f %% heat" % (q["risk"] * 100.0) if q["koko"] else "") + ("" if q["ok"] else "\n" + q["error"]))
			row.add_child(b)
	section(c, "On order", "Packages ordered and not yet delivered. Credit orders are paid on delivery.")
	if mv["orders"].is_empty(): c.add_child(T.label("Nothing on order.", 13, T.MUTED))
	for o in mv["orders"]:
		c.add_child(T.label("%s for %s – arrives end of %d · %.2f bn VM (%s)%s" % [o["name"], o["works"], o["arrive_year"], o["price"], o["financing"], " · KoKo" if o["koko"] else ""], 13))
	section(c, "Installed")
	if mv["installed"].is_empty(): c.add_child(T.label("No Western machinery installed yet.", 13, T.MUTED))
	for w in mv["installed"]:
		c.add_child(T.label("%s at %s (since %d) – technology +%.0f · spare parts %.3f VM/yr" % [w["name"], w["works"], w["year"], w["tech"], w["spare"]], 13))
	if mv["compensation"].size() > 0:
		section(c, "Compensation deals", "The works pays for its machinery with goods delivered to the West for some years.")
		for d in mv["compensation"]:
			c.add_child(T.label("%s: %s pays back goods worth %.2f VM a year, %d more year(s)" % [d["name"], d["works"], d["per_year"], d["years_left"]], 13))


func _order(package_id: String, factory_id: String, financing: String) -> void:
	var r: Dictionary = game.execute({"type": "order_machinery", "package": package_id, "factory": factory_id, "financing": financing})
	var h = _hud()
	if h == null: return
	if r["ok"]:
		h.notify("Machinery ordered", "%s – arrives end of %d" % [game.reg.package(package_id)["name"], int(r["order"]["arrive_year"])], "good")
		if r.get("exposed", false): h.notify("COCOM breach exposed", "A KoKo deal is uncovered – tension rises", "bad")
	else:
		h.notify("Not possible", str(r.get("error", "")), "bad")


func _construction(c: Control) -> void:
	var m := _cur()
	var ni: float = float(game.macro()["NI"])
	var projects: Array = game.construction_view()
	var need := 0.0
	for pr in projects: need += float(pr["annual_need"])
	var fund: float = float(game.state["budget"]["construction"]) * ni
	var mach: Dictionary = game.macro().get("machines", {})
	_tiles(c, [["Fund", "%.1f bn M" % fund, T.INK, "budget"], ["Projects need", "%.1f bn M" % need, T.BAD if need > fund else T.INK, "factory"],
		["Projects", "%d" % projects.size(), T.INK, "industry"], ["Wear of plants", "%.0f %%" % float(m.get("VG", 44.0)), T.BAD if float(m.get("VG", 44.0)) > 50.0 else T.INK, "modernisation"],
		["Machines", "%.1f bn M" % float(mach.get("supply", 0.0)), T.INK, "machines", "Domestic machines built last year – projects and modernisation need them."]], 150)
	var hint := T.label("Click a Bezirk on the map (or press BUILD) to start projects there. The fund pays projects in queue order, each at most cost ÷ years; underfunded projects run late and get dearer. The unused rest goes to the ministries' general investment.", 12, T.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; c.add_child(hint)
	var card := T.card(T.ACCENT); c.add_child(card)
	var v := VBoxContainer.new(); card.add_child(v)
	for key in ["construction", "maintenance", "modernisation"]:
		var s := _setting(key)
		var h := HBoxContainer.new(); v.add_child(h)
		var n := T.label(s["name"], 14); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; n.tooltip_text = s["text"]; n.mouse_filter = Control.MOUSE_FILTER_STOP; h.add_child(n)
		h.add_child(T.label("%.1f bn M" % (float(game.state["budget"][key]) * ni), 13, T.MUTED))
		_stepper(h, s)
	if not mach.is_empty():
		var h := HBoxContainer.new(); v.add_child(h)
		var used: float = float(mach["construction"]) + float(mach["modernisation"])
		var l := T.label("Domestic machines last year: %.1f of %.1f bn M used (projects %.1f, modernisation %.1f)" % [used, mach["supply"], mach["construction"], mach["modernisation"]], 13)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(l)
		h.add_child(T.bar(used, maxf(float(mach["supply"]), 0.01), T.GOOD_COLORS["MACH"], 200))
	section(c, "Projects under way (queue order)", "The fund pays projects from the top. First moves a project to the top of the queue; Cancel stops it.")
	if projects.is_empty(): c.add_child(T.label("No projects. Click a Bezirk on the map to build.", 13, T.MUTED))
	for pr in projects:
		var pc := T.card(T.GOLD if float(pr["overrun"]) < 0.005 else T.BAD); c.add_child(pc)
		var pv := VBoxContainer.new(); pc.add_child(pv)
		var top := HBoxContainer.new(); pv.add_child(top)
		var n := T.label_bold("%s: %s" % [pr["name"], pr["target_name"]], 15); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(n)
		top.add_child(T.label("Bezirk " + pr["bezirk_name"], 13, T.MUTED))
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); pv.add_child(row)
		row.add_child(T.bar(float(pr["progress"]) * 100.0, 100.0, T.GOLD, 220))
		var left: float = pr["years_left"]
		var eta := "stalled" if left < 0.0 else ("done this year" if left <= 1.0 else "~%.0f years" % ceilf(left))
		var info := T.label("%.0f %% · %s" % [float(pr["progress"]) * 100.0, eta] if pr["kind"] == "install" else "%.0f %% · %.2f / %.2f bn M · needs %.2f this year%s · %s" % [
			float(pr["progress"]) * 100.0, pr["paid"], pr["cost"], pr["annual_need"], "" if float(pr["overrun"]) < 0.005 else " · overrun +%.2f" % pr["overrun"], eta], 12, T.BAD if left < 0.0 else T.MUTED)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(info)
		var pid: int = int(pr["id"]); var bz: String = pr["bezirk"]
		row.add_child(T.with_tip(T.button("Bezirk", _open_bezirk.bind(bz)), "Open the Bezirk window on its Projects tab"))
		row.add_child(T.with_tip(T.button("First", func(): game.execute({"type": "prioritise_project", "id": pid})), "Pay this project first: move it to the top of the queue"))
		row.add_child(T.with_tip(T.button("Cancel", func(): game.execute({"type": "cancel_project", "id": pid})), "Stop this project"))


func _open_bezirk(bz: String) -> void:
	var h = _hud()
	if h == null: return
	h.close_screen()
	h.show_bezirk(bz, 3)


func _income(c: Control) -> void:
	var g := _grid(c)
	_chart(g, "Output (bn M)", [_s("GO", "gross output", C_GREY), _s("NI", "national income", C_BLUE)])
	_chart(g, "Consumption & investment (bn M)", [_s("C", "consumption", C_ORANGE), _s("I", "productive investment", C_BLUE)])
	_chart(g, "Technology & wear", [_s("MG", "technology", C_PURPLE), _s("VG", "wear %", C_RED), _s("LS", "logistics", C_GREY)], "%.0f")
	_chart(g, "Plan fulfilment (%)", [_s("PE", "plan", C_RED, 100.0)], "%.0f", 100.0, "plan target")
	section(c, "Where growth came from last year (percentage points)", "Each bar is one source of last year's growth. Green pushed national income up, red held it back.")
	var m: Dictionary = game.history()[-1] if game.history().size() > 0 else {}
	if not m.has("growth_parts"):
		c.add_child(T.label("Available after the first full year.", 13, T.MUTED)); return
	var parts: Dictionary = m["growth_parts"]
	for k in parts:
		var v: float = float(parts[k]) * 100.0
		var h := HBoxContainer.new(); c.add_child(h)
		var l := T.label(PART_NAMES.get(k, k.capitalize()), 13); l.custom_minimum_size.x = 170; h.add_child(l)
		var neg := Control.new(); neg.custom_minimum_size.x = 200; h.add_child(neg)
		var bar := ColorRect.new(); bar.color = T.GOOD if v >= 0.0 else T.BAD
		var w := clampf(absf(v) * 45.0, 1.0, 200.0); bar.custom_minimum_size = Vector2(w, 14)
		if v < 0.0:
			bar.position = Vector2(200 - w, 2); neg.add_child(bar); h.add_child(Control.new())
		else:
			h.add_child(bar)
		h.add_child(T.label("  %+.2f" % v, 13, T.GOOD if v >= 0.0 else T.BAD))


func _living(c: Control) -> void:
	var m := _cur()
	_tiles(c, [["Population", "%.3f m" % m["Pop"]], ["Emigration", "%.0f /yr" % m["O"], T.BAD],
		["Living conditions", "%.0f" % m.get("LL", 100.0)], ["Expectations", "%.0f" % m.get("E", 100.0)],
		["Flats built", "%.0fk" % m.get("W", 0.0)], ["Housing shortage", "%.0fk" % m.get("WF", 1000.0)]])
	var h := HBoxContainer.new(); c.add_child(h)
	for key in ["housing", "social"]:
		var s := _setting(key)
		var n := T.label(s["name"], 14); n.tooltip_text = s["text"]; n.mouse_filter = Control.MOUSE_FILTER_STOP; h.add_child(n)
		_stepper(h, s)
		h.add_child(Control.new())
	var g := _grid(c)
	_chart(g, "Population (million)", [_s("Pop", "population", C_BLUE)], "%.2f")
	_chart(g, "Emigration to the West (persons/yr)", [_s("O", "emigration", C_RED)], "%.0f")
	_chart(g, "Quality of life: living conditions vs. expectations", [_s("LL", "living conditions", C_GREEN), _s("E", "expectations", C_ORANGE)], "%.0f")
	_chart(g, "Housing (thousand flats)", [_s("W", "built per year", C_BLUE), _s("WF", "shortage ÷10", C_RED, 0.1)], "%.0f")
	c.add_child(T.label("Satisfaction rises when living conditions grow faster than expectations. Housing estates in the Bezirke add flats on top of the programme.", 12, T.MUTED))
