extends "res://ui/game/screens/side_panel_base.gd"
## Industry side panel: Kombinate (with their works), regions, stockpiles.

const ORIGINS := [["best", "Best available"], ["DOM", "Domestic"], ["EAST", "Soviet/RGW"], ["WEST", "Western"], ["cheapest", "Cheapest first"]]

var good_filter := ""
var open_kombinat := ""
var origin := "best"


func build() -> void:
	title = "Industry"; icon_name = "industry"
	subtitle = "Kombinate, works and regions"
	add_tab("kombinate", "Kombinate", _kombinate)
	add_tab("regions", "Regions", _regions)
	add_tab("stock", "Stockpiles", _stock)


func build_header(box: VBoxContainer) -> void:
	var pg: Dictionary = game.productivity_by_good()
	box.add_child(T.label("OUTPUT PER WORKER (THOUSAND MARK)", 11, T.MUTED))
	tiles(box, [["Machines", "%.0f" % pg["MACH"], T.GOOD_COLORS["MACH"], 112, "good_MACH"],
		["Raw mat.", "%.0f" % pg["RAW"], T.GOOD_COLORS["RAW"], 112, "good_RAW"],
		["Consumer", "%.0f" % pg["CONS"], T.GOOD_COLORS["CONS"], 112, "good_CONS"],
		["Arms", "%.0f" % pg.get("ARMS", 0.0), T.GOOD_COLORS["ARMS"], 112, "good_ARMS"]])


# ---------------- Kombinate ----------------
func _kombinate(c: VBoxContainer) -> void:
	var fl := HBoxContainer.new(); c.add_child(fl)
	for g in ["", "MACH", "RAW", "CONS", "ARMS"]:
		var b := T.button("All" if g == "" else T.GOOD_NAMES[g].split(" ")[0], func(): good_filter = g; refresh(), 0, "" if g == "" else T.GOOD_ICONS[g])
		b.toggle_mode = true; b.set_pressed_no_signal(g == good_filter); fl.add_child(b)
	var busy := _busy()
	for k in game.kombinate():
		if k["id"] == "REST" or (good_filter != "" and k["good"] != good_filter): continue
		var card := T.card(T.GOOD_COLORS[k["good"]]); c.add_child(card)
		var v := VBoxContainer.new(); card.add_child(v)
		var top := HBoxContainer.new(); v.add_child(top)
		top.add_child(T.icon(T.GOOD_ICONS[k["good"]], 34))
		var n := T.label(k["name"], 16); n.add_theme_font_override("font", T.font("bold")); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; n.clip_text = true; top.add_child(n)
		top.add_child(T.num("%.0f k M/worker" % k["productivity"], 17, T.GOOD if k["productivity_index"] >= 100.0 else T.BAD))
		var sub := HBoxContainer.new(); v.add_child(sub)
		var info := T.label("%.1f bn M · %.0fk workers · tech %.0f · %.0f%% of 1970" % [k["output"], k["workers"], k["tech"], k["productivity_index"]], 12, T.MUTED)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sub.add_child(info)
		var kid: String = k["id"]
		var det := T.button("Details", func(): get_parent().open_kombinat(kid)); det.tooltip_text = "Open the Kombinat window"
		sub.add_child(det)
		var is_open: bool = open_kombinat == k["id"]
		sub.add_child(T.button(("Works ▴" if is_open else "Works ▾") + " (%d)" % k["sites"].size(), func(): open_kombinat = "" if is_open else k["id"]; refresh()))
		if not is_open: continue
		var inputs := []
		for r in k["inputs"]: inputs.append(game.reg.resource(r)["name"] + ("*" if r in k["critical"] else ""))
		if inputs.size() > 0:
			v.add_child(T.label("Inputs: " + ", ".join(inputs) + "   (* critical)", 11, T.MUTED))
		for s in k["sites"]:
			v.add_child(HSeparator.new())
			var row := HBoxContainer.new(); v.add_child(row)
			var left := VBoxContainer.new(); left.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(left)
			left.add_child(T.label(s["name"], 13))
			var status := "%s · %.2f bn M · tech %.0f" % [s["bezirk_name"], s["output"], s["tech"]]
			if s["shortfall"] > 0.001: status += " · −%.0f%% %s" % [s["shortfall"] * 100.0, s["shortfall_reason"]]
			if busy.has(s["id"]): status += " · " + busy[s["id"]]
			left.add_child(T.label(status, 11, T.BAD if s["shortfall"] > 0.001 else T.MUTED))
			for u in game.reg.upgrade_types:
				var cost: Dictionary = game.upgrade_cost(s["id"], u["id"])
				var b := T.button(u["name"].split(" ")[0], func(): run({"type": "upgrade_factory", "factory": s["id"], "upgrade": u["id"], "origin": origin}, "%s started." % u["name"]))
				b.tooltip_text = "%s\nMachines %.2f · raw materials %.2f · %d year(s)" % [u["text"], cost["machines"], cost["raw"], cost["years"]]
				row.add_child(b)


func _busy() -> Dictionary:
	var out := {}
	for pr in game.state["projects"]:
		out[pr["target"]] = "%s until %d" % [pr["type"], pr["done_year"]]
	return out


# ---------------- Regions ----------------
func _regions(c: VBoxContainer) -> void:
	var m: Dictionary = game.region_metrics()
	var busy := _busy()
	for r in game.reg.regions:
		var x: Dictionary = m[r["id"]]
		var card := T.card(T.GOOD_COLORS.get(x["dominant_good"], T.MUTED)); c.add_child(card)
		var v := VBoxContainer.new(); card.add_child(v)
		var top := HBoxContainer.new(); v.add_child(top)
		var n := T.label(r["name"], 15); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(n)
		top.add_child(T.label("%.1f bn M" % x["output"], 15))
		v.add_child(T.label("Bezirke: " + ", ".join(r["bezirke"]) + " · %.2f m people · %d works" % [x["population"], x["factories"]], 11, T.MUTED))
		for row in [["Logistics", x["logistics"], T.GOOD], ["Pollution", minf(x["pollution"], 100.0), T.BAD], ["Satisfaction", x["satisfaction"], T.ACCENT]]:
			var h := HBoxContainer.new(); v.add_child(h)
			var l := T.label("%s %.0f" % [row[0], row[1]], 12); l.custom_minimum_size.x = 120; h.add_child(l)
			h.add_child(T.bar(row[1], 100.0, row[2], 260))
		var bottom := HBoxContainer.new(); v.add_child(bottom)
		for rp in game.reg.region_projects:
			var b := T.button(rp["name"], func(): run({"type": "region_project", "region": r["id"], "project": rp["id"]}, "%s started." % rp["name"]))
			b.tooltip_text = "%s\nRaw %.2f · machines %.2f · %d year" % [rp["text"], rp["raw_cost"], rp["machines_cost"], rp["years"]]
			bottom.add_child(b)
		if busy.has(r["id"]): bottom.add_child(T.label("  " + busy[r["id"]], 12, T.MUTED))


# ---------------- Stockpiles ----------------
func _stock(c: VBoxContainer) -> void:
	var st: Dictionary = game.stock()
	section(c, "Machines")
	var items := []
	for o in st["MACH"]:
		var od: Dictionary = game.reg.goods["MACH"]["origins"][o]
		items.append(["%s (quality ×%.1f)" % [od["name"], od["quality"]], "%.2f" % st["MACH"][o], T.INK, 180])
	tiles(c, items)
	var oh := HBoxContainer.new(); c.add_child(oh)
	oh.add_child(T.label("Use for upgrades: ", 13))
	for o in ORIGINS:
		var b := T.button(o[1], func(): origin = o[0]; refresh()); b.toggle_mode = true; b.set_pressed_no_signal(origin == o[0]); oh.add_child(b)
	var r := HBoxContainer.new(); c.add_child(r)
	var share: float = game.state["levers"]["r_mach"]
	var rl := T.label("Domestic machine output kept in reserve: %.0f%%" % (share * 100.0), 13); rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r.add_child(rl)
	r.add_child(T.button("−", func(): run({"type": "set_lever", "key": "r_mach", "value": share - 0.1}), 36))
	r.add_child(T.button("+", func(): run({"type": "set_lever", "key": "r_mach", "value": share + 0.1}), 36))
	c.add_child(T.label("Reserved machines are not installed across all works – use them for targeted upgrades.", 11, T.MUTED))
	section(c, "Raw materials & consumer goods")
	tiles(c, [["Raw materials", "%.2f" % st["RAW"], T.GOOD_COLORS["RAW"], 180], ["Consumer goods for shops", "%.2f" % st["CONS"], T.GOOD_COLORS["CONS"], 180]])
	c.add_child(T.button("Release 0.5 raw materials to ease bottlenecks", func(): run({"type": "release_raw", "amount": 0.5}, "Raw materials released.")))
