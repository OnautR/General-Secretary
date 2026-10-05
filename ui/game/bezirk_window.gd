extends "res://ui/game/proto/proto_window.gd"
## Bezirk window: opens when a Bezirk is clicked on the map.
##   Overview – output, plan, workforce, population & mood, transport, wear, works (→ Kombinat window);
##              "Build here" opens the build menu with this Bezirk picked
##   Projects – everything under way in the Bezirk: progress, funding, pay first, cancel
## Building itself happens in the build menu (build_menu.gd).

const TAB_OVERVIEW := 0
const TAB_PROJECTS := 1

var bz := ""


func setup(h, bezirk_id: String, start_tab: int = 0) -> void:
	bz = bezirk_id
	tab = start_tab
	tab_names = ["Overview", "Projects"]
	var b: Dictionary = h.game.reg.bezirk(bezirk_id)
	base_setup(h, "Bezirk " + b["name"])


func build_content(y: float) -> float:
	return _overview(y) if tab == TAB_OVERVIEW else _projects(y)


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
	x = key_row(y + 180, 5, "Plants", "build", "Wear (red bar) and technology of the works. Worn plants produce less; overhaul them or renew their machines.")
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
	var bb := T.action_button("Build here", func(): hud.build_in(bz), true, 170)
	bb.tooltip_text = "Open the build menu with %s picked" % game.reg.bezirk(bz)["name"]
	at(self, bb, Vector2(20, yy), Vector2(170, 44))
	var bp := T.action_button("Projects (%d)" % active, func(): tab = TAB_PROJECTS; refresh(), false, 150)
	at(self, bp, Vector2(200, yy), Vector2(150, 44))
	confirm_button(Vector2(488, yy - 4))
	return yy + 62.0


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
		var paid := "free – machines from the stockpile" if pr["kind"] == "install" else "%.2f of %.2f bn M paid%s" % [pr["paid"], pr["cost"], "" if pr["overrun"] < 0.005 else " (overrun +%.2f)" % pr["overrun"]]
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
		text("Western machinery on order: %s for %s – arrives end of %d" % [o["name"], o["works"], o["arrive_year"]],
			Vector2(20, yy), 13, T.INK_SOFT); yy += 40.0
	if not any:
		text("Nothing under way in this Bezirk.", Vector2(20, yy), 14); yy += 30.0
		var bb := T.action_button("Build here", func(): hud.build_in(bz), true, 170)
		at(self, bb, Vector2(20, yy), Vector2(170, 44)); yy += 50.0
	yy = maxf(yy + 4.0, 470.0)
	confirm_button(Vector2(488, yy - 4))
	return yy + 62.0
