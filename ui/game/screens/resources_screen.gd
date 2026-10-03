extends "res://ui/game/screens/side_panel_base.gd"
## Resources side panel: yearly balance per resource and deposits per Bezirk. The monthly balance with the
## import/export contracts lives in Trade → Resources (linked at the top).

const SOURCE_COLORS := {"production": Color("#6d4c41"), "plan_import": Color("#1565c0"), "extra_import": Color("#ef6c00"),
	"from_stock": Color("#9e9e9e"), "shortage": Color("#c62828")}
const SOURCE_NAMES := {"production": "Domestic", "plan_import": "Plan import", "extra_import": "Extra RGW", "from_stock": "From stock", "shortage": "Shortage"}
const SOURCE_TIPS := {"production": "Mined or produced in the GDR", "plan_import": "Imports agreed in the plan",
	"extra_import": "Bought from the RGW on top of the plan – costs transfer roubles", "from_stock": "Taken from the state reserves",
	"shortage": "Not covered at all – the works that need it produced less"}


func build() -> void:
	title = "Resources"; icon_name = "resources"
	subtitle = "Where the raw materials come from – and where they run short"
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
		["Extra RGW cost", T.cash(v["extra_cost_xtr"], "XTR"), T.INK, 180, "trade"],
		["Deposits < 15 yrs", str(low), T.WARN if low > 0 else T.GOOD, 180, "iron_ore"]])


func _balance(c: VBoxContainer) -> void:
	var link := HBoxContainer.new(); c.add_child(link)
	var ll := T.label("Monthly balance and import / export contracts:", 12, T.MUTED); ll.size_flags_horizontal = Control.SIZE_EXPAND_FILL; link.add_child(ll)
	link.add_child(T.with_tip(T.button("Trade → Resources →", func(): get_parent().open("trade", "resources")),
		"What each resource needs per month, and the contracts to cover it"))
	var legend := HBoxContainer.new(); c.add_child(legend)
	for k in SOURCE_NAMES:
		var sw := ColorRect.new(); sw.color = SOURCE_COLORS[k]; sw.custom_minimum_size = Vector2(12, 12); legend.add_child(sw)
		sw.tooltip_text = SOURCE_TIPS[k]
		legend.add_child(T.with_tip(T.label(SOURCE_NAMES[k] + "  ", 11, T.MUTED), SOURCE_TIPS[k]))
	if game.resource_view()["resources"].all(func(r): return r["balance"].is_empty()):
		c.add_child(T.label("The yearly balance appears after the first settled year (31 December).", 12, T.MUTED))
	for r in game.resource_view()["resources"]:
		var b: Dictionary = r["balance"]
		if b.is_empty(): continue
		var card := T.card(T.BAD if float(b["shortage"]) > 0.0 else T.GOOD_COLORS["RAW"]); c.add_child(card)
		var v := VBoxContainer.new(); card.add_child(v)
		var top := HBoxContainer.new(); v.add_child(top)
		top.add_child(T.icon(T.RESOURCE_ICONS.get(r["id"], "resources"), 34))
		var n := T.label("%s (%s)" % [r["name"], r["unit"]], 16); n.add_theme_font_override("font", T.font("bold")); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(n)
		top.add_child(T.with_tip(T.label("demand %s" % T.qty(b["demand"], r["unit"]), 13, T.MUTED), "What the works needed last year"))
		v.add_child(_stacked_bar(b, r["unit"]))
		var parts := []
		for k in SOURCE_NAMES:
			if float(b[k]) > 0.0: parts.append("%s %s" % [SOURCE_NAMES[k], T.qty(b[k], r["unit"])])
		var extra := "   · stock %s" % T.qty(r["stock"], r["unit"]) + ("   · plan export %s" % T.qty(b["plan_export"], r["unit"]) if float(b["plan_export"]) > 0.0 else "")
		v.add_child(T.label(" · ".join(parts) + extra, 11, T.MUTED))


## One horizontal bar: how demand was covered (domestic, imports, stock, shortage).
func _stacked_bar(b: Dictionary, unit: String) -> Control:
	var total := 0.0
	for k in SOURCE_NAMES: total += float(b[k])
	var bar := HBoxContainer.new(); bar.add_theme_constant_override("separation", 0)
	bar.custom_minimum_size = Vector2(560, 16)
	var used := 0
	for k in SOURCE_NAMES:
		var w := int(round(560.0 * float(b[k]) / maxf(total, 1e-9)))
		if w <= 0: continue
		var seg := ColorRect.new(); seg.color = SOURCE_COLORS[k]; seg.custom_minimum_size = Vector2(w, 16)
		seg.tooltip_text = "%s %s\n%s" % [SOURCE_NAMES[k], T.qty(b[k], unit), SOURCE_TIPS[k]]; bar.add_child(seg); used += w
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
			h.add_child(T.label("  %s / %s · %s" % [T.qty(d["reserves"], game.reg.resource(res)["unit"]), T.qty(start, game.reg.resource(res)["unit"]), yl], 12, T.BAD if d["years_left"] >= 0.0 and d["years_left"] < 15.0 else T.MUTED))
