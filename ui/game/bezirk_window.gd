extends "res://ui/game/proto/proto_window.gd"
## Bezirk window: opens when a Bezirk is clicked on the map (the BUILD button opens it on "Build").
##   Overview – output, plan, workforce, population & mood, transport, wear, works (→ Kombinat window)
##   Build    – Bezirk projects (rail & road, housing estate, Kaufhalle, filters, power station, mining field)
##              and new works of a Kombinat
##   Works    – expand / modernise / overhaul each works, or import Western machinery for it
##   Projects – everything under way in the Bezirk: progress, funding, queue position, cancel
## Everything goes through game.execute({"type": "build" | "order_machinery" | …}).

const TAB_OVERVIEW := 0
const TAB_BUILD := 1
const TAB_WORKS := 2
const TAB_PROJECTS := 3
const FIN_NAMES := {"credit": "Credit", "cash": "Cash", "compensation": "Compensation"}

var bz := ""
var sel_works := ""          # works whose Western machinery offers are shown ("" = works list)
var financing := "credit"
var nw_index := 0            # selected Kombinat for a new works


func setup(h, bezirk_id: String, start_tab: int = 0) -> void:
	bz = bezirk_id
	tab = start_tab
	tab_names = ["Overview", "Build", "Works", "Projects"]
	var b: Dictionary = h.game.reg.bezirk(bezirk_id)
	base_setup(h, "Bezirk " + b["name"])


## Opens the Western machinery offers of one works (Works tab).
func show_machinery(factory_id: String) -> void:
	tab = TAB_WORKS; sel_works = factory_id
	refresh()


func build_content(y: float) -> float:
	match tab:
		TAB_OVERVIEW: return _overview(y)
		TAB_BUILD: return _build(y)
		TAB_WORKS: return _machinery(y) if sel_works != "" else _works(y)
		_: return _projects(y)


func _metrics() -> Dictionary:
	return game.bezirk_metrics()[bz]


func _bar(kind: String, value: float, txt: String, pos: Vector2, w: float = 280.0) -> void:
	var bar := ProtoBar.new(kind, Vector2(w, 26)); bar.value = value; bar.text = txt; bar.font_size = 15
	at(self, bar, pos, Vector2(w, 26))


func _small_button(label_text: String, cb: Callable, pos: Vector2, w: float, primary: bool = false, tip: String = "") -> Button:
	var b := T.action_button(label_text, cb, primary, int(w), 32)
	b.add_theme_font_size_override("font_size", 14); b.focus_mode = Control.FOCUS_NONE; b.tooltip_text = tip
	at(self, b, pos, Vector2(w, 32))
	return b


# ---------------- Overview ----------------
func _overview(y: float) -> float:
	var m := _metrics()
	var region: Dictionary = game.reg.region(m["region"])
	var x := key_row(y, 0, "Output", "money_m", "Industrial output of all works in the Bezirk (bn Mark a year).")
	var l := T.label_bold("%s bn" % T.money(m["output"]), 17); l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	at(self, l, Vector2(x, y + 4), Vector2(96, 28))
	var sub := T.label("%s · %d works" % [region["name"], m["factories"]], 13, T.MUTED); sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sub.clip_text = true; at(self, sub, Vector2(x + 106, y + 4), Vector2(190, 28))
	x = key_row(y + 36, 1, "Plan fulfilment", "plan_disc", "Output of the Bezirk's works against their plan targets.")
	var plan: float = m["plan"] / 100.0
	field("%.0f %%" % m["plan"], Vector2(x, y + 40), Vector2(280, 28), plan >= 1.0, T.INK if plan >= 1.0 else T.BAD, true, HORIZONTAL_ALIGNMENT_CENTER, 15)
	x = key_row(y + 72, 2, "Workforce", "workers", "Industrial workers and their output per head (thousand Mark).")
	field("%s workers · %.0f k M each" % [T.thousands(m["workers"] * 1000.0), m["productivity"]], Vector2(x, y + 76), Vector2(280, 28), false, T.INK, false, HORIZONTAL_ALIGNMENT_CENTER)
	x = key_row(y + 108, 3, "Population", "plattenbau_tile", "Inhabitants, their mood and flats built here this year. Below 35 % mood unrest is likely.")
	var flats := "" if m["flats"] < 1.0 else " · +%.0fk flats" % m["flats"]
	field("%.2f m · mood %.0f %%%s" % [m["population"], m["satisfaction"], flats], Vector2(x, y + 112), Vector2(280, 28), false, T.INK, false, HORIZONTAL_ALIGNMENT_CENTER)
	x = key_row(y + 144, 4, "Transport", "mode_transport", "Logistics (green bar): how well rail and road serve the works – poor logistics costs output.\nPollution hurts the mood; filters bring it down.")
	_bar("green", m["logistics"] / 100.0, "logistics %.0f · pollution %.0f" % [m["logistics"], m["pollution"]], Vector2(x, y + 149))
	x = key_row(y + 180, 5, "Plants", "build", "Wear (red bar) and technology of the works. Worn plants produce less; overhaul or modernise them.")
	_bar("red", m["wear"] / 100.0, "wear %.0f %% · technology %.0f" % [m["wear"], m["tech"]], Vector2(x, y + 185))
	var yy := y + 228.0
	rule(yy); yy += 10.0
	at(self, T.label("Works in this Bezirk", 16, T.ACCENT), Vector2(20, yy)); yy += 28.0
	var n := 0
	for fd in game.works():
		if fd["bezirk"] != bz or fd["good"] == null: continue
		var f: Dictionary = game.state["factories"][fd["id"]]
		var b := Button.new(); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s  –  %.2f bn M · tech %.0f · wear %.0f %%" % [fd["name"], f["actual"], f["tech"], f["wear"]]
		b.clip_text = true; b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 14); b.tooltip_text = "Open the Kombinat window"
		var kid: String = fd["kombinat"]
		b.pressed.connect(func(): hud.open_kombinat(kid))
		at(self, b, Vector2(20, yy), Vector2(520, 28)); yy += 32.0; n += 1
	if n == 0:
		text("No industrial works – only the residual economy (farms, crafts, services).", Vector2(20, yy), 13); yy += 26.0
	yy = maxf(yy + 14.0, 470.0)
	var active: int = game.bezirk_options(bz)["active"].size()
	var bb := T.action_button("Build here", func(): tab = TAB_BUILD; refresh(), true, 170)
	at(self, bb, Vector2(20, yy), Vector2(170, 44))
	var bp := T.action_button("Projects (%d)" % active, func(): tab = TAB_PROJECTS; refresh(), false, 150)
	at(self, bp, Vector2(200, yy), Vector2(150, 44))
	confirm_button(Vector2(488, yy - 4))
	return yy + 62.0


# ---------------- Build ----------------
func _build(y: float) -> float:
	var o: Dictionary = game.bezirk_options(bz)
	var fund: float = float(game.state["budget"]["construction"]) * float(game.macro()["NI"])
	text("Construction fund %.1f bn M a year (Economy → Construction) · projects here: %d of %d" % [fund, o["active"].size(), o["max"]], Vector2(20, y - 4), 13)
	var yy := y + 24.0
	for p in o["projects"]:
		var bg := ColorRect.new(); bg.color = Color(201 / 255.0, 184 / 255.0, 147 / 255.0, 0.18); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		at(self, bg, Vector2(8, yy), Vector2(544, 50))
		icon(p["icon"], 30, Vector2(18, yy + 10))
		var nm := T.label_bold(p["name"] + (" – " + p["deposit"] if p.has("deposit") else ""), 15)
		nm.clip_text = true; nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		at(self, nm, Vector2(58, yy + 4), Vector2(340, 22))
		var info := T.label("%.1f bn M · %d year%s · %.0f %% machines" % [p["cost"], p["years"], "" if int(p["years"]) == 1 else "s", float(p["machine_share"]) * 100.0], 13, T.MUTED)
		at(self, info, Vector2(58, yy + 26), Vector2(340, 18))
		var pid: String = p["id"]
		var b := _small_button("Build", func(): run({"type": "build", "project": pid, "bezirk": bz}, "%s started" % p["name"], game.reg.bezirk(bz)["name"]),
			Vector2(420, yy + 9), 120, p["available"], p["text"] + ("" if p["available"] else "\n" + p["reason"]))
		b.disabled = not p["available"]
		yy += 54.0
	yy += 4.0
	rule(yy); yy += 10.0
	at(self, T.label("New works", 16, T.ACCENT), Vector2(20, yy)); yy += 28.0
	var opts: Array = o["new_works"]
	nw_index = clampi(nw_index, 0, opts.size() - 1)
	var pick := OptionButton.new(); pick.focus_mode = Control.FOCUS_NONE; pick.add_theme_font_size_override("font_size", 14)
	for i in opts.size(): pick.add_item("%s (%s)" % [opts[i]["name"], T.GOOD_NAMES[opts[i]["good"]]], i)
	pick.select(nw_index)
	pick.item_selected.connect(func(i): nw_index = i; refresh())
	at(self, pick, Vector2(20, yy), Vector2(390, 32))
	var sel: Dictionary = opts[nw_index]
	var nb := _small_button("Found", func(): run({"type": "build", "project": "new_works", "bezirk": bz, "kombinat": sel["kombinat"]}, "New works started", sel["name"]),
		Vector2(420, yy), 120, not o["full"], o["new_works_text"])
	nb.disabled = o["full"]
	text("%.1f bn M · %d years · capacity %.1f bn M a year · workers from the Bezirk's other economy" % [sel["cost"], sel["years"], sel["capacity"]], Vector2(20, yy + 38), 13)
	yy = maxf(yy + 80.0, 470.0)
	confirm_button(Vector2(488, yy - 4))
	return yy + 62.0


# ---------------- Works ----------------
func _works(y: float) -> float:
	var o: Dictionary = game.bezirk_options(bz)
	var yy := y
	if o["works"].is_empty():
		text("No works here can be expanded – found a new works on the Build tab.", Vector2(20, yy), 14); yy += 30.0
	for w in o["works"]:
		var f: Dictionary = game.state["factories"][w["id"]]
		var nm := T.label_bold(w["name"], 15); nm.clip_text = true; nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		at(self, nm, Vector2(20, yy), Vector2(520, 22))
		var west: int = f.get("western", []).size()
		text("%.2f bn M capacity · technology %.0f · wear %.0f %%%s" % [f["output"], f["tech"], f["wear"], "" if west == 0 else " · %d Western installation%s" % [west, "" if west == 1 else "s"]],
			Vector2(20, yy + 22), 13)
		var col := 20.0
		for a in w["actions"]:
			var aid: String = a["id"]
			var tip := "%s\n%.2f bn M (machines %.2f) · %d year%s" % [a["text"], a["cost"], a["machines"], a["years"], "" if int(a["years"]) == 1 else "s"]
			if not a["available"]: tip += "\n" + a["reason"]
			var b := _small_button("%s %.2f" % [a["name"].split(" ")[0] if aid != "overhaul" else "Overhaul", a["cost"]],
				func(): run({"type": "build", "project": aid, "factory": w["id"]}, "%s started" % a["name"], w["name"]), Vector2(col, yy + 46), 124, aid == "expand", tip)
			b.disabled = not a["available"]
			col += 130.0
		var wid: String = w["id"]
		var has_offers: bool = game.machinery_options(wid).size() > 0
		var wb := _small_button("Western…", func(): show_machinery(wid), Vector2(col, yy + 46), 124, false,
			"Import Western machinery for this works" if has_offers else "No Western package fits this Kombinat")
		wb.disabled = not has_offers
		yy += 90.0
	yy = maxf(yy + 4.0, 470.0)
	confirm_button(Vector2(488, yy - 4))
	return yy + 62.0


func _machinery(y: float) -> float:
	var fd: Dictionary = game.work_def(sel_works)
	var back := _small_button("◂ Works", func(): sel_works = ""; refresh(), Vector2(20, y - 4), 100)
	back.tooltip_text = "Back to the works list"
	var hd := T.label_bold("Western machinery for " + fd["name"], 15); hd.clip_text = true; hd.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	at(self, hd, Vector2(130, y), Vector2(410, 24))
	var yy := y + 38.0
	var col := 20.0
	for fid in ["credit", "cash", "compensation"]:
		var on: bool = financing == fid
		var fin: Dictionary = {}
		for f in game.reg.machinery["financing"]:
			if f["id"] == fid: fin = f
		_small_button(FIN_NAMES[fid], func(): financing = fid; refresh(), Vector2(col, yy), 130, on, fin.get("text", ""))
		col += 136.0
	var mv: Dictionary = game.machinery_view()
	var res := T.label("reserves %.2f VM%s" % [mv["reserves"], " · CREDIT FREEZE" if mv["credit_freeze"] else ""], 13, T.BAD if mv["credit_freeze"] else T.MUTED)
	res.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; at(self, res, Vector2(col, yy + 7), Vector2(540 - col, 20))
	yy += 42.0
	for q0 in game.machinery_options(sel_works):
		var q: Dictionary = game.machinery_quote(q0["package"], sel_works, financing)
		var bg := ColorRect.new(); bg.color = Color(201 / 255.0, 184 / 255.0, 147 / 255.0, 0.18); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		at(self, bg, Vector2(8, yy), Vector2(544, 84))
		var nm := T.label_bold("%s  (%s)" % [q["name"], q["origin"]], 15); nm.clip_text = true
		at(self, nm, Vector2(20, yy + 4), Vector2(380, 22))
		if q["koko"]:
			var tag := T.label_bold("COCOM · KoKo", 13, T.BAD); tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			tag.tooltip_text = "On the embargo list: bought through front companies, dearer and a year slower.\nExposure risk %.0f %% of the limit per deal (heat now %.0f %%)." % [q["risk"] * 100.0, q["heat"] * 100.0]
			tag.mouse_filter = Control.MOUSE_FILTER_STOP
			at(self, tag, Vector2(400, yy + 5), Vector2(140, 20))
		var pay := "%.2f bn VM" % q["price"]
		if financing == "compensation": pay = "goods for %.2f VM a year × %d" % [q["comp_per_year"], q["comp_years"]]
		text("%s · arrives end of %d · tech +%.0f · capacity +%.0f %% · wear %+.0f · spare parts %.3f VM/yr" % [pay, q["arrive_year"], q["tech"], q["capacity"] * 100.0, q["wear"], q["spare"]],
			Vector2(20, yy + 26), 13, T.MUTED, 390)
		var pk: String = q["package"]
		var ob := _small_button("Order", _order.bind(pk, q["name"]), Vector2(420, yy + 26), 120, q["ok"], q["text"] + ("" if q["ok"] else "\n" + q["error"]))
		ob.disabled = not q["ok"]
		yy += 90.0
	yy = maxf(yy + 4.0, 470.0)
	confirm_button(Vector2(488, yy - 4))
	return yy + 62.0


func _order(package_id: String, pname: String) -> void:
	var r: Dictionary = game.execute({"type": "order_machinery", "package": package_id, "factory": sel_works, "financing": financing})
	if r["ok"]:
		hud.notify("Machinery ordered", "%s – arrives end of %d" % [pname, int(r["order"]["arrive_year"])], "good")
		if r.get("exposed", false): hud.notify("COCOM breach exposed", "A KoKo deal is uncovered – tension rises", "bad")
	else:
		hud.notify("Not possible", str(r.get("error", "")), "bad")
	hud.refresh()
	refresh()


# ---------------- Projects ----------------
func _projects(y: float) -> float:
	var yy := y
	var any := false
	for pr in game.construction_view():
		if pr.get("bezirk", "") != bz: continue
		any = true
		var nm := T.label_bold("%s: %s" % [pr["name"], pr["target_name"]], 15); nm.clip_text = true; nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		at(self, nm, Vector2(20, yy), Vector2(520, 22))
		progress(yy + 26, pr["progress"])
		var left: float = pr["years_left"]
		var eta := "stalled – no money or machines" if left < 0.0 else ("done this year" if left <= 1.0 else "about %.0f more years" % ceilf(left))
		var paid := "installing stockpiled machines" if pr["kind"] == "install" else "%.2f of %.2f bn M paid%s" % [pr["paid"], pr["cost"], "" if pr["overrun"] < 0.005 else " (overrun +%.2f)" % pr["overrun"]]
		text("%s · %s" % [paid, eta], Vector2(20, yy + 56), 13, T.BAD if left < 0.0 or pr["overrun"] > 0.005 else T.MUTED, 300)
		var pid: int = int(pr["id"])
		_small_button("First", func(): run({"type": "prioritise_project", "id": pid}, "Moved to the front", pr["name"]), Vector2(330, yy + 54), 100, false,
			"Pay this project first from the construction fund")
		_small_button("Cancel", func(): run({"type": "cancel_project", "id": pid}, "Project cancelled", "%.2f bn M are lost" % pr["paid"]), Vector2(440, yy + 54), 100, false,
			"Stop the project – money already spent is lost")
		yy += 98.0
	for o in game.machinery_view()["orders"]:
		if game.work_def(o["factory"])["bezirk"] != bz: continue
		any = true
		text("Western machinery on order: %s for %s – arrives end of %d (%s)" % [o["name"], o["works"], o["arrive_year"], FIN_NAMES.get(o["financing"], o["financing"])],
			Vector2(20, yy), 13, T.INK_SOFT); yy += 40.0
	if not any:
		text("Nothing under way in this Bezirk. Start projects on the Build and Works tabs.", Vector2(20, yy), 14); yy += 30.0
	yy = maxf(yy + 4.0, 470.0)
	confirm_button(Vector2(488, yy - 4))
	return yy + 62.0
