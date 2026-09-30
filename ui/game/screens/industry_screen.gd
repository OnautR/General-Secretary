extends "res://ui/game/screens/side_panel_base.gd"
## Industry side panel: Kombinate (with their works), Bezirke, stockpiles.
## Building goes through {"type": "build"}; the Bezirk window (map click) has the full build menu.

const ORIGINS := [["best", "Best available"], ["DOM", "Domestic"], ["EAST", "Soviet/RGW"], ["WEST", "Western"], ["cheapest", "Cheapest first"]]

var good_filter := ""
var open_kombinat := ""
var origin := "best"


func build() -> void:
	title = "Industry"; icon_name = "industry"
	subtitle = "Kombinate, works and Bezirke"
	add_tab("kombinate", "Kombinate", _kombinate)
	add_tab("regions", "Bezirke", _regions)
	add_tab("stock", "Stockpiles", _stock)


func build_header(box: VBoxContainer) -> void:
	var pg: Dictionary = game.productivity_by_good()
	box.add_child(T.label("OUTPUT PER WORKER (THOUSAND MARK)", 11, T.MUTED))
	var tip := "Output per worker in the %s industry (thousand Mark a year).\nModernisation and Western machinery raise it; wear and shortages lower it."
	tiles(box, [["Machines", "%.0f" % pg["MACH"], T.GOOD_COLORS["MACH"], 112, "good_MACH", tip % "machine-building"],
		["Raw mat.", "%.0f" % pg["RAW"], T.GOOD_COLORS["RAW"], 112, "good_RAW", tip % "raw materials & energy"],
		["Consumer", "%.0f" % pg["CONS"], T.GOOD_COLORS["CONS"], 112, "good_CONS", tip % "consumer goods"],
		["Arms", "%.0f" % pg.get("ARMS", 0.0), T.GOOD_COLORS["ARMS"], 112, "good_ARMS", tip % "arms"]])


# ---------------- Kombinate ----------------
func _kombinate(c: VBoxContainer) -> void:
	var fl := HBoxContainer.new(); c.add_child(fl)
	for g in ["", "MACH", "RAW", "CONS", "ARMS"]:
		var b := T.button("All" if g == "" else T.GOOD_NAMES[g].split(" ")[0], func(): good_filter = g; refresh(), 0, "" if g == "" else T.GOOD_ICONS[g])
		b.toggle_mode = true; b.set_pressed_no_signal(g == good_filter); fl.add_child(b)
		b.tooltip_text = "Show all Kombinate" if g == "" else "Only Kombinate producing " + T.GOOD_NAMES[g].to_lower()
	var busy := _busy()
	for k in game.kombinate():
		if k["id"] == "REST" or (good_filter != "" and k["good"] != good_filter): continue
		var card := T.card(T.GOOD_COLORS[k["good"]]); c.add_child(card)
		var v := VBoxContainer.new(); card.add_child(v)
		var top := HBoxContainer.new(); v.add_child(top)
		top.add_child(T.icon(T.GOOD_ICONS[k["good"]], 34))
		var n := T.label(k["name"], 16); n.add_theme_font_override("font", T.font("bold")); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; n.clip_text = true; top.add_child(n)
		top.add_child(T.with_tip(T.num("%.0f k M/worker" % k["productivity"], 17, T.GOOD if k["productivity_index"] >= 100.0 else T.BAD),
			"Output per worker: %.0f thousand Mark a year\n%.0f %% of 1970 (green = better than 1970)" % [k["productivity"], k["productivity_index"]]))
		var sub := HBoxContainer.new(); v.add_child(sub)
		var info := T.label("%.1f bn M · %.0fk workers · tech %.0f · wear %.0f%% · %.0f%% of 1970" % [k["output"], k["workers"], k["tech"], k["wear"], k["productivity_index"]], 12, T.MUTED)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sub.add_child(info)
		T.with_tip(info, "Output a year · workers · technology level · wear of the plants · productivity against 1970")
		var kid: String = k["id"]
		var det := T.button("Details", func(): get_parent().open_kombinat(kid)); det.tooltip_text = "Open the Kombinat window"
		sub.add_child(det)
		var is_open: bool = open_kombinat == k["id"]
		sub.add_child(T.with_tip(T.button(("Works ▴" if is_open else "Works ▾") + " (%d)" % k["sites"].size(), func(): open_kombinat = "" if is_open else k["id"]; refresh()),
			"Hide the works" if is_open else "Show the works of this Kombinat and upgrade them"))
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
			var status := "%s · %.2f bn M · tech %.0f · wear %.0f%%%s" % [s["bezirk_name"], s["output"], s["tech"], s["wear"], "" if s["western"] == 0 else " · %d Western" % s["western"]]
			if s["shortfall"] > 0.001: status += " · −%.0f%% %s" % [s["shortfall"] * 100.0, s["shortfall_reason"]]
			if busy.has(s["id"]): status += " · " + busy[s["id"]]
			left.add_child(T.with_tip(T.label(status, 11, T.BAD if s["shortfall"] > 0.001 else T.MUTED),
				"Bezirk · output a year · technology · wear%s" % (" · output lost to shortages" if s["shortfall"] > 0.001 else "")))
			for u in game.reg.construction["works_actions"]:
				var cost: Dictionary = game.works_cost(s["id"], u["id"])
				var b := T.button(u["name"].split(" ")[0] if u["id"] != "overhaul" else "Overhaul", func(): run({"type": "build", "project": u["id"], "factory": s["id"]}, "%s started." % u["name"]))
				b.tooltip_text = "%s\n%.2f bn M (machines %.2f) from the construction fund · %d year(s)" % [u["text"], cost["cost"], cost["machines"], cost["years"]]
				row.add_child(b)
			var sid: String = s["id"]; var sbz: String = s["bezirk"]
			var ic: Dictionary = game.works_cost(sid, "install")
			var ib := T.button("Install", func(): run({"type": "build", "project": "install", "factory": sid, "origin": origin}, "Stockpiled machines are being installed."))
			ib.tooltip_text = "%s\nNeeds %.2f bn M machines from the stockpile (%s first – Stockpiles tab)" % [game.reg.construction["install_stock"]["text"], ic["machines"], origin]
			row.add_child(ib)
			var wb := T.button("Western…", func(): _western(sbz, sid))
			wb.tooltip_text = "Import Western machinery for this works (Bezirk window)"
			wb.disabled = game.machinery_options(sid).is_empty()
			row.add_child(wb)


func _busy() -> Dictionary:
	var out := {}
	for pr in game.construction_view():
		out[pr["target"]] = "%s %.0f%%" % [pr["name"].to_lower(), float(pr["progress"]) * 100.0]
	return out


func _western(bz: String, factory_id: String) -> void:
	get_parent().show_bezirk(bz, 2)
	get_parent().info_window.show_machinery(factory_id)


# ---------------- Bezirke ----------------
func _regions(c: VBoxContainer) -> void:
	var m: Dictionary = game.bezirk_metrics()
	c.add_child(T.label("Click a Bezirk on the map – or Open below – to build there.", 12, T.MUTED))
	for b in game.reg.bezirke:
		var x: Dictionary = m[b["id"]]
		var card := T.card(T.GOOD_COLORS.get(x["dominant_good"], T.MUTED)); c.add_child(card)
		var v := VBoxContainer.new(); card.add_child(v)
		var top := HBoxContainer.new(); v.add_child(top)
		var n := T.label(b["name"], 15); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(n)
		top.add_child(T.label("%.1f bn M" % x["output"], 15))
		var bid: String = b["id"]
		top.add_child(T.with_tip(T.button("Open", func(): get_parent().show_bezirk(bid, 0)), "Open the Bezirk window: overview, build, works, projects"))
		var extra := "" if x["projects"] == 0 else " · %d project%s under way" % [x["projects"], "" if x["projects"] == 1 else "s"]
		v.add_child(T.label("%s · %.2f m people · %d works%s" % [game.reg.region(x["region"])["name"], x["population"], x["factories"], extra], 11, T.MUTED))
		for row in [["Logistics", x["logistics"], T.GOOD, "How well rail and road serve the Bezirk (100 = good). Poor logistics costs output."],
				["Pollution", minf(x["pollution"], 100.0), T.BAD, "Air and water pollution. Hurts the mood; filters bring it down."],
				["Wear", x["wear"], T.BAD, "Average wear of the plants. Maintenance, overhauls and modernisation bring it down."],
				["Mood", x["satisfaction"], T.ACCENT, "Mood of the people in this Bezirk. Below 35 unrest is likely."]]:
			var h := HBoxContainer.new(); v.add_child(h); h.tooltip_text = row[3]
			var l := T.label("%s %.0f" % [row[0], row[1]], 12); l.custom_minimum_size.x = 120; h.add_child(l)
			h.add_child(T.bar(row[1], 100.0, row[2], 260))


# ---------------- Stockpiles ----------------
func _stock(c: VBoxContainer) -> void:
	var st: Dictionary = game.stock()
	section(c, "Machines", "Machines bought on the RGW market or received as aid, by origin. Quality decides how much technology they add when installed.")
	var items := []
	for o in st["MACH"]:
		var od: Dictionary = game.reg.goods["MACH"]["origins"][o]
		items.append(["%s (quality ×%.1f)" % [od["name"], od["quality"]], "%.2f" % st["MACH"][o], T.INK, 180])
	tiles(c, items)
	var oh := HBoxContainer.new(); c.add_child(oh)
	oh.add_child(T.label("Install from: ", 13))
	for o in ORIGINS:
		var b := T.button(o[1], func(): origin = o[0]; refresh()); b.toggle_mode = true; b.set_pressed_no_signal(origin == o[0]); oh.add_child(b)
		b.tooltip_text = "“Install” on a works uses machines of this kind first"
	var note := T.label("Stockpiled machines (bought on the RGW market, received as aid) are installed with “Install” – quality counts. Western machinery comes as complete packages: Economy → Western machinery.", 11, T.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; c.add_child(note)
	section(c, "Raw materials & consumer goods", "Reserves held by the state. Raw materials bridge shortages; consumer goods go to the shops.")
	tiles(c, [["Raw materials", "%.2f" % st["RAW"], T.GOOD_COLORS["RAW"], 180], ["Consumer goods for shops", "%.2f" % st["CONS"], T.GOOD_COLORS["CONS"], 180]])
	c.add_child(T.with_tip(T.button("Release 0.5 raw materials to ease bottlenecks", func(): run({"type": "release_raw", "amount": 0.5}, "Raw materials released.")),
		"Hand 0.5 of the stockpiled raw materials to the works to bridge shortages"))
