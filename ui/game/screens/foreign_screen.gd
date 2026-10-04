extends "res://ui/game/screens/screen_base.gd"
## Foreign policy & defence: Cold War tension, military, Moscow, Eastern bloc, the race with the West.

const Chart := preload("res://ui/game/chart.gd")
const STANCE := {-1.0: "orthodox", -0.5: "independent", 0.0: "unstable", 1.0: "reformist"}


func build() -> void:
	title = "Foreign policy & defence"; icon_name = "foreign"; subtitle = "Cold War, National People's Army, Warsaw Pact and RGW"
	add_page("overview", "Overview", _overview)
	add_page("military", "Military & border", _military)
	add_page("moscow", "Moscow", _moscow)
	add_page("bloc", "Eastern bloc", _bloc)
	add_page("west", "Race with the West", _west)
	add_page("sport", "Sport & science", _sport)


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


func _pct(v: float) -> String: return "%.0f %%" % (v * 100.0)


## The Federal Republic as a ghost opponent: scoreboard, prestige and its chart.
func _west(c: Control) -> void:
	var v: Dictionary = game.rivalry_view()
	var off: float = v["offset"]
	var last: Dictionary = {}
	for g in v["games"]:
		if g["done"]: last = g
	var medals := "–" if last.is_empty() else "%d : %d" % [int(last["gdr"]["total"]), int(last["frg"]["total"])]
	_tiles(c, [["Prestige", "%.0f" % v["prestige"], T.INK],
		["Your influence on prestige", "%+.0f" % off, T.BAD if off < -0.5 else (T.GOOD if off > 0.5 else T.INK)],
		["Income per head vs. FRG", _pct(v["ni_vs_frg"])], ["Consumption vs. FRG", _pct(v["c_vs_frg"])],
		["Last Olympics GDR : FRG", medals, T.INK]])
	var t := []; var s := []
	for w in game.weekly():
		if w.has("prestige"): t.append(float(w["t"])); s.append(float(w["prestige"]))
	var ch = Chart.new("Prestige of the Republic (historical curve + your influence)", Vector2(860, 200))
	ch.set_data(t, [{"name": "prestige", "values": s, "color": T.ACCENT}], "%.0f")
	c.add_child(ch)
	section(c, "Scoreboard: GDR against the Federal Republic", "Every year the Republic is measured against Bonn – in the West German TV every evening, in the medal tables, in space.")
	var grid := GridContainer.new(); grid.columns = 4
	grid.add_theme_constant_override("h_separation", 18); grid.add_theme_constant_override("v_separation", 6); c.add_child(grid)
	for h in ["", "GDR", "Federal Republic", ""]: grid.add_child(T.label(h, 13, T.MUTED))
	var y: int = game.year()
	var chip := _best_chip(v)
	var rows := [
		["National income per head", _pct(v["ni_vs_frg"]), "100 %", false],
		["Consumption per head", _pct(v["c_vs_frg"]), "100 %", false],
		["Olympic gold medals (so far)", str(v["gold_gdr"]), str(v["gold_frg"]), int(v["gold_gdr"]) > int(v["gold_frg"])],
		["World Cup 1974, Hamburg", {"win": "1 : 0", "great": "1 : 0, semi-final", "loss": "lost"}.get(v["worldcup"], "–"),
			"" if v["worldcup"] == "" else ("0 : 1" if v["worldcup"] != "loss" else "won"), v["worldcup"] in ["win", "great"]],
		["First German in space", str(v["space_year"]) if int(v["space_year"]) > 0 else "–", str(v["space_frg_year"]) if y >= int(v["space_frg_year"]) else "(%d)" % int(v["space_frg_year"]),
			int(v["space_year"]) > 0 and int(v["space_year"]) < int(v["space_frg_year"])],
		["Best memory chip", chip[0], chip[1], false],
	]
	for r in rows:
		grid.add_child(T.label(r[0], 14))
		grid.add_child(T.label(r[1], 14, T.ACCENT))
		grid.add_child(T.label(r[2], 14))
		grid.add_child(T.label("GDR ahead" if r[3] else "", 12, T.GOOD))
	c.add_child(T.rich("Prestige follows the Republic's historical triumphs – Munich, Sparwasser, Jähn, the medal flood of Moscow. " +
		"Doing better than history (more medals, earlier chips, defying the 1984 boycott) raises it, doing worse lowers it; your influence fades by a quarter each year. " +
		"It lifts satisfaction (%+.1f), negotiating power (%+.1f) and Politbüro backing (%+.1f) every year." % [off * float(v["per_point"]["SAT_per_point"]),
		off * float(v["per_point"]["VK_per_point"]), off * float(v["per_point"]["PB_per_point"])], 13))


## Best GDR chip so far and the West's best chip of the same year: [gdr, frg].
func _best_chip(v: Dictionary) -> Array:
	var gdr := "–"; var frg := "–"
	for m in v["milestones"]:
		if int(m["done"]) > 0: gdr = "%s (%d)" % [m["name"].split(" ")[0], int(m["done"])]
		if int(m["west_year"]) <= game.year(): frg = "%s (%d)" % [m["name"].split(" ")[0], int(m["west_year"])]
	return [gdr, frg]


## Elite sport, State Plan 14.25, the Olympic Games and the microelectronics programme.
func _sport(c: Control) -> void:
	var v: Dictionary = game.rivalry_view()
	_tiles(c, [["Athletes' strength", "%.2f" % v["strength"]], ["Olympic gold GDR : FRG", "%d : %d" % [int(v["gold_gdr"]), int(v["gold_frg"])]],
		["Chip programme progress", "%.1f" % v["progress"]]])
	section(c, "Elite sport", "Money for sports schools, clubs and coaches. Athletes take years: the strength moves a third of the way to the target each year.")
	_rival_levels(c, v["sport_levels"], int(v["sport"]), "sport",
		func(l: Dictionary) -> String: return "strength → %.2f · cost %+.1f %% of NI · satisfaction %+.1f/yr%s" % [l["target"], float(l["COST"]) * 100.0, l["SAT"],
			" · athletes may defect at the Games" if float(l["defect"]) > 0.0 else ""])
	section(c, "Doping (State Plan 14.25)", "Secret. Escalated doping wins more medals, but a scandal at the Games costs prestige, medals and negotiating power.")
	_rival_levels(c, v["doping_levels"], int(v["doping"]), "doping",
		func(l: Dictionary) -> String: return "medals ×%.2f · scandal risk %.0f %% per Games" % [l["medals"], float(l["risk"]) * 100.0])
	section(c, "Olympic Games", "Summer Games. Upcoming Games show what your athletes would win today.")
	var grid := GridContainer.new(); grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10); grid.add_theme_constant_override("v_separation", 10); c.add_child(grid)
	for g in v["games"]:
		var card := T.card(T.GOLD if g["done"] else T.PAPER_LINE); card.custom_minimum_size.x = 440; grid.add_child(card)
		var box := VBoxContainer.new(); card.add_child(box)
		box.add_child(T.label("%s %d" % [g["city"], g["year"]], 16))
		box.add_child(T.label(g["note"], 11, T.MUTED))
		var gdr := "stays away" if not g["attend"] else "%d medals (%d gold)%s" % [g["gdr"]["total"], g["gdr"]["gold"], "" if g["done"] else " expected"]
		var frg := "boycott" if g["frg_boycott"] else "%d medals (%d gold)" % [g["frg"]["total"], g["frg"]["gold"]]
		box.add_child(T.label("GDR: %s · FRG: %s" % [gdr, frg], 13, T.INK))
		if g["bloc_boycott"] and not g["done"]:
			var b := T.button("Defy the boycott" if not g["attend"] else "Follow Moscow", func(): game.execute({"type": "olympic_attendance", "year": g["year"], "attend": not g["attend"]}))
			b.tooltip_text = "Moscow expects the bloc to stay away. Going costs Moscow relations (the decision comes as an event in May %d)." % g["year"]
			box.add_child(b)
	section(c, "Microelectronics", "Progress per year by level, scaled by the science budget. A chip reached before its historical year raises prestige; every year late costs it. You can never beat the West to an invention.")
	_rival_levels(c, v["chip_levels"], int(v["chips"]), "chips",
		func(l: Dictionary) -> String: return "progress %.1f/yr · cost %+.1f %% of NI" % [l["rate"], float(l["COST"]) * 100.0])
	for m in v["milestones"]:
		var h := HBoxContainer.new(); c.add_child(h)
		var l := T.label(m["name"], 13); l.custom_minimum_size.x = 260; h.add_child(l)
		h.add_child(T.with_tip(T.bar(minf(float(v["progress"]), float(m["progress"])), float(m["progress"]), T.GOOD if int(m["done"]) > 0 else T.ACCENT, 260),
			"Progress %.1f of %.0f" % [v["progress"], m["progress"]]))
		var st := "in production %d" % int(m["done"]) if int(m["done"]) > 0 else "history: %d" % int(m["hist_year"])
		h.add_child(T.label("  %s · West: %d" % [st, int(m["west_year"])], 12, T.MUTED))


func _rival_levels(c: Control, levels: Array, cur: int, key: String, fx: Callable) -> void:
	for i in levels.size():
		var l: Dictionary = levels[i]
		var card := T.card(T.ACCENT if i == cur else T.PAPER_DARK); c.add_child(card)
		var h := HBoxContainer.new(); card.add_child(h)
		var info := VBoxContainer.new(); info.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(info)
		info.add_child(T.label("%d · %s" % [i, l["name"]], 15, T.ACCENT if i == cur else T.INK))
		info.add_child(T.label(l["text"], 12, T.MUTED))
		info.add_child(T.label(fx.call(l), 11, T.MUTED))
		var b := T.button("Active" if i == cur else "Choose", func(): game.execute({"type": "set_rivalry", "key": key, "level": i}), 110)
		b.tooltip_text = "This level is in force" if i == cur else "Switch to “%s” – applies to the next settled year" % l["name"]
		b.disabled = i == cur; h.add_child(b)
