extends "res://ui/game/screens/screen_base.gd"
## Foreign policy & defence: Cold War tension, military, Moscow, Eastern bloc.

const Chart := preload("res://ui/game/chart.gd")
const STANCE := {-1.0: "orthodox", -0.5: "independent", 0.0: "unstable", 1.0: "reformist"}


func build() -> void:
	title = "Foreign policy & defence"; icon_name = "foreign"; subtitle = "Cold War, National People's Army, Warsaw Pact and RGW"
	add_page("overview", "Overview", _overview)
	add_page("military", "Military & border", _military)
	add_page("moscow", "Moscow", _moscow)
	add_page("bloc", "Eastern bloc", _bloc)


func _v() -> Dictionary: return game.coldwar_view()


func _tiles(parent: Control, items: Array) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6); parent.add_child(h)
	for it in items: h.add_child(T.tile(it[0], it[1], it[2] if it.size() > 2 else T.INK, 140, it[3] if it.size() > 3 else "", it[4] if it.size() > 4 else ""))


func _overview(c: Control) -> void:
	var v := _v()
	var off: float = v["offset"]
	_tiles(c, [["Cold War tension", "%.0f" % v["tension"], T.BAD if float(v["tension"]) >= 65.0 else T.INK, "tension"],
		["Your influence on it", "%+.0f" % off, T.BAD if off > 0.5 else (T.GOOD if off < -0.5 else T.INK)],
		["Defence", v["defence_levels"][int(v["defence"])]["name"], T.INK, "defence"], ["Border", v["border_levels"][int(v["border"])]["name"], T.INK, "border"],
		["Moscow", "%.0f" % game.macro()["MB"], T.INK, "moscow"], ["Soviet pressure", "%.0f / %.0f" % [v["pressure"], v["pressure_limit"]], T.BAD if float(v["pressure"]) > 50.0 else T.INK]])
	var t := []; var s := []
	for w in game.weekly():
		if w.has("tension"): t.append(float(w["t"])); s.append(float(w["tension"]))
	var ch = Chart.new("Cold War tension (0 = détente, 100 = war scare)", Vector2(860, 220))
	ch.reference = 65.0; ch.reference_label = "credit gets dearer above your baseline"
	ch.set_data(t, [{"name": "tension", "values": s, "color": T.BAD}], "%.0f")
	c.add_child(ch)
	c.add_child(T.rich("Tension follows world events (détente, Helsinki 1975, NATO Double-Track 1979, war scare 1983, Gorbachev). " +
		"Your decisions push it up or down: higher tension makes Western credit dearer (%+.2f%% interest now) and lowers negotiating power; " % (float(v["interest_extra"]) * 100.0) +
		"lower tension helps with Bonn.", 13))


func _military(c: Control) -> void:
	var v := _v()
	section(c, "Defence budget (NVA)")
	c.add_child(T.label("Share of national income for the army. Changes apply to the next settled year.", 12, T.MUTED))
	_levels(c, v["defence_levels"], int(v["defence"]), "set_defence",
		func(l: Dictionary) -> String: return "Moscow %+d/yr · Politbüro %+d/yr · tension %+d/yr · resources %+.1f%% of NI" % [l["MB"], l["PB"], l["tension"], (float(l["mult"]) - 1.0) * 6.0])
	section(c, "Border regime")
	c.add_child(T.label("How tightly the border is sealed. Stricter = less emigration, but the West notices.", 12, T.MUTED))
	_levels(c, v["border_levels"], int(v["border"]), "set_border",
		func(l: Dictionary) -> String: return "emigration %+.0f%% · negotiating power %+d · satisfaction %+.1f · cost %+.1f%% of NI · tension %+d/yr" % [float(l["EMIG"]) * 100.0, l["VK"], l["SAT"], float(l["COST"]) * 100.0, l["tension"]])


func _levels(c: Control, levels: Array, cur: int, cmd: String, fx: Callable) -> void:
	for i in levels.size():
		var l: Dictionary = levels[i]
		var card := T.card(T.ACCENT if i == cur else T.PAPER_DARK); c.add_child(card)
		var h := HBoxContainer.new(); card.add_child(h)
		var info := VBoxContainer.new(); info.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(info)
		info.add_child(T.label("%d · %s" % [i, l["name"]], 15, T.ACCENT if i == cur else T.INK))
		info.add_child(T.label(l["text"], 12, T.MUTED))
		info.add_child(T.label(fx.call(l), 11, T.MUTED))
		var b := T.button("Active" if i == cur else "Choose", func(): game.execute({"type": cmd, "level": i}), 110)
		b.tooltip_text = "This level is in force" if i == cur else "Switch to “%s” – applies to the next settled year" % l["name"]
		b.disabled = i == cur; h.add_child(b)


func _moscow(c: Control) -> void:
	var v := _v()
	_tiles(c, [["Moscow relations", "%.0f" % game.macro()["MB"]], ["Reform course", "%.1f" % v["reform_score"]],
		["Soviet pressure", "%.0f" % v["pressure"], T.BAD if float(v["pressure"]) > 50.0 else T.INK]])
	var ir := HBoxContainer.new(); c.add_child(ir)
	ir.add_child(T.label("Intervention risk", 15))
	ir.add_child(T.info("Soviet pressure %.0f of %.0f. When the bar is full, Soviet troops intervene." % [v["pressure"], v["pressure_limit"]]))
	c.add_child(T.bar(float(v["pressure"]), float(v["pressure_limit"]), T.BAD, 600))
	if game.year() + 1 >= int(v["gorbachev_year"]):
		c.add_child(T.rich("[b]Gorbachev era:[/b] Moscow no longer threatens intervention – it now rewards reforms.", 14))
	else:
		c.add_child(T.rich("Until %d, Moscow watches every reform. Pressure builds when Moscow relations fall below 40 [b]and[/b] you run a reform course (enterprise autonomy, performance pay, price reform, travel easing, self-financing, private firms). Influence in the Eastern bloc softens it. At 100 Soviet troops intervene – as in 1953 and in Prague 1968 – and your time is over." % int(v["gorbachev_year"]), 13))
	c.add_child(T.rich("Moscow likes: defence spending, a firm stance in crises, good relations in the bloc. Moscow dislikes: reforms (before 1985), Western dependence, deficits in RGW trade.", 12))


func _bloc(c: Control) -> void:
	var v := _v()
	c.add_child(T.rich("Good relations lower RGW prices (now ×%.2f) and help with Moscow. Reforms please reformist and annoy orthodox regimes. One action per country and year." % v["rgw_price_factor"], 13))
	var grid := GridContainer.new(); grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10); grid.add_theme_constant_override("v_separation", 10); c.add_child(grid)
	for k in v["countries"]:
		var card := T.card(T.ACCENT); card.custom_minimum_size.x = 440; grid.add_child(card)
		var box := VBoxContainer.new(); card.add_child(box)
		var top := HBoxContainer.new(); box.add_child(top)
		var n := T.label(k["name"], 17); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(n)
		top.add_child(T.with_tip(T.label(STANCE.get(float(k["stance"]), ""), 12, T.MUTED), "Course of this regime: reformist regimes like your reforms, orthodox ones dislike them"))
		box.add_child(T.label("%s · %s" % [k["leader"], k["note"]], 11, T.MUTED))
		for row in [["Relation", float(k["relation"]), T.GOOD], ["Influence", float(k["influence"]), T.ACCENT]]:
			var h := HBoxContainer.new(); box.add_child(h)
			h.tooltip_text = "Relation: how friendly the regime is to you – good relations lower RGW prices." if row[0] == "Relation" else "Influence: your weight in their politics – softens Soviet pressure."
			var l := T.label("%s %.0f" % [row[0], row[1]], 12); l.custom_minimum_size.x = 100; h.add_child(l)
			h.add_child(T.bar(row[1], 100.0, row[2], 300))
		var acts := HBoxContainer.new(); box.add_child(acts)
		for a in v["actions"]:
			var cost: Dictionary = a["cost"]
			var ctext := ("%.1f XTR" % cost["xtr"]) if cost.has("xtr") else (("%.0f backing" % cost["backing"]) if cost.has("backing") else ("%.1f machines" % cost["machines"]))
			var b := T.button(a["name"].split(" ")[0], func(): _do(k["id"], a["id"]))
			b.tooltip_text = "%s\n%s\nCost: %s · relation +%d · influence +%d" % [a["name"], a["text"], ctext, a["relation"], a["influence"]]
			b.disabled = a["id"] in k["done"]; acts.add_child(b)


func _do(country: String, action: String) -> void:
	var r: Dictionary = game.execute({"type": "bloc_action", "country": country, "action": action})
	if not r["ok"]:
		content.add_child(T.label(r["error"], 13, T.BAD))
