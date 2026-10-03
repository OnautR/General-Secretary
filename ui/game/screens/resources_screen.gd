extends "res://ui/game/screens/side_panel_base.gd"
## Resources side panel: monthly balance (production + imports − consumption − exports, green = inflow /
## surplus, red = outflow / deficit), yearly balance per resource and deposits per Bezirk.

const SOURCE_COLORS := {"production": Color("#6d4c41"), "plan_import": Color("#1565c0"), "extra_import": Color("#ef6c00"),
	"from_stock": Color("#9e9e9e"), "shortage": Color("#c62828")}
const SOURCE_NAMES := {"production": "Domestic", "plan_import": "Plan import", "extra_import": "Extra RGW", "from_stock": "From stock", "shortage": "Shortage"}
const SOURCE_TIPS := {"production": "Mined or produced in the GDR", "plan_import": "Imports agreed in the plan",
	"extra_import": "Bought from the RGW on top of the plan – costs transfer roubles", "from_stock": "Taken from the state reserves",
	"shortage": "Not covered at all – the works that need it produced less"}


func build() -> void:
	title = "Resources"; icon_name = "resources"
	subtitle = "Where the raw materials come from – and where they run short"
	add_tab("monthly", "Monthly", _monthly)
	add_tab("balance", "Balance", _balance)
	add_tab("deposits", "Deposits", _deposits)


func build_header(box: VBoxContainer) -> void:
	var v: Dictionary = game.resource_view()
	var shortages := 0
	for r in v["resources"]:
		if float(r["balance"].get("shortage", 0.0)) > 0.0: shortages += 1
	var low := 0
	for d in v["deposits"]:
		if d["years_left"] >= 0.0 and d["years_left"] < 15.0: low += 1
	tiles(box, [["Resources short", str(shortages), T.BAD if shortages > 0 else T.GOOD, 180, "resources"],
		["Extra RGW cost", "%.3f XTR" % v["extra_cost_xtr"], T.INK, 180, "trade"],
		["Deposits < 15 yrs", str(low), T.WARN if low > 0 else T.GOOD, 180, "iron_ore"]])


# ---------------- monthly balance ----------------
const COLS := [["Production", 82], ["Import", 74], ["Consumption", 92], ["Export", 70], ["Balance", 104]]


func _monthly(c: VBoxContainer) -> void:
	var rows: Array = game.resource_month_view()
	var intro := T.label("Per month: what the country produces and imports against what the works consume and what is exported. "
		+ ("Estimate from the 1970 plan" if rows[0]["estimate"] else "Last settled year ÷ 12") + " plus your running contracts.", 12, T.MUTED)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; c.add_child(intro)
	var table := VBoxContainer.new(); table.add_theme_constant_override("separation", 0); c.add_child(table)
	var head := _table_row(table, -1)
	var hn := T.label("Resource", 12, T.ACCENT); hn.custom_minimum_size.x = 150; head.add_child(hn)
	for col in COLS:
		var l := T.label(col[0], 12, T.ACCENT); l.custom_minimum_size.x = col[1]; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; head.add_child(l)
	for i in rows.size():
		var r: Dictionary = rows[i]
		var h := _table_row(table, i)
		var name_box := HBoxContainer.new(); name_box.custom_minimum_size.x = 150; name_box.add_theme_constant_override("separation", 6); h.add_child(name_box)
		name_box.add_child(T.icon(T.RESOURCE_ICONS.get(r["id"], "resources"), 22))
		var nv := VBoxContainer.new(); nv.add_theme_constant_override("separation", -3); name_box.add_child(nv)
		nv.add_child(T.label_bold(r["name"], 13))
		nv.add_child(T.label("%s / month · stock %s" % [r["unit"], _n(r["stock"])], 10, T.MUTED))
		var imp: float = r["plan_import"] + r["contract_import"]
		var outv: float = r["plan_export"] + r["contract_export"]
		_cell(h, r["production"], COLS[0][1], "Domestic production (mines, wells, works)")
		_cell(h, imp, COLS[1][1], "Plan import %s · contracts %s" % [_n(r["plan_import"]), _n(r["contract_import"])])
		_cell(h, -r["consumption"], COLS[2][1], "Used by the works")
		_cell(h, -outv, COLS[3][1], "Plan export %s (surplus above the reserve cap) · contracts %s" % [_n(r["plan_export"]), _n(r["contract_export"])])
		var net: float = r["net"]
		var tip := ("Surplus: goes into the reserves (above the cap it is exported under the plan)" if net >= 0.0
			else "Deficit: covered from the reserves, then by extra RGW deliveries – the rest is a shortage and the works produce less")
		if r["shortage"] > 1e-6: tip += "\nLast year %s a month were missing." % _n(r["shortage"])
		var nl := T.num(("+%s surplus" if net >= 0.005 else ("−%s deficit" if net <= -0.005 else "%s balanced")) % _n(absf(net)), 14,
			T.GOOD if net >= 0.005 else (T.BAD if net <= -0.005 else T.MUTED))
		nl.custom_minimum_size.x = COLS[4][1]; nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(T.with_tip(nl, tip))
	var foot := HBoxContainer.new(); c.add_child(foot)
	var fl := T.label("Green = comes in / surplus · red = goes out / deficit.", 11, T.MUTED); fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; foot.add_child(fl)
	foot.add_child(T.with_tip(T.button("Import & export contracts →", func(): get_parent().open("trade", "resources")), "Open Trade → Resources to set monthly contracts"))


## One table row (index −1 = header); every other row tinted.
func _table_row(table: VBoxContainer, i: int) -> HBoxContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new(); sb.content_margin_left = 6; sb.content_margin_right = 6; sb.content_margin_top = 4; sb.content_margin_bottom = 4
	sb.bg_color = Color(0, 0, 0, 0) if i % 2 == 1 else Color(201 / 255.0, 184 / 255.0, 147 / 255.0, 0.22)
	if i == -1: sb.bg_color = Color(0, 0, 0, 0); sb.border_width_bottom = 1; sb.border_color = T.RULE
	p.add_theme_stylebox_override("panel", sb); table.add_child(p)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 4); p.add_child(h)
	return h


## Signed number cell: green for inflows, red for outflows, faded for zero.
func _cell(h: HBoxContainer, v: float, w: int, tip: String) -> void:
	var l := T.num(("+" if v > 0.0 else "−") + _n(absf(v)) if absf(v) >= 0.005 else "–", 14, T.GOOD if v >= 0.005 else (T.BAD if v <= -0.005 else T.FADED))
	l.custom_minimum_size.x = w; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(T.with_tip(l, tip))


func _n(v: float) -> String:
	return "%.1f" % v if absf(v) >= 10.0 else ("%.2f" % v if absf(v) >= 0.1 else "%.3f" % v)


func _balance(c: VBoxContainer) -> void:
	var legend := HBoxContainer.new(); c.add_child(legend)
	for k in SOURCE_NAMES:
		var sw := ColorRect.new(); sw.color = SOURCE_COLORS[k]; sw.custom_minimum_size = Vector2(12, 12); legend.add_child(sw)
		sw.tooltip_text = SOURCE_TIPS[k]
		legend.add_child(T.with_tip(T.label(SOURCE_NAMES[k] + "  ", 11, T.MUTED), SOURCE_TIPS[k]))
	for r in game.resource_view()["resources"]:
		var b: Dictionary = r["balance"]
		if b.is_empty(): continue
		var card := T.card(T.BAD if float(b["shortage"]) > 0.0 else T.GOOD_COLORS["RAW"]); c.add_child(card)
		var v := VBoxContainer.new(); card.add_child(v)
		var top := HBoxContainer.new(); v.add_child(top)
		top.add_child(T.icon(T.RESOURCE_ICONS.get(r["id"], "resources"), 34))
		var n := T.label("%s (%s)" % [r["name"], r["unit"]], 16); n.add_theme_font_override("font", T.font("bold")); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(n)
		top.add_child(T.with_tip(T.label("demand %.1f" % b["demand"], 13, T.MUTED), "What the works needed last year (%s)" % r["unit"]))
		v.add_child(_stacked_bar(b))
		var parts := []
		for k in SOURCE_NAMES:
			if float(b[k]) > 0.0: parts.append("%s %.1f" % [SOURCE_NAMES[k], b[k]])
		var extra := "   · stock %.1f" % r["stock"] + ("   · plan export %.1f" % b["plan_export"] if float(b["plan_export"]) > 0.0 else "")
		v.add_child(T.label(" · ".join(parts) + extra, 11, T.MUTED))


## One horizontal bar: how demand was covered (domestic, imports, stock, shortage).
func _stacked_bar(b: Dictionary) -> Control:
	var total := 0.0
	for k in SOURCE_NAMES: total += float(b[k])
	var bar := HBoxContainer.new(); bar.add_theme_constant_override("separation", 0)
	bar.custom_minimum_size = Vector2(560, 16)
	var used := 0
	for k in SOURCE_NAMES:
		var w := int(round(560.0 * float(b[k]) / maxf(total, 1e-9)))
		if w <= 0: continue
		var seg := ColorRect.new(); seg.color = SOURCE_COLORS[k]; seg.custom_minimum_size = Vector2(w, 16)
		seg.tooltip_text = "%s %.2f\n%s" % [SOURCE_NAMES[k], b[k], SOURCE_TIPS[k]]; bar.add_child(seg); used += w
	return bar


func _deposits(c: VBoxContainer) -> void:
	var by_res := {}
	for d in game.resource_view()["deposits"]:
		if not by_res.has(d["resource"]): by_res[d["resource"]] = []
		by_res[d["resource"]].append(d)
	for res in by_res:
		section(c, game.reg.resource(res)["name"])
		for d in by_res[res]:
			var start: float = game.reg.deposit(d["id"])["reserves"]
			var card := T.card(SOURCE_COLORS["production"]); c.add_child(card)
			var v := VBoxContainer.new(); card.add_child(v)
			var top := HBoxContainer.new(); v.add_child(top)
			var n := T.label(d["name"], 14); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(n)
			top.add_child(T.label("Bezirk " + d["bezirk_name"], 12, T.MUTED))
			var h := HBoxContainer.new(); v.add_child(h)
			h.add_child(T.with_tip(T.bar(float(d["reserves"]), start, T.GOOD if float(d["reserves"]) / start > 0.3 else T.BAD, 300),
				"Remaining reserves: %.0f %% of the original reserves" % (100.0 * float(d["reserves"]) / maxf(start, 1e-9))))
			var yl: String = "no extraction" if d["years_left"] < 0.0 else "%.0f years left" % d["years_left"]
			h.add_child(T.label("  %.0f / %.0f · %s" % [d["reserves"], start, yl], 12, T.BAD if d["years_left"] >= 0.0 and d["years_left"] < 15.0 else T.MUTED))
