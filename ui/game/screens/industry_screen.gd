extends "res://ui/game/screens/side_panel_base.gd"
## Industry side panel: Kombinate (with their works), Bezirke, stockpiles.
## Information only: building happens in the build menu ("Build…" on a Kombinat opens it).

var good_filter := ""
var open_kombinat := ""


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
			"Hide the works" if is_open else "Show the works of this Kombinat"))
		var bkey: String = "new_works:" + kid if k["sector"] not in game.reg.construction["new_works"]["excluded_sectors"] else "expand"
		sub.add_child(T.with_tip(T.button("Build…", func(): get_parent().open_build_menu(bkey)),
			"Open the build panel: a new works of this Kombinat"))
		sub.add_child(T.with_tip(T.button("Machines…", func(): get_parent().open_machines(kid)),
			"Update machines: which machines this Kombinat runs on (production method)"))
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


func _busy() -> Dictionary:
	var out := {}
	for pr in game.construction_view():
		out[pr["target"]] = "%s %.0f%%" % ["modernising" if pr["kind"] == "install" else pr["name"].to_lower(), float(pr["progress"]) * 100.0]
	return out


# ---------------- Bezirke ----------------
func _regions(c: VBoxContainer) -> void:
	var m: Dictionary = game.bezirk_metrics()
	c.add_child(T.label("Open shows a Bezirk's figures and projects; building is in the build menu (BUILD).", 12, T.MUTED))
	for b in game.reg.bezirke:
		var x: Dictionary = m[b["id"]]
		var card := T.card(T.GOOD_COLORS.get(x["dominant_good"], T.MUTED)); c.add_child(card)
		var v := VBoxContainer.new(); card.add_child(v)
		var top := HBoxContainer.new(); v.add_child(top)
		var n := T.label(b["name"], 15); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(n)
		top.add_child(T.label("%.1f bn M" % x["output"], 15))
		var bid: String = b["id"]
		top.add_child(T.with_tip(T.button("Open", func(): get_parent().show_bezirk(bid, 0)), "Open the Bezirk window: overview and projects"))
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
	var note := T.label("Stockpiled machines (bought on the RGW market, received as aid) step in automatically when domestic machine-building cannot deliver the upkeep of the works. New machines for a Kombinat: Update machines (Machines… on a Kombinat).", 11, T.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; c.add_child(note)
	section(c, "Raw materials & consumer goods", "Reserves held by the state. Raw materials bridge shortages; consumer goods go to the shops.")
	tiles(c, [["Raw materials", "%.2f" % st["RAW"], T.GOOD_COLORS["RAW"], 180], ["Consumer goods for shops", "%.2f" % st["CONS"], T.GOOD_COLORS["CONS"], 180]])
	c.add_child(T.with_tip(T.button("Release 0.5 raw materials to ease bottlenecks", func(): run({"type": "release_raw", "amount": 0.5}, "Raw materials released.")),
		"Hand 0.5 of the stockpiled raw materials to the works to bridge shortages"))
