extends "res://ui/game/proto/proto_window.gd"
## The Federal Republic: opens when the FRG is clicked on the zoomed-out Europe map.
##   Comparison – the GDR against the FRG: people, income, consumption, growth, emigration, sport, space, chips
##   Government – Chancellor, coalition, foreign minister, president, Bonn's line, permanent representatives
##   Relations  – recognition of the GDR 1971–75, German policy, tension, credits, the German-German timeline
##   Voices     – the latest Stasi mood report
## Read-only: everything comes from game.frg_view().

const TAB_COMPARISON := 0
const TAB_GOVERNMENT := 1
const TAB_RELATIONS := 2
const TAB_VOICES := 3


func setup(h, start_tab: int = 0) -> void:
	tab = start_tab
	tab_names = ["Comparison", "Government", "Relations", "Voices"]
	base_setup(h, "Federal Republic of Germany")


func build_content(y: float) -> float:
	var v: Dictionary = game.frg_view()
	match tab:
		TAB_COMPARISON: return _comparison(y, v)
		TAB_GOVERNMENT: return _government(y, v)
		TAB_RELATIONS: return _relations(y, v)
		_: return _voices(y, v)


## One comparison row: caption, GDR value (gold when ahead), FRG value.
func _row(y: float, i: int, cap: String, gdr: String, frg: String, ahead: bool = false, tip: String = "") -> void:
	if i % 2 == 0:
		var bg := ColorRect.new(); bg.color = Color(201 / 255.0, 184 / 255.0, 147 / 255.0, 0.22); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		at(self, bg, Vector2(8, y), Vector2(544, 32))
	var c := caption(cap, Vector2(8, y - 2), 200.0)
	if tip != "": T.with_tip(c, cap + "\n" + tip)
	field(gdr, Vector2(220, y + 3), Vector2(158, 26), ahead, T.INK, ahead, HORIZONTAL_ALIGNMENT_CENTER)
	field(frg, Vector2(386, y + 3), Vector2(158, 26), false, T.INK, false, HORIZONTAL_ALIGNMENT_CENTER)


func _pct(x: float) -> String: return "%.0f %%" % (x * 100.0)


func _comparison(y: float, v: Dictionary) -> float:
	var h1 := T.label("GDR", 14, T.ACCENT); h1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	at(self, h1, Vector2(220, y), Vector2(158, 20))
	var h2 := T.label("Federal Republic", 14, T.MUTED); h2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	at(self, h2, Vector2(386, y), Vector2(158, 20))
	y += 24.0
	var last: Dictionary = v["last_games"]
	var rows := [
		["Population", "%.1f m" % v["pop_gdr"], "%.1f m" % v["pop_frg"], false, ""],
		["Income per head", _pct(v["ni_vs_frg"]), "100 %", false, "National income per head as a share of the Federal Republic (official GDR figures)."],
		["Consumption per head", _pct(v["c_vs_frg"]), "100 %", false, "What people can buy – and what they see on West German TV every evening."],
		["Growth last year", "%+.1f %%" % (float(v["g_gdr"]) * 100.0), "%+.1f %%" % (float(v["g_frg"]) * 100.0), float(v["g_gdr"]) > float(v["g_frg"]), ""],
		["Emigration", "%s a year" % T.thousands(v["emigration"]), "receives them", false, "People leaving the GDR for the West, legally or not."],
		["Olympic gold", str(v["gold_gdr"]), str(v["gold_frg"]), int(v["gold_gdr"]) > int(v["gold_frg"]), "Gold medals at all summer Games so far."],
	]
	if not last.is_empty():
		rows.append(["%s %d" % [last["city"], last["year"]], "stayed away" if not last["attend"] else "%d medals" % last["gdr"]["total"],
			"boycott" if last["frg_boycott"] else "%d medals" % last["frg"]["total"],
			last["attend"] and (last["frg_boycott"] or int(last["gdr"]["total"]) > int(last["frg"]["total"])), "The last summer Games."])
	if v["worldcup"] != "":
		rows.append(["World Cup 1974", "1 : 0" if v["worldcup"] != "loss" else "lost", "0 : 1" if v["worldcup"] != "loss" else "won", v["worldcup"] != "loss", "Hamburg, 22 June 1974 – the only match between the two teams."])
	var space_frg: String = str(v["space_frg_year"]) if int(v["year"]) > int(v["space_frg_year"]) else "–"
	rows.append(["German in space", str(v["space_year"]) if int(v["space_year"]) > 0 else "–", space_frg,
		int(v["space_year"]) > 0 and int(v["space_year"]) < int(v["space_frg_year"]), "Sigmund Jähn (Interkosmos) – Ulf Merbold (Spacelab, 1983)."])
	rows.append(["Best memory chip", v["chip"].split(" (")[0].replace(" memory chip", "") if v["chip"] != "" else "–",
		v["west_chip"].split(" (")[0].replace(" memory chip", "") if v["west_chip"] != "" else "–", false, "GDR: %s · West: %s" % [v["chip"], v["west_chip"]]])
	for i in rows.size():
		var r: Array = rows[i]
		_row(y, i, r[0], r[1], r[2], r[3], r[4])
		y += 32.0
	y += 10.0
	rule(y); y += 10.0
	var gap: float = 1.0 / maxf(0.05, float(v["c_vs_frg"]))
	var tv := "West German TV shows a country that consumes %.1f times as much per head. It pulls expectations up ×%.2f this year" % [gap, v["tv_factor"]]
	tv += " – damped by last year's triumph." if float(v["circus"]) > 0.0 else "."
	var l := text(tv, Vector2(20, y), 13, T.INK); l.custom_minimum_size.x = 520
	return y + 64.0


func _government(y: float, v: Dictionary) -> float:
	var g: Dictionary = v["government"]
	var items := [["Chancellor", "%s (%s)" % [g["chancellor"], g["party"]]], ["Coalition", g["coalition"]], ["Foreign minister", g["foreign"]],
		["Federal President", g["president"]]]
	var rep: Dictionary = v["representatives"]
	if not rep.is_empty():
		items.append(["In East Berlin", "Permanent representative %s" % rep["frg"]])
		items.append(["Ours in Bonn", rep["gdr"]])
	for i in items.size():
		if i % 2 == 0:
			var bg := ColorRect.new(); bg.color = Color(201 / 255.0, 184 / 255.0, 147 / 255.0, 0.22); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			at(self, bg, Vector2(8, y), Vector2(544, 32))
		caption(items[i][0], Vector2(8, y - 2), 160.0)
		var l := T.label(items[i][1], 15); l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; l.clip_text = true
		at(self, l, Vector2(184, y), Vector2(360, 32))
		y += 32.0
	y += 12.0
	rule(y); y += 10.0
	var hd := T.label("Bonn's line", 16, T.ACCENT); at(self, hd, Vector2(20, y), Vector2(520, 22)); y += 26.0
	text(g["line"], Vector2(20, y), 14, T.INK)
	return y + 80.0


func _relations(y: float, v: Dictionary) -> float:
	var opt: Dictionary = game.reg.option(v["german_policy"])
	var x := key_row(y, 0, "German policy", "lens_diplomacy", "Your core law on the German question – it sets the pace of recognition 1971–75.")
	field(opt.get("name", v["german_policy"]), Vector2(x, y + 4), Vector2(290, 28), false, T.INK, true, HORIZONTAL_ALIGNMENT_CENTER)
	x = key_row(y + 36, 1, "Recognised by", "lens_politics", "States with diplomatic relations with the GDR. Ahead of history: more negotiating power; behind: less.")
	var d: float = float(v["states"]) - float(v["states_hist"])
	field("%.0f states (history %.0f)" % [v["states"], v["states_hist"]], Vector2(x, y + 40), Vector2(290, 28), d > 0.5, T.BAD if d < -0.5 else T.INK, false, HORIZONTAL_ALIGNMENT_CENTER)
	x = key_row(y + 72, 2, "Tension", "warning", "Cold War tension (0–100).")
	field("%.0f" % v["tension"], Vector2(x, y + 76), Vector2(290, 28), false, T.INK, false, HORIZONTAL_ALIGNMENT_CENTER)
	x = key_row(y + 108, 3, "Western debt", "money_m", "Most of it with West German banks.")
	field("%.1f bn VM · negotiating power %.0f" % [v["debt"], v["VK"]], Vector2(x, y + 112), Vector2(290, 28), false, T.INK, false, HORIZONTAL_ALIGNMENT_CENTER)
	y += 152.0
	var hd := T.label("Recognition", 16, T.ACCENT); at(self, hd, Vector2(20, y), Vector2(520, 22)); y += 26.0
	for m in v["recognition"]:
		var done: int = int(m["done"])
		var due := int(v["year"]) > int(m["year"])
		var st := "%d" % done if done > 0 else ("overdue" if due else "expected %d" % int(m["year"]))
		var col: Color = T.GOOD if done > 0 and done <= int(m["year"]) else (T.BAD if (done > 0 or due) else T.MUTED)
		var l := T.label("%s  ·  %s" % [m["name"], st], 14, col); at(self, l, Vector2(28, y), Vector2(500, 22)); y += 22.0
	y += 8.0
	hd = T.label("Between the two German states", 16, T.ACCENT); at(self, hd, Vector2(20, y), Vector2(520, 22)); y += 26.0
	for e in v["timeline"]:
		var line := "%d  %s" % [int(e["year"]), e["text"]]
		var l := T.label(line, 13, T.INK); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		at(self, l, Vector2(28, y), Vector2(510, 0))
		y += 20.0 * ceilf(T.font("body").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x / 500.0) + 2.0
	return y + 16.0


func _voices(y: float, v: Dictionary) -> float:
	var rep: Dictionary = v["report"]
	if rep.is_empty() or rep.get("voices", []).is_empty():
		text("No mood report yet – the Ministry for State Security reports at the end of the year.", Vector2(20, y), 14)
		return y + 60.0
	var hd := T.label("Mood report %d – Ministry for State Security, analysis department" % int(rep["year"]), 15, T.ACCENT)
	at(self, hd, Vector2(20, y), Vector2(520, 22)); y += 30.0
	for vc in rep["voices"]:
		var who := T.label(vc["who"], 13, T.MUTED); at(self, who, Vector2(20, y), Vector2(520, 18)); y += 20.0
		var l := text(vc["text"], Vector2(28, y), 15, T.INK, 510.0)
		l.add_theme_font_override("font", T.font("serif"))
		y += 24.0 * ceilf(float(vc["text"].length()) / 62.0) + 14.0
	return y + 10.0
