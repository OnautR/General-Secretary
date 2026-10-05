extends "res://ui/game/screens/screen_base.gd"
## The race with the West (core/systems/race_system.gd). Pages:
##   Scoreboard   – the duel with the Federal Republic (categories won, a red/blue bar), our overall rank as a big
##                  medal, prestige on a dial with what it does next year, one tile per category (rank medal,
##                  change, value, gap to the FRG, GDR–FRG sparkline), the next Games and the trophy shelf
##   League table – all thirteen countries: overall rank and change, flag, bloc, a rank medal per category, points;
##                  a click pins a country into the charts
##   Charts       – one race chart per category (+ prestige); pin chips above; a tile click opens its chart big
##   Olympics     – the sports programme (strength, funding −/+, sports medicine), every Summer Games' medal table
##   Trophies     – every trophy, won or still to win
## Reads game.race_view(); the funding stepper is a set_budget command.

const W := preload("res://ui/game/proto/race_widgets.gd")
const RaceChart := preload("res://ui/game/race_chart.gd")
const GDR_COL := Color("#c0392b")
const FRG_COL := Color("#1f5fa8")
const EFFECT_NAMES := {"SAT": "Satisfaction", "LOY": "Loyalty", "VK": "Negotiating power", "MB": "Moscow relations"}
const PART_NAMES := {"living": "Living standard", "cars": "Cars", "tech": "Technology", "growth": "Growth", "olympics": "Olympics", "moments": "Great moments"}
const DOPING := ["Clean – no sports medicine programme", "Sports medicine programme (State Plan 14.25)", "Programme expanded – risk of scandal at every Games"]

var v: Dictionary = {}
var pins: Array = []
var focus := ""            # category shown big on the Charts page
var _sig := ""


func build() -> void:
	title = "Race with the West"; icon_name = "trophy"; subtitle = "Systemwettbewerb – the GDR against twelve countries of both blocs"
	custom_minimum_size = Vector2(1600, 900)
	add_page("scoreboard", "Scoreboard", _scoreboard, "The duel with the Federal Republic, our rank, prestige and the five disciplines")
	add_page("table", "League table", _table, "All thirteen countries in all five categories")
	add_page("charts", "Charts", _charts, "Every country's course in every category since 1970")
	add_page("olympics", "Olympics", _olympics, "Sports programme and the medal tables of the Summer Games")
	add_page("trophies", "Trophies", _trophies, "What we have won – and what is still to win")


## Rebuild only when something visible changed (the HUD refreshes every game week).
func refresh() -> void:
	var sg := JSON.stringify([current, game.year(), game.state["race"]["games"].size(), game.state["race"]["trophies"].size(), pins, focus,
		snappedf(float(game.state["budget"]["sport"]), 0.0001), int(game.state["race"]["doping"]), snappedf(float(game.state["race"]["pulse"]), 0.1)])
	if sg == _sig: return
	_sig = sg
	v = game.race_view()
	if absf(float(v["prestige"])) < 0.05: v["prestige"] = 0.0
	for k in v["effects"]: if absf(float(v["effects"][k])) < 0.05: v["effects"][k] = 0.0
	super.refresh()


# ---------------- helpers ----------------
func _country(id: String) -> Dictionary:
	for c in v["countries"]:
		if c["id"] == id: return c
	return {}


func _cat(id: String) -> Dictionary:
	for c in v["categories"]:
		if c["id"] == id: return c
	return {}


func _fmt(cat: Dictionary, x: float) -> String:
	if cat["id"] == "living": return T.thousands(x)
	return str(cat["fmt"]) % x


## Paper panel with a coloured title band; returns the content box.
func _panel(parent: Control, head: String, band: Color = T.BAND, right: String = "") -> VBoxContainer:
	var p := PanelContainer.new()
	var pb := T.paper_box(0); pb.glow = false
	p.add_theme_stylebox_override("panel", pb); parent.add_child(p)
	var outer := VBoxContainer.new(); outer.add_theme_constant_override("separation", 0); p.add_child(outer)
	var hb := PanelContainer.new()
	var sb := StyleBoxFlat.new(); sb.bg_color = band; sb.content_margin_left = 14; sb.content_margin_right = 14
	sb.content_margin_top = 6; sb.content_margin_bottom = 6
	hb.add_theme_stylebox_override("panel", sb); outer.add_child(hb)
	var h := HBoxContainer.new(); hb.add_child(h)
	var t := T.head(head, 17, T.CREAM); t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(t)
	if right != "": h.add_child(T.label(right, 13, Color(T.CREAM, 0.85)))
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]: m.add_theme_constant_override("margin_" + side, 14)
	outer.add_child(m)
	var b := VBoxContainer.new(); b.add_theme_constant_override("separation", 8); m.add_child(b)
	return b


func _change_chip(now: int, before: int, short := false) -> Label:
	var d := before - now
	var txt := ("=" if short else "= unchanged") if d == 0 else ("▲ %d" % d if d > 0 else "▼ %d" % -d)
	var col: Color = T.MUTED if d == 0 else (T.GOOD if d > 0 else T.BAD)
	var l := T.label_bold(txt, 13, col)
	l.add_theme_stylebox_override("normal", T.field(Color(col, 0.08), Color(col, 0.5), 7, 1))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _flag_name(parent: Control, id: String, size: int = 14, bold := false) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8); parent.add_child(h)
	var c := _country(id)
	var fl := W.flag(c["flag"], size * 1.6, size * 1.05); fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(fl)
	h.add_child(T.label_bold(c["short"], size, T.INK) if bold or id == "GDR" else T.label(c["short"], size, T.INK))


# ---------------- Scoreboard ----------------
func _scoreboard(c: Control) -> void:
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 14); c.add_child(row)
	# the duel
	var won := 0
	for k in v["duel"]: if v["duel"][k]: won += 1
	var lost: int = v["duel"].size() - won
	var d := _panel(row, "The duel – GDR vs. Federal Republic", T.BAND, str(v["year"]))
	d.get_parent().get_parent().get_parent().custom_minimum_size.x = 600
	var vs := HBoxContainer.new(); vs.alignment = BoxContainer.ALIGNMENT_CENTER; vs.add_theme_constant_override("separation", 26); d.add_child(vs)
	var l1 := VBoxContainer.new(); l1.alignment = BoxContainer.ALIGNMENT_CENTER; vs.add_child(l1)
	l1.add_child(W.flag(_country("GDR")["flag"], 96, 58)); l1.add_child(_centered(T.head("GDR", 22, GDR_COL)))
	var score := HBoxContainer.new(); score.add_theme_constant_override("separation", 6); vs.add_child(score)
	score.add_child(W.count_up("%d", won, 64, GDR_COL)); score.add_child(T.head(":", 56, T.MUTED)); score.add_child(W.count_up("%d", lost, 64, FRG_COL))
	var l2 := VBoxContainer.new(); l2.alignment = BoxContainer.ALIGNMENT_CENTER; vs.add_child(l2)
	l2.add_child(W.flag(_country("FRG")["flag"], 96, 58)); l2.add_child(_centered(T.head("FRG", 22, FRG_COL)))
	d.add_child(W.duel_bar(v["categories"], v["duel"], 560))
	var ours := []; var theirs := []
	for cat in v["categories"]: (ours if v["duel"][cat["id"]] else theirs).append(str(cat["short"]).to_lower())
	var verdict := "We lead in %s." % ", ".join(ours) if ours.size() > 0 else "The Federal Republic leads everywhere."
	if theirs.size() > 0 and ours.size() > 0: verdict += " Bonn leads in %s." % ", ".join(theirs)
	d.add_child(T.rich("[color=#%s]%s[/color]" % [T.hex(T.MUTED), verdict], 14))
	# overall rank
	var me: Dictionary = {}
	for r in v["overall"]: if r["id"] == "GDR": me = r
	var rk := _panel(row, "Overall rank", T.BAND)
	rk.get_parent().get_parent().get_parent().custom_minimum_size.x = 260
	var badge := W.rank_badge(int(me["rank"]), v["overall"].size(), 150); badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; rk.add_child(badge)
	var ch := HBoxContainer.new(); ch.alignment = BoxContainer.ALIGNMENT_CENTER; rk.add_child(ch)
	ch.add_child(_change_chip(int(me["rank"]), int(me["prev_rank"])))
	var east := 1
	for r in v["overall"]:
		if _country(r["id"])["bloc"] == "east" and int(r["rank"]) < int(me["rank"]): east += 1
	rk.add_child(_centered(T.label_bold("%s in the Eastern bloc · %d points" % ["First" if east == 1 else "#%d" % east, int(me["points"])], 14, T.INK_SOFT)))
	# prestige
	var pr := _panel(row, "Prestige", T.BAND, "next year")
	pr.get_parent().get_parent().get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ph := HBoxContainer.new(); ph.add_theme_constant_override("separation", 14); pr.add_child(ph)
	var gv := VBoxContainer.new(); ph.add_child(gv)
	gv.add_child(W.gauge(float(v["prestige"]), 210))
	var pv := float(v["prestige"])
	gv.add_child(_centered(W.count_up("%+.1f", pv, 36, T.MUTED if pv == 0.0 else (T.GOOD if pv > 0.0 else T.BAD))))
	var ev := VBoxContainer.new(); ev.add_theme_constant_override("separation", 3); ev.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ph.add_child(ev)
	ev.add_child(T.label_bold("What it does next year", 14, T.ACCENT))
	for k in v["effects"]:
		ev.add_child(_kv(EFFECT_NAMES.get(k, k), float(v["effects"][k]), "%+.1f"))
	ev.add_child(T.label_bold("Where it comes from", 14, T.ACCENT))
	for k in v["parts"]:
		if absf(float(v["parts"][k])) >= 0.05: ev.add_child(_kv(PART_NAMES.get(k, k), float(v["parts"][k]), "%+.1f"))
	if v["parts"].is_empty() or float(v["prestige"]) == 0.0:
		ev.add_child(T.rich("[color=#%s]Prestige counts what we do better – or worse – than history did.[/color]" % T.hex(T.FADED), 12))
	# the five disciplines
	section(c, "The five disciplines – click one for its chart")
	var tiles := HBoxContainer.new(); tiles.add_theme_constant_override("separation", 10); c.add_child(tiles)
	for cat in v["categories"]: _cat_tile(tiles, cat)
	# Games and trophies
	var row2 := HBoxContainer.new(); row2.add_theme_constant_override("separation", 14); c.add_child(row2)
	_next_games(row2)
	_trophy_shelf(row2)


func _centered(ctl: Control) -> Control:
	var h := HBoxContainer.new(); h.alignment = BoxContainer.ALIGNMENT_CENTER; h.add_child(ctl)
	if ctl is Label: (ctl as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return h


func _kv(name: String, x: float, fmt: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := T.label(name, 13, T.INK_SOFT); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(l)
	h.add_child(T.label_bold(fmt % x, 13, T.GOOD if x > 0.0 else (T.BAD if x < 0.0 else T.MUTED)))
	return h


func _cat_tile(parent: Control, cat: Dictionary) -> void:
	var b := Button.new(); b.custom_minimum_size = Vector2(262, 214); b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = cat["text"]
	b.pressed.connect(func(): focus = cat["id"]; show_page("charts"))
	parent.add_child(b)
	var m := MarginContainer.new(); m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]: m.add_theme_constant_override("margin_" + side, 12)
	b.add_child(m)
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 4); col.mouse_filter = Control.MOUSE_FILTER_IGNORE; m.add_child(col)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 8); top.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(top)
	top.add_child(T.icon(cat["icon"], 28))
	var nm := T.head(str(cat["short"]).to_upper(), 17, T.ACCENT); nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(nm)
	var rank: int = int(cat["ranks"]["GDR"])
	top.add_child(W.medal(rank, 44, "#%d" % rank))
	var vh := HBoxContainer.new(); vh.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(vh)
	var val := T.head(_fmt(cat, float(cat["values"]["GDR"])), 28, T.INK); val.size_flags_horizontal = Control.SIZE_EXPAND_FILL; vh.add_child(val)
	vh.add_child(_change_chip(rank, int(cat["prev_ranks"]["GDR"])))
	col.add_child(T.label(str(cat["unit"]), 11, T.FADED))
	var gap: float = float(cat["values"]["GDR"]) - float(cat["values"]["FRG"])
	var gtxt := ("%s ahead of the FRG" if gap > 0.0 else "%s behind the FRG") % _fmt(cat, absf(gap)).trim_prefix("+")
	col.add_child(T.label_bold(gtxt, 13, T.GOOD if gap > 0.0 else T.BAD))
	var sp := RaceChart.new(Vector2(236, 50)); sp.compact = true; sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp.set_data(cat, v["countries"]); col.add_child(sp)
	sp.ready.connect(sp.animate)
	var lead := ""
	for id in cat["ranks"]: if int(cat["ranks"][id]) == 1: lead = id
	col.add_child(T.label("Leader: %s  %s" % [_country(lead)["short"], _fmt(cat, float(cat["values"][lead]))], 12, T.MUTED))


func _next_games(parent: Control) -> void:
	var nxt := {}
	var last := {}
	for gm in v["games"]:
		if not gm["done"] and nxt.is_empty(): nxt = gm
		if gm["done"]: last = gm
	var p := _panel(parent, "The Summer Games", T.BAND)
	p.get_parent().get_parent().get_parent().custom_minimum_size.x = 640
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 18); p.add_child(h)
	if not last.is_empty(): _podium(h, last)
	var nv := VBoxContainer.new(); nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(nv)
	if nxt.is_empty():
		nv.add_child(T.label("No more Summer Games before 1990.", 14, T.MUTED))
	else:
		nv.add_child(T.label_bold("Next: %s %d" % [nxt["city"], int(nxt["year"])], 17, T.INK))
		var days: int = (int(nxt["year"]) - (game.year() + 1)) * 365 + int(nxt["day_of_year"]) - int(game.state.get("clock_day", 0))
		nv.add_child(W.count_up("%d", maxf(0, days), 30, T.ACCENT))
		nv.add_child(T.label("days to go", 12, T.MUTED))
		var ex: Array = nxt.get("expected", [])
		if ex.size() == 3 and int(ex[0]) + int(ex[1]) + int(ex[2]) > 0:
			nv.add_child(T.label("Expected for us today: %d gold · %d silver · %d bronze" % [ex[0], ex[1], ex[2]], 13, T.INK_SOFT))
		elif ex.size() == 3:
			nv.add_child(T.label("Our team stays at home.", 13, T.BAD))
		if nxt["boycott_text"] != "": nv.add_child(T.rich("[color=#%s]%s[/color]" % [T.hex(T.WARN), nxt["boycott_text"]], 12))
	var b := T.action_button("Olympics ›", show_page.bind("olympics"), false, 0, 34); nv.add_child(b)


## The top three of a medal table on a podium (golds).
func _podium(parent: Control, gm: Dictionary) -> void:
	var rows := _table_rows(gm["table"])
	var c := Control.new(); c.custom_minimum_size = Vector2(300, 150); parent.add_child(c)
	var tops := rows.slice(0, 3)
	var specs := []
	for r in tops: specs.append(_country(r[0]))
	c.draw.connect(func():
		var order := [1, 0, 2]
		var hs := [70.0, 50.0, 36.0]
		for k in 3:
			if k >= tops.size(): continue
			var i: int = order[k]
			if i >= tops.size(): continue
			var x := 10.0 + k * 96.0
			var h: float = hs[i]
			var r := Rect2(x, 140 - h, 88, h)
			var col: Color = W.MEDALS[i][0]
			c.draw_rect(r, col); c.draw_rect(Rect2(r.position, Vector2(r.size.x, 6)), Color(1, 1, 1, 0.35))
			c.draw_rect(r, W.MEDALS[i][1], false, 1.5)
			c.draw_string(T.font("head"), r.position + Vector2(0, 26), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 88, 22, Color("#3b2a10"))
			var fr := Rect2(x + 22, 140 - h - 54, 44, 27)
			W.Flag.draw(c, fr, specs[i]["flag"])
			var me: bool = tops[i][0] == "GDR"
			c.draw_string(T.font("bold"), Vector2(x, 140 - h - 12), "%s %d" % [specs[i]["short"], int(tops[i][1][0])], HORIZONTAL_ALIGNMENT_CENTER, 88, 12, GDR_COL if me else T.INK)
		c.draw_string(T.font("head"), Vector2(0, 14), "%s %d" % [str(gm["city"]).to_upper(), int(gm["year"])], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, T.ACCENT))


func _table_rows(table: Dictionary) -> Array:
	var rows := []
	for id in table:
		var m: Array = table[id]
		if int(m[0]) + int(m[1]) + int(m[2]) > 0: rows.append([id, m])
	rows.sort_custom(func(a, b):
		for k in 3:
			if int(a[1][k]) != int(b[1][k]): return int(a[1][k]) > int(b[1][k])
		return false)
	return rows


func _trophy_shelf(parent: Control) -> void:
	var won := 0
	for t in v["trophies"]: if int(t["year"]) > 0: won += 1
	var p := _panel(parent, "Trophies", T.BAND, "%d of %d" % [won, v["trophies"].size()])
	p.get_parent().get_parent().get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bar := T.bar(won, v["trophies"].size(), T.GOLD, 600); bar.custom_minimum_size.y = 10; p.add_child(bar)
	var fl := HFlowContainer.new(); fl.add_theme_constant_override("h_separation", 6); fl.add_theme_constant_override("v_separation", 6); p.add_child(fl)
	var sorted: Array = v["trophies"].duplicate()
	sorted.sort_custom(func(a, b): return int(a["year"]) > 0 and int(b["year"]) == 0)
	for t in sorted:
		var tb := W.trophy(int(t["year"]) > 0, 52)
		tb.mouse_filter = Control.MOUSE_FILTER_STOP
		tb.tooltip_text = "%s\n%s\n%s" % [t["name"], t["text"], ("Won %d" % int(t["year"])) if int(t["year"]) > 0 else "Not yet won"]
		fl.add_child(tb)
	var b := T.action_button("All trophies ›", show_page.bind("trophies"), false, 0, 34); p.add_child(b)


# ---------------- League table ----------------
func _table(c: Control) -> void:
	c.add_child(T.rich("[color=#%s]Every category ranks all thirteen countries; first place earns 13 points, last place 1. [b]Click a row[/b] to pin that country into the charts.[/color]" % T.hex(T.MUTED), 14))
	var hm := MarginContainer.new(); hm.add_theme_constant_override("margin_left", 8); c.add_child(hm)
	var head := HBoxContainer.new(); head.add_theme_constant_override("separation", 10); hm.add_child(head)
	for spec in [["#", 60], ["", 64], ["Country", 230], ["Bloc", 70]]:
		var l := T.label_bold(spec[0], 13, T.ACCENT); l.custom_minimum_size.x = spec[1]; head.add_child(l)
	for cat in v["categories"]:
		var l := T.label_bold(cat["short"], 13, T.ACCENT); l.custom_minimum_size.x = 96; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; head.add_child(l)
	head.add_child(T.label_bold("Points", 13, T.ACCENT))
	var top_pts: int = int(v["overall"][0]["points"])
	for r in v["overall"]:
		var id: String = r["id"]
		var me := id == "GDR"
		var b := Button.new(); b.custom_minimum_size = Vector2(0, 52); b.focus_mode = Control.FOCUS_NONE; b.toggle_mode = true
		b.set_pressed_no_signal(id in pins)
		b.tooltip_text = "Click to %s %s in the charts" % ["unpin" if id in pins else "pin", _country(id)["name"]]
		if me:
			var sb := StyleBoxFlat.new(); sb.bg_color = Color("#fde9b8"); sb.border_color = T.GOLD; sb.set_border_width_all(2)
			sb.shadow_color = Color(T.GOLD, 0.45); sb.shadow_size = 6; sb.set_corner_radius_all(4)
			b.add_theme_stylebox_override("normal", sb); b.add_theme_stylebox_override("hover", sb); b.add_theme_stylebox_override("pressed", sb)
		b.pressed.connect(_toggle_pin.bind(id))
		c.add_child(b)
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); h.offset_left = 8; b.add_child(h)
		var rk := W.medal(int(r["rank"]), 40, str(r["rank"])); var rkw := Control.new(); rkw.custom_minimum_size.x = 60; rkw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rkw.add_child(rk); rk.position = Vector2(4, 6); h.add_child(rkw)
		var cw := CenterContainer.new(); cw.custom_minimum_size.x = 64; cw.mouse_filter = Control.MOUSE_FILTER_IGNORE; h.add_child(cw)
		var chg := _change_chip(int(r["rank"]), int(r["prev_rank"]), true); chg.custom_minimum_size.x = 44; cw.add_child(chg)
		var nm := HBoxContainer.new(); nm.custom_minimum_size.x = 230; nm.mouse_filter = Control.MOUSE_FILTER_IGNORE; h.add_child(nm)
		_flag_name(nm, id, 16, me)
		if id in pins: nm.add_child(T.label_bold("● pinned", 11, T.INK_SOFT))
		var bloc: String = _country(id)["bloc"]
		var bl := T.label_bold("EAST" if bloc == "east" else "WEST", 11, GDR_COL.darkened(0.2) if bloc == "east" else FRG_COL)
		bl.custom_minimum_size.x = 70; h.add_child(bl)
		for cat in v["categories"]:
			var cr: int = int(cat["ranks"][id])
			var cell := Control.new(); cell.custom_minimum_size = Vector2(96, 40); cell.mouse_filter = Control.MOUSE_FILTER_IGNORE; h.add_child(cell)
			var md := W.medal(cr, 34, str(cr)); cell.add_child(md); md.position = Vector2(31, 3)
		var pv := VBoxContainer.new(); pv.alignment = BoxContainer.ALIGNMENT_CENTER; pv.mouse_filter = Control.MOUSE_FILTER_IGNORE; h.add_child(pv)
		var pb := T.bar(float(r["points"]), float(top_pts), GDR_COL if me else (T.RULE if bloc == "west" else T.RULE.darkened(0.1)), 160)
		pb.custom_minimum_size.y = 8; pb.mouse_filter = Control.MOUSE_FILTER_IGNORE; pv.add_child(pb)
		pv.add_child(T.label_bold("%d" % int(r["points"]), 14, GDR_COL if me else T.INK))


func _toggle_pin(id: String) -> void:
	if id in ["GDR", "FRG"]: return
	if id in pins: pins.erase(id)
	else: pins.append(id)
	refresh()


# ---------------- Charts ----------------
func _charts(c: Control) -> void:
	var bar := HFlowContainer.new(); bar.add_theme_constant_override("h_separation", 6); bar.add_theme_constant_override("v_separation", 6); c.add_child(bar)
	bar.add_child(T.label_bold("Pin:", 14, T.ACCENT))
	for co in v["countries"]:
		if co["id"] in ["GDR", "FRG"]: continue
		var b := Button.new(); b.toggle_mode = true; b.focus_mode = Control.FOCUS_NONE; b.custom_minimum_size = Vector2(0, 32)
		b.set_pressed_no_signal(co["id"] in pins); b.text = "      " + str(co["short"])
		b.pressed.connect(_toggle_pin.bind(co["id"]))
		var fl := W.flag(co["flag"], 22, 14); b.add_child(fl); fl.position = Vector2(8, 9)
		bar.add_child(b)
	bar.add_child(T.action_button("East", func(): _pin_bloc("east"), false, 0, 32))
	bar.add_child(T.action_button("West", func(): _pin_bloc("west"), false, 0, 32))
	bar.add_child(T.action_button("Clear", func(): pins = []; refresh(), false, 0, 32))
	if focus != "":
		var big := RaceChart.new(Vector2(1300, 380)); big.set_data(_cat(focus), v["countries"], pins); c.add_child(big)
		big.country_clicked.connect(_toggle_pin); big.ready.connect(big.animate)
	var grid := GridContainer.new(); grid.columns = 2; grid.add_theme_constant_override("h_separation", 12); grid.add_theme_constant_override("v_separation", 12); c.add_child(grid)
	for cat in v["categories"]:
		if cat["id"] == focus: continue
		var ch := RaceChart.new(Vector2(645, 290)); ch.set_data(cat, v["countries"], pins); grid.add_child(ch)
		ch.country_clicked.connect(_toggle_pin)
		if focus == "": ch.ready.connect(ch.animate)
	var pc := RaceChart.new(Vector2(645, 290)); pc.show_legend = false
	pc.set_data({"id": "prestige", "name": "Prestige", "unit": "points – deviation from history", "fmt": "%+.1f",
		"history": {"GDR": v["prestige_history"]}}, [_country("GDR")]); grid.add_child(pc)


func _pin_bloc(bloc: String) -> void:
	pins = []
	for co in v["countries"]:
		if co["bloc"] == bloc and not co["id"] in ["GDR", "FRG"]: pins.append(co["id"])
	refresh()


# ---------------- Olympics ----------------
func _olympics(c: Control) -> void:
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 14); c.add_child(row)
	var left := VBoxContainer.new(); left.custom_minimum_size.x = 420; left.add_theme_constant_override("separation", 12); row.add_child(left)
	var right := GridContainer.new(); right.columns = 2; right.add_theme_constant_override("h_separation", 12); right.add_theme_constant_override("v_separation", 12)
	row.add_child(right)
	var sp: Dictionary = v["sport"]
	var p := _panel(left, "Sports programme", T.BAND)
	p.add_child(T.label_bold("Sport strength", 14, T.ACCENT))
	var sh := HBoxContainer.new(); p.add_child(sh)
	var sb := T.bar(float(sp["strength"]) * 100.0, 200.0, GDR_COL, 260); sb.custom_minimum_size.y = 14; sh.add_child(sb)
	sh.add_child(T.label_bold("  %.0f %%" % (float(sp["strength"]) * 100.0), 16, T.INK))
	p.add_child(T.label("Heading for %.0f %% of the historical medal haul – it moves a third of the way each year." % (float(sp["target"]) * 100.0), 12, T.MUTED))
	p.add_child(T.label_bold("Funding", 14, T.ACCENT))
	var fh := HBoxContainer.new(); fh.add_theme_constant_override("separation", 8); p.add_child(fh)
	var d: Dictionary = game.reg.setting("sport")
	var minus := T.action_button("−", func(): game.execute({"type": "set_budget", "key": "sport", "value": float(sp["share"]) - float(d["step"])}); refresh(), false, 40, 34)
	var plus := T.action_button("+", func(): game.execute({"type": "set_budget", "key": "sport", "value": float(sp["share"]) + float(d["step"])}); refresh(), false, 40, 34)
	fh.add_child(minus); fh.add_child(T.label_bold("%.1f %% of national income" % (float(sp["share"]) * 100.0), 16, T.INK)); fh.add_child(plus)
	p.add_child(T.label("Historical level 0.4 %%. Every step costs about %.2f bn M a year." % (float(d["step"]) * float(game.macro()["NI"])), 12, T.MUTED))
	p.add_child(T.label_bold("Sports medicine", 14, T.ACCENT))
	p.add_child(T.label(DOPING[int(sp["doping"])], 14, T.BAD if int(sp["doping"]) == 2 else T.INK))
	_golds_chart(left)
	# medal tables
	for gm in v["games"]: _games_card(right, gm)


## Golds per Games: us against the Soviet Union, the USA and the Federal Republic (grouped bars).
func _golds_chart(parent: Control) -> void:
	var p := _panel(parent, "Gold medals per Games", T.BAND)
	var ids := ["GDR", "SUN", "USA", "FRG"]
	var cols := [GDR_COL, Color("#c98500"), Color("#1baf7a"), FRG_COL]    # validated: CVD-safe on paper, values labelled
	var games := []
	for gm in v["games"]: if gm["done"]: games.append(gm)
	var lg := HBoxContainer.new(); lg.add_theme_constant_override("separation", 12); p.add_child(lg)
	for i in ids.size():
		var sw := ColorRect.new(); sw.color = cols[i]; sw.custom_minimum_size = Vector2(12, 12); lg.add_child(sw)
		lg.add_child(T.label(_country(ids[i])["short"], 12, T.INK))
	var c := Control.new(); c.custom_minimum_size = Vector2(390, 220); p.add_child(c)
	c.draw.connect(func():
		var top := 1.0
		for gm in games:
			for id in ids: top = maxf(top, float(gm["table"].get(id, [0, 0, 0])[0]))
		var base := 196.0; var hmax := 170.0
		var gw := c.size.x / maxf(5.0, games.size())
		for gi in games.size():
			var gm: Dictionary = games[gi]
			var x0 := gi * gw + 6.0
			var bw := (gw - 16.0) / ids.size()
			for i in ids.size():
				var g := float(gm["table"].get(ids[i], [0, 0, 0])[0])
				var h := hmax * g / top
				var r := Rect2(x0 + i * bw, base - h, bw - 2.0, h)
				c.draw_rect(r, cols[i])
				if g > 0.0:
					c.draw_string(T.font("bold"), Vector2(r.position.x - 4, r.position.y - 3), "%d" % int(g), HORIZONTAL_ALIGNMENT_CENTER, bw + 6, 10, T.INK)
				elif g == 0.0:
					c.draw_string(T.font("body"), Vector2(r.position.x - 4, base - 3), "–", HORIZONTAL_ALIGNMENT_CENTER, bw + 6, 10, T.MUTED)
			c.draw_string(T.font("bold"), Vector2(x0, base + 16), str(int(gm["year"])), HORIZONTAL_ALIGNMENT_CENTER, gw - 12, 12, T.MUTED)
		c.draw_line(Vector2(0, base), Vector2(c.size.x, base), T.RULE, 1.0)
		if games.is_empty(): c.draw_string(T.font("body"), Vector2(10, 100), "The first Games come in 1972.", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, T.MUTED))


func _games_card(parent: Control, gm: Dictionary) -> void:
	var p := _panel(parent, "%s %d" % [gm["city"], int(gm["year"])], T.BAND if gm["done"] else T.RULE.darkened(0.2), "result" if gm["done"] else "to come")
	p.get_parent().get_parent().get_parent().custom_minimum_size.x = 418
	if gm["boycott"].size() > 0:
		p.add_child(T.rich("[color=#%s]%s[/color]" % [T.hex(T.WARN), gm["boycott_text"]], 12))
	if not gm["done"]:
		var ex: Array = gm.get("expected", [])
		if ex.size() == 3 and int(ex[0]) + int(ex[1]) + int(ex[2]) > 0:
			var eh := HBoxContainer.new(); eh.add_theme_constant_override("separation", 8); p.add_child(eh)
			eh.add_child(T.label_bold("Expected for us today:", 14, T.INK_SOFT))
			for k in 3: eh.add_child(W.medal(k + 1, 28, str(ex[k])))
		else:
			p.add_child(T.label_bold("Our team stays at home.", 14, T.BAD))
		return
	var rows := _table_rows(gm["table"])
	var gr := 0
	for i in rows.size(): if rows[i][0] == "GDR": gr = i + 1
	if gr > 0:
		var stamp := HBoxContainer.new(); stamp.add_theme_constant_override("separation", 8); p.add_child(stamp)
		stamp.add_child(W.medal(gr, 34, "#%d" % gr))
		stamp.add_child(T.label_bold(["", "TOP OF THE WORLD", "SECOND IN THE WORLD", "THIRD IN THE WORLD"][gr] if gr <= 3 else "%dth in the medal table" % gr, 15, GDR_COL))
	if gm["scandal"]: p.add_child(T.label_bold("Doping scandal – prestige lost", 13, T.BAD))
	for i in mini(8, rows.size()):
		var r: Array = rows[i]
		var pc := PanelContainer.new(); p.add_child(pc)
		var hl := StyleBoxFlat.new(); hl.bg_color = Color(GDR_COL, 0.12) if r[0] == "GDR" else Color(0, 0, 0, 0)
		pc.add_theme_stylebox_override("panel", hl)
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8); pc.add_child(h)
		var n := T.label_bold("%d" % (i + 1), 13, T.MUTED); n.custom_minimum_size.x = 20; h.add_child(n)
		var nmb := HBoxContainer.new(); nmb.custom_minimum_size.x = 150; h.add_child(nmb); _flag_name(nmb, r[0], 13)
		for k in 3:
			var md := W.medal(k + 1, 26, str(r[1][k])); h.add_child(md)
		h.add_child(T.label("  %d" % (int(r[1][0]) + int(r[1][1]) + int(r[1][2])), 13, T.MUTED))


# ---------------- Trophies ----------------
func _trophies(c: Control) -> void:
	var grid := GridContainer.new(); grid.columns = 3; grid.add_theme_constant_override("h_separation", 12); grid.add_theme_constant_override("v_separation", 12); c.add_child(grid)
	for t in v["trophies"]:
		var won: bool = int(t["year"]) > 0
		var p := PanelContainer.new(); p.custom_minimum_size = Vector2(430, 96)
		var sb := StyleBoxFlat.new(); sb.bg_color = Color("#fdf0cc") if won else T.PAPER_DARK; sb.border_color = T.GOLD if won else T.PAPER_LINE
		sb.set_border_width_all(2 if won else 1); sb.set_corner_radius_all(4); sb.set_content_margin_all(10)
		if won: sb.shadow_color = Color(T.GOLD, 0.35); sb.shadow_size = 5
		p.add_theme_stylebox_override("panel", sb); grid.add_child(p)
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 12); p.add_child(h)
		h.add_child(W.trophy(won, 70))
		var vb := VBoxContainer.new(); vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(vb)
		vb.add_child(T.head(t["name"], 18, T.INK if won else T.FADED))
		vb.add_child(T.rich("[color=#%s]%s[/color]" % [T.hex(T.MUTED), t["text"]], 13))
		vb.add_child(T.label_bold("Won %d" % int(t["year"]) if won else "Not yet won", 13, T.GOOD if won else T.FADED))
