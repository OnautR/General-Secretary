extends "res://ui/game/screens/screen_base.gd"
## Politbüro screen. Pages:
##   Chamber      – seat diagram (Politbüro + Central Committee by faction), the bill under way with its
##                  stages, tally and session date, faction deals, and the member card of the clicked seat
##                  (projected vote with reasons, persuade / favours / Moscow / Stasi / kompromat)
##   Laws         – board of the 7 core laws; a core law opens its screen: the options (vertical) and the
##                  reforms that exist under the option in force; a chosen option or reform unfolds into a
##                  bill (target, framing, live preview of the vote)
##   Cadres       – Central Committee seats (promote your cadres), members (retire "for health reasons")
##   Rival        – the comrade who wants your chair (core/rival.gd): his dossier and power, what feeds him,
##                  his conspirators, the vote if he moved today, your counter-moves, his moves so far;
##                  without a rival: where pressure is building, and the rivals who fell
##   Pledges & demands
##   Bill history – every bill with its log, and the Politbüro log
## Logic: core/politics.gd.

const Politics := preload("res://core/politics.gd")
const Hemicycle := preload("res://ui/game/proto/hemicycle.gd")
const StageTrack := preload("res://ui/game/proto/stage_track.gd")
const RivalPage := preload("res://ui/game/screens/rival_page.gd")
const SHORT := {"ECON": "Economists", "IDEO": "Ideologues", "GS": "Your cadres", "MOS": "Moscow loyalists", "SEC": "Security"}
const ACTION_TIPS := {
	"persuade": "Arguments over a cognac in Wandlitz. Costs backing; fails more often the harder he is against it and the more fearful the climate.",
	"favour": "A Volvo, a dacha, a son's university place – paid in Western goods (hard currency). Ambitious members expect more.",
	"moscow": "The Soviet ambassador gives him a call. Only for members close to Moscow; once per bill; costs Moscow relations.",
	"kompromat": "Put the Stasi file on the table. Almost certain – but he will hate you, the climate of fear rises, and it may backfire."}

var sel_bill := -1
var sel_member := ""
var sel_area := ""         # core law (C_…) open on the Laws page; "" = the board
var sel_topic := []        # [key, is_module]
var sel_level := 1
var sel_framing := "none"
var _focus: Control           # unfolded row on the Laws page, scrolled into view after a rebuild
var msg := ""
var msg_ok := true
var _sig := ""
var _anim := ""
var _session_label: Label


func build() -> void:
	title = "Politbüro"; icon_name = "politburo"; subtitle = "Central Committee of the SED – bills, factions and members"
	custom_minimum_size = Vector2(1600, 900)
	add_page("chamber", "Chamber", _chamber)
	add_page("laws", "Laws", _laws)
	add_page("cadres", "Cadres", _cadres)
	add_page("rival", "Rival", _rival)
	add_page("demands", "Pledges & demands", _demands)
	add_page("history", "Bill history", _history)


## Rebuild only when something visible changed (the HUD refreshes every game week).
func refresh() -> void:
	var sg := _signature()
	if sg == _sig:
		_update_live(); return
	_sig = sg
	super.refresh()


func _signature() -> String:
	var s: Dictionary = pol.st()
	var loy := []
	for id in s["members"]: loy.append(roundi(float(s["members"][id]["loyalty"])))
	var bills := []
	for b in s["bills"]: bills.append([b["id"], b["stage"], b["won"].size(), b["tried"].size(), b["deals"].size(), b["session"]])
	var f := []
	for k in s["factions"]: f.append([roundi(float(s["factions"][k]["discontent"])), s["factions"][k]["demand"].is_empty()])
	var rv: Dictionary = pol.rival.st()
	var riv := [rv["active"], rv["id"], roundi(float(rv["power"])), rv["supporters"].size(), rv["known"].size(), rv["heir"], rv["showdown"],
		rv["fallen"].size(), pol.rival.watched(), rv["outcome"], rv["moves"].size()]
	return JSON.stringify([current, sel_bill, sel_member, sel_area, sel_topic, sel_level, sel_framing, msg, loy, bills, f, s["zk"], riv,
		s["pledges"].size(), roundi(float(s["climate"])), s["stasi"], roundi(float(game.macro()["PB"])), roundi(float(game.macro()["MB"])), game.year()])


func _update_live() -> void:
	if is_instance_valid(_session_label):
		var b := _current_bill()
		if not b.is_empty() and b["stage"] == "consultation": _session_label.text = _session_text(b)


func _act(r: Dictionary) -> void:
	if r.has("success"):
		msg_ok = r["success"]
		msg = "Success." if r["success"] else ("It backfired!" if r.get("backlash", false) else "No luck.")
	elif r.has("found"):
		msg_ok = r["found"]
		msg = "The Stasi opened a file." if r["found"] else ("Mielke warned him!" if r.get("leaked", false) else "The Stasi found nothing.")
	else:
		msg_ok = r["ok"]; msg = "" if r["ok"] else str(r["error"])
	game.state_changed.emit()


func _current_bill() -> Dictionary:
	var b: Dictionary = pol.bill(sel_bill)
	if not b.is_empty(): return b
	var act: Array = pol.bills_under_way()
	if act.size() > 0:
		sel_bill = int(act[0]["id"]); return act[0]
	return {}


func _session_text(b: Dictionary) -> String:
	var ph: Array = pol.next_phase(b)
	var days: int = int(ph[1]) - pol.now()
	return "%s on %s – %s" % [ph[0], pol.date_text(int(ph[1])), "today" if days <= 0 else ("tomorrow" if days == 1 else "in %d days" % days)]


# ---------------- small building blocks ----------------
func _card(parent: Control, stripe: Color = Color.TRANSPARENT) -> VBoxContainer:
	var p := PanelContainer.new()
	var sb: StyleBox = T.field(T.PAPER_DARK, T.PAPER_LINE, 14, 12)
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 12); p.add_child(h)
	if stripe != Color.TRANSPARENT:
		var r := ColorRect.new(); r.color = stripe; r.custom_minimum_size.x = 4; h.add_child(r)
	var v := VBoxContainer.new(); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; v.add_theme_constant_override("separation", 6); h.add_child(v)
	return v


## The law being passed: a gold outline with a soft glow around the card that holds `v`.
func _outline(v: Control) -> void:
	var p := v.get_parent().get_parent() as PanelContainer
	if p == null: return
	p.add_theme_stylebox_override("panel", _glow_box())


func _glow_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new(); sb.bg_color = T.PAPER_DARK.lightened(0.04)
	sb.set_border_width_all(3); sb.border_color = T.GOLD; sb.set_corner_radius_all(4)
	sb.shadow_color = Color(T.GOLD, 0.45); sb.shadow_size = 8
	sb.content_margin_left = 14; sb.content_margin_right = 14; sb.content_margin_top = 12; sb.content_margin_bottom = 12
	return sb


func _bill_for(key: String) -> Dictionary:
	for b in pol.bills_under_way(): if b["key"] == key: return b
	return {}


## Momentum of a bill under way: −cap … +cap as a centred bar.
func _momentum(parent: Control, b: Dictionary) -> void:
	var m := float(b.get("momentum", 0.0)); var cap := float(pol.p["momentum_cap"])
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); parent.add_child(h)
	h.add_child(T.label_bold("Momentum %+.1f" % m, 14, T.GOOD if m > 0.05 else (T.BAD if m < -0.05 else T.INK)))
	h.add_child(T.bar(m + cap, 2.0 * cap, T.GOOD if m >= 0.0 else T.BAD, 160))
	var l := T.label("Events and your choices move it; every member and the Volkskammer feel it.", 12, T.MUTED); h.add_child(l)


## Compact status of a bill under way: stage track, next phase, momentum, button to the chamber.
func _under_way(parent: Control, b: Dictionary) -> void:
	var st := StageTrack.new(); st.set_bill(b); parent.add_child(st)
	parent.add_child(T.label_bold(_session_text(b), 15, T.ACCENT))
	_momentum(parent, b)
	var bid: int = int(b["id"])
	_add_button(parent, _small_button("Follow it in the chamber", func(): sel_bill = bid; show_page("chamber"), "", true))


## Paper panel with a coloured title band (like the game's windows); returns the content box.
func _panel(parent: Control, title: String, band: Color, right_text: String = "") -> VBoxContainer:
	var p := PanelContainer.new()
	var pb := T.paper_box(0); pb.glow = false
	p.add_theme_stylebox_override("panel", pb); parent.add_child(p)
	var outer := VBoxContainer.new(); outer.add_theme_constant_override("separation", 0); p.add_child(outer)
	if title != "":
		var hb := PanelContainer.new()
		var sb := StyleBoxFlat.new(); sb.bg_color = band; sb.content_margin_left = 14; sb.content_margin_right = 14
		sb.content_margin_top = 6; sb.content_margin_bottom = 6; sb.border_width_bottom = 2; sb.border_color = band.darkened(0.3)
		hb.add_theme_stylebox_override("panel", sb); outer.add_child(hb)
		var h := HBoxContainer.new(); hb.add_child(h)
		var t := T.head(title, 17, T.CREAM); t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; t.clip_text = true
		t.add_theme_constant_override("outline_size", 0); h.add_child(t)
		if right_text != "": h.add_child(T.label(right_text, 13, Color(T.CREAM, 0.85)))
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]: m.add_theme_constant_override("margin_" + side, 14)
	outer.add_child(m)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 7); m.add_child(v)
	return v


## Key-figure tile: icon, caption, value and a small gauge.
func _gauge_tile(parent: Control, caption: String, value: String, icon: String, frac: float, col: Color, tip: String) -> void:
	var p := PanelContainer.new(); p.custom_minimum_size.x = 152; p.tooltip_text = tip
	p.add_theme_stylebox_override("panel", T.field(T.PAPER_DARK, T.PAPER_LINE, 10, 7)); parent.add_child(p)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); p.add_child(h)
	var ic := T.icon(icon, 34); h.add_child(ic)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 1); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(v)
	v.add_child(T.label(caption, 12, T.ACCENT))
	v.add_child(T.label_bold(value, 21, col))
	var g := Control.new(); g.custom_minimum_size = Vector2(0, 5); g.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.add_child(g)
	g.draw.connect(func():
		g.draw_rect(Rect2(Vector2.ZERO, g.size), Color(T.PAPER_LINE, 0.6))
		g.draw_rect(Rect2(Vector2.ZERO, Vector2(g.size.x * clampf(frac, 0.0, 1.0), g.size.y)), col))


## Thin bar at the bottom of a lobbying button showing its chance.
func _chance_bar(b: Button, ch: float) -> void:
	var col: Color = T.GOOD if ch >= 0.65 else (T.WARN if ch >= 0.35 else T.BAD)
	b.draw.connect(func():
		b.draw_rect(Rect2(6, b.size.y - 6, b.size.x - 12, 3), Color(T.PAPER_LINE, 0.7))
		b.draw_rect(Rect2(6, b.size.y - 6, (b.size.x - 12) * ch, 3), col))


## Session calendar of the current year: months, sessions, today, bills pinned to their session.
func _calendar(parent: Control) -> void:
	var yr: int = game.year() + 1
	var c := Control.new(); c.custom_minimum_size = Vector2(0, 108); parent.add_child(c)
	var sess := []
	for d in 365:
		if pol.is_session_day(d): sess.append(d)
	var bills: Array = pol.bills_under_way()
	c.draw.connect(func():
		var x0 := 16.0; var x1 := c.size.x - 16.0; var y := 76.0
		var fb: Font = T.font("bold")
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(T.PAPER_DARK, 0.8))
		c.draw_rect(Rect2(Vector2.ZERO, c.size), T.PAPER_LINE, false, 1.0)
		c.draw_string(T.font("head"), Vector2(x0, 20), "POLITBÜRO CALENDAR %d" % yr, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, T.ACCENT)
		c.draw_string(fb, Vector2(x1 - 300, 20), "● session every 4th Tuesday   ▲ today", HORIZONTAL_ALIGNMENT_RIGHT, 300, 11, T.MUTED)
		var today := int(game.state.get("clock_day", 0))
		var xd := func(d: float) -> float: return x0 + (x1 - x0) * d / 365.0
		c.draw_line(Vector2(x0, y), Vector2(xd.call(today), y), T.GOLD, 3.0)
		c.draw_line(Vector2(xd.call(today), y), Vector2(x1, y), T.PAPER_LINE, 3.0)
		var md := 0
		for m in 12:
			var xm: float = xd.call(md)
			c.draw_line(Vector2(xm, y - 4), Vector2(xm, y + 4), T.RULE, 1.0)
			c.draw_string(fb, Vector2(xm + 2, y + 19), pol.MONTHS[m].left(3), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, T.MUTED)
			md += pol.MONTH_DAYS[m]
		for d in sess:
			var p := Vector2(xd.call(d), y)
			c.draw_circle(p, 5.0, T.BAND if d >= today else Color(T.BAND, 0.35))
			c.draw_circle(p, 2.0, T.CREAM)
		var tp := Vector2(xd.call(today), y - 9)
		c.draw_colored_polygon(PackedVector2Array([tp, tp + Vector2(-6, -9), tp + Vector2(6, -9)]), Color("#d3962a"))
		var k := 0
		for b in bills:
			var ses: int = int(pol.next_phase(b)[1])
			if ses / 365 != yr: continue
			var p := Vector2(xd.call(ses % 365), y - 8)
			var top := 52.0 - 17.0 * (k % 2)
			c.draw_line(p, Vector2(p.x, top + 4), T.BAND, 1.5)
			var txt: String = pol.topic_name(b["key"], b["is_module"]).get_slice(" (", 0)
			var w := fb.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10.0
			var bx := clampf(p.x - 2.0, 2.0, c.size.x - w - 2.0)
			c.draw_rect(Rect2(bx, top - 10, w, 15), T.BAND)
			c.draw_string(fb, Vector2(bx + 5, top + 1), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, T.CREAM)
			k += 1)


func _portrait(id: String, d: float) -> Control:
	var c := Control.new(); c.custom_minimum_size = Vector2(d, d); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f: String = pol.member_def(id)["faction"]
	var col: Color = Hemicycle.color(f)
	var tx: String = pol.initials(id)
	c.draw.connect(func():
		var m := Vector2(d, d) * 0.5
		c.draw_circle(m + Vector2(0, 2.5), d * 0.5, Color(0, 0, 0, 0.22))
		c.draw_circle(m, d * 0.5, Color("#c9a45c"))
		c.draw_circle(m, d * 0.5 - 3.0, col.darkened(0.3))
		c.draw_circle(m - Vector2(0, d * 0.04), d * 0.5 - 5.0, col)
		c.draw_arc(m, d * 0.5 - 8.0, 0, TAU, 48, Color(1, 1, 1, 0.22), 1.0, true)
		var fs := int(d * 0.36)
		c.draw_string(T.font("head"), Vector2(0, m.y + fs * 0.36), tx, HORIZONTAL_ALIGNMENT_CENTER, d, fs, T.CREAM))
	return c


func _chip(text: String, col: Color, tip: String = "") -> Label:
	var l := T.label(text, 12, col)
	l.add_theme_stylebox_override("normal", T.field(Color(col, 0.08), Color(col, 0.55), 7, 1))
	l.add_theme_font_override("font", T.font("bold"))
	if tip != "": l.tooltip_text = tip; l.mouse_filter = Control.MOUSE_FILTER_STOP
	return l


## Button that keeps its own width inside a VBox.
func _add_button(parent: Control, b: Button) -> Button:
	var h := HBoxContainer.new(); parent.add_child(h); h.add_child(b)
	return b


func _small_button(text: String, cb: Callable, tip: String = "", primary: bool = false) -> Button:
	var b := T.action_button(text, cb, primary, 0, 34)
	b.add_theme_font_size_override("font_size", 14); b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	return b


func _message(parent: Control) -> void:
	if msg != "":
		parent.add_child(T.label_bold(msg, 15, T.GOOD if msg_ok else T.BAD))
		msg = ""


# ---------------- Chamber ----------------
func _chamber(c: Control) -> void:
	var s: Dictionary = pol.st()
	var b := _current_bill()
	if pol.coup_risk():
		c.add_child(T.label_bold("Coup risk: several factions have turned against you.", 16, T.BAD))
	if pol.rival.showdown_pending():
		var sd := _small_button("%s moves against you at the session on %s – prepare ›" % [pol.rival.st()["name"], pol.date_text(int(pol.rival.st()["showdown"]))],
			show_page.bind("rival"), "", true)
		_add_button(c, sd)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 22); c.add_child(row)
	var left := VBoxContainer.new(); left.custom_minimum_size.x = 800; left.add_theme_constant_override("separation", 10); row.add_child(left)
	var right := VBoxContainer.new(); right.size_flags_horizontal = Control.SIZE_EXPAND_FILL; right.add_theme_constant_override("separation", 12); row.add_child(right)
	# key figures
	var strip := HBoxContainer.new(); strip.add_theme_constant_override("separation", 10); left.add_child(strip)
	var clim := float(s["climate"])
	var pbv := float(game.macro()["PB"]); var mb := float(game.macro()["MB"])
	_gauge_tile(strip, "Backing", "%.0f" % pbv, "loyalty", pbv / 100.0, T.GOOD if pbv >= 40.0 else T.BAD,
		"Your political capital. Spent on persuasion, extraordinary sessions, cadre policy.")
	_gauge_tile(strip, "Climate of fear", "%.0f" % clim, "tension", clim / 100.0, T.BAD if clim >= 50.0 else (T.WARN if clim >= 25.0 else T.GOOD),
		"Kompromat and purges raise it (−%d a year). The more fearful the Politbüro, the less arguments work." % int(pol.p["climate_decay"]))
	_gauge_tile(strip, "Stasi capacity", "%d / %d" % [int(s["stasi"]), int(pol.p["stasi_max"])], "defence", float(s["stasi"]) / float(pol.p["stasi_max"]), T.INK_SOFT,
		"Investigations left. +%d a year, more with the surveillance build-up." % int(pol.p["stasi_per_year"]))
	_gauge_tile(strip, "Moscow", "%.0f" % mb, "moscow", mb / 100.0, T.GOOD if mb >= 50.0 else T.BAD,
		"Relations with Moscow. A call from Moscow costs %d." % int(pol.p["moscow_cost_relations"]))
	_gauge_tile(strip, "ZK cadres", "%d / %d" % [int(s["zk"]["GS"]), pol.zk_total()], "members", float(s["zk"]["GS"]) / float(pol.zk_total()), Hemicycle.color("GS").darkened(0.25),
		"Central Committee seats held by your own cadres – they always vote for you.")
	# seat diagram
	var hc := Hemicycle.new(); hc.pol = pol; hc.custom_minimum_size = Vector2(800, 470)
	if not b.is_empty():
		var v: Dictionary = b["result"]["votes"] if b["stage"] != "consultation" and b["result"].has("votes") else pol.votes(b)
		hc.votes = v
		hc.zk_yes = b["result"]["zk"] if b["result"].has("zk") and b["stage"] != "consultation" else pol.zk_votes(v)
	hc.selected = sel_member
	hc.seat_clicked.connect(func(id): sel_member = "" if sel_member == id else id; refresh())
	var ak := "%d:%s" % [int(b.get("id", -1)), b.get("stage", "")]
	if ak != _anim:
		_anim = ak; hc.animate()
	left.add_child(hc)
	# faction legend
	var leg := HBoxContainer.new(); leg.add_theme_constant_override("separation", 8); left.add_child(leg)
	var v2: Dictionary = hc.votes
	for f in Hemicycle.ORDER:
		var col: Color = Hemicycle.color(f)
		var pc := PanelContainer.new(); pc.custom_minimum_size.x = 153; leg.add_child(pc)
		var lsb := StyleBoxFlat.new(); lsb.bg_color = T.PAPER_DARK; lsb.border_color = col; lsb.border_width_top = 5
		lsb.set_content_margin_all(10); lsb.shadow_color = Color(0, 0, 0, 0.12); lsb.shadow_size = 2; lsb.shadow_offset = Vector2(0, 2)
		pc.add_theme_stylebox_override("panel", lsb)
		pc.tooltip_text = pol.faction_name(f) + ("" if f == "GS" else "\nLeader: " + pol.member_name(pol.faction_leader(f)))
		var card := VBoxContainer.new(); card.add_theme_constant_override("separation", 3); pc.add_child(card)
		card.add_child(T.label_bold(SHORT[f], 14, col.darkened(0.2)))
		var ids: Array = pol.faction_members(f)
		var line := "ZK %d" % int(s["zk"].get(f, 0))
		if ids.size() > 0: line = "PB %d · " % ids.size() + line
		card.add_child(T.label(line, 13, T.MUTED))
		if not v2.is_empty() and ids.size() > 0:
			var y := 0
			for id in ids: if v2.get(id, false): y += 1
			card.add_child(T.label_bold("%d of %d for" % [y, ids.size()], 13, T.GOOD if y * 2 > ids.size() else T.BAD))
		if f != "GS":
			var disc := float(s["factions"][f]["discontent"])
			card.add_child(T.label("discontent %.0f" % disc, 11, T.FADED))
			var db := T.bar(disc, 100.0, T.BAD, 120); db.custom_minimum_size.y = 6; db.tooltip_text = "Discontent %.0f" % disc
			card.add_child(db)
			if not s["factions"][f]["demand"].is_empty(): card.add_child(_chip("DEMAND", T.BAD, s["factions"][f]["demand"]["item"]["text"]))
	_calendar(left)
	# right column: bill and member
	_message(right)
	_bill_tabs(right)
	if b.is_empty():
		var e := _panel(right, "No bill on the agenda", T.BAND)
		e.add_child(T.rich("[color=#%s]Draft a bill, frame it well, and work on the members before the next session. A unanimous Politbüro is carried by acclamation – a split vote goes to the Central Committee.[/color]" % T.hex(T.MUTED), 14))
		_add_button(e, _small_button("Draft a bill", _open_laws.bind(""), "", true))
	else:
		_bill_card(right, b)
	if sel_member != "":
		_member_card(right, sel_member, b)
	else:
		var hint := _panel(right, "", T.BAND)
		var hh := HBoxContainer.new(); hh.add_theme_constant_override("separation", 12); hint.add_child(hh)
		hh.add_child(T.icon("members", 36))
		hh.add_child(T.label("Click a seat in the chamber to see the member,\nhis projected vote and how to work on him.", 14, T.MUTED))


func _bill_tabs(parent: Control) -> void:
	var s: Dictionary = pol.st()
	var shown := []
	for x in s["bills"]:
		if x["stage"] in pol.UNDER_WAY: shown.append(x)
	var rev: Array = s["bills"].duplicate(); rev.reverse()
	for x in rev:
		if not x["stage"] in pol.UNDER_WAY and shown.size() < 4: shown.append(x)
	if shown.is_empty(): return
	var h := HFlowContainer.new(); h.add_theme_constant_override("h_separation", 6); parent.add_child(h)
	for x in shown:
		var id := int(x["id"])
		var mark: String = {"consultation": "●", "zk": "◐", "volkskammer": "◑", "passed": "✔", "enacted": "✔", "rejected": "✘", "withdrawn": "–"}[x["stage"]]
		var btn := _small_button("%s %s" % [mark, pol.topic_name(x["key"], x["is_module"]).left(22)], func(): sel_bill = id; refresh())
		btn.toggle_mode = true; btn.set_pressed_no_signal(id == int(_current_bill().get("id", -1)))
		btn.tooltip_text = pol.bill_name(x) + " – " + x["stage"]
		h.add_child(btn)
	h.add_child(_small_button("＋ New bill", _open_laws.bind("")))


func _bill_card(parent: Control, b: Dictionary) -> void:
	var v := _panel(parent, pol.topic_name(b["key"], b["is_module"]).get_slice(" (", 0), T.BAND, "Bill %d" % int(b["id"]))
	v.add_child(T.label("%s → %s · framed as \"%s\"" % [pol.level_name(b["key"], b["is_module"], int(b["from"])), pol.level_name(b["key"], b["is_module"], int(b["level"])), pol.framing(b["framing"])["name"]], 14, T.MUTED))
	var st := StageTrack.new(); st.set_bill(b); v.add_child(st)
	if b["stage"] == "consultation":
		var votes: Dictionary = pol.votes(b)
		var y: int = pol.tally(votes); var n := votes.size()
		var h := HBoxContainer.new(); v.add_child(h)
		h.add_child(T.label_bold("Expected %d : %d" % [y, n - y], 18, T.GOOD if y * 2 > n else T.BAD))
		h.add_child(T.label("needs %d" % (n / 2 + 1), 14, T.MUTED))
		var zk: Dictionary = pol.zk_votes(votes)
		var zy := 0
		for f in zk: zy += int(zk[f])
		var zt := "ZK: acclamation" if y == n else "ZK: %d / %d (needs %d)" % [zy, pol.zk_total(), pol.zk_total() / 2 + 1]
		var zl := T.label(zt, 14, T.INK if y == n or zy * 2 > pol.zk_total() else T.BAD); zl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		zl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; zl.tooltip_text = "A unanimous Politbüro is carried by acclamation; a split vote goes to the Central Committee."
		h.add_child(zl)
		_session_label = T.label(_session_text(b), 14, T.ACCENT); v.add_child(_session_label)
		var acts := HBoxContainer.new(); v.add_child(acts)
		acts.add_child(_small_button("Convene now · −%d backing" % int(pol.p["convene_cost"]), func(): _act(pol.convene(b)), "Extraordinary session: vote today.", true))
		acts.add_child(_small_button("Postpone · −%d" % int(pol.p["postpone_cost"]), func(): _act(pol.postpone(b)), "Move to the following session – more time to lobby."))
		acts.add_child(_small_button("Withdraw", func(): _act(pol.withdraw(b)), "Take the bill off the agenda. Deals made for it are void."))
		# faction deals
		var deals := []
		for f in Hemicycle.ORDER:
			if f == "GS" or b["deals"].has(f): continue
			var ids: Array = pol.faction_members(f)
			var fy := 0
			for id in ids: if votes[id]: fy += 1
			if fy * 2 > ids.size(): continue
			var item: Dictionary = pol.deal_item(f)
			if item.is_empty() or item["key"] == b["key"]: continue
			deals.append([f, item])
		if deals.size() > 0:
			v.add_child(T.label("Deals – the faction backs the bill; you pledge one of its goals:", 13, T.MUTED))
			var df := HFlowContainer.new(); df.add_theme_constant_override("h_separation", 6); df.add_theme_constant_override("v_separation", 6); v.add_child(df)
			for d in deals:
				var f: String = d[0]
				var btn := _small_button("%s: %s" % [pol.member_name(pol.faction_leader(f)).get_slice(" ", 1), d[1]["text"]], func(): _act(pol.deal(b, f)),
					"%s backs the bill. Keep the pledge: loyalty up. Break it: discontent +%d." % [pol.faction_name(f), int(pol.p["pledge_broken_discontent"])])
				btn.add_theme_color_override("font_color", Hemicycle.color(f).darkened(0.2)); df.add_child(btn)
		if b["deals"].size() > 0:
			var dl := HFlowContainer.new(); dl.add_theme_constant_override("h_separation", 6); v.add_child(dl)
			for f in b["deals"]: dl.add_child(_chip("Deal: %s back it" % SHORT[f].to_lower(), Hemicycle.color(f)))
	elif b["stage"] in ["zk", "volkskammer"]:
		var r0: Dictionary = b["result"]
		v.add_child(T.label_bold("Politbüro %d : %d%s ✔" % [int(r0["pb_yes"]), int(r0["pb_total"]) - int(r0["pb_yes"]), " (unanimous)" if r0["unanimous"] else ""], 16, T.GOOD))
		if b["stage"] == "zk":
			var vz: Dictionary = pol.votes(b); var zk2: Dictionary = pol.zk_votes(vz); var zy2 := 0
			for f in zk2: zy2 += int(zk2[f])
			v.add_child(T.label("Central Committee today: %s" % ("acclamation – the Politbüro was unanimous" if r0["unanimous"] else "%d of %d would vote for it (needs %d)" % [zy2, pol.zk_total(), pol.zk_total() / 2 + 1]), 14, T.INK if r0["unanimous"] or zy2 * 2 > pol.zk_total() else T.BAD))
		else:
			var ch: float = pol.vk_chance(b)
			v.add_child(T.label("Central Committee %s ✔ · the Volkskammer passes it with %.0f %% certainty%s" % ["by acclamation" if int(r0.get("zk_yes", 0)) == int(r0.get("zk_total", 1)) else "%d / %d" % [int(r0.get("zk_yes", 0)), int(r0.get("zk_total", 0))], ch * 100.0,
				"" if int(b.get("balks", 0)) == 0 else " (balked %d×)" % int(b["balks"])], 14, T.INK))
		_session_label = T.label(_session_text(b), 14, T.ACCENT); v.add_child(_session_label)
		_momentum(v, b)
	else:
		var r: Dictionary = b["result"]
		if r.has("pb_yes"):
			var line := "Politbüro %d : %d%s" % [int(r["pb_yes"]), int(r["pb_total"]) - int(r["pb_yes"]), " (unanimous)" if r["unanimous"] else ""]
			if r.has("zk_yes"): line += " · Central Committee %s" % ("acclamation" if r["unanimous"] else "%d / %d" % [int(r["zk_yes"]), int(r["zk_total"])])
			v.add_child(T.label_bold(line, 16, T.GOOD if b["stage"] in ["passed", "enacted"] else T.BAD))
	if b["stage"] in pol.UNDER_WAY: _outline(v)
	var lg: Array = b["log"].slice(maxi(0, b["log"].size() - (2 if b["stage"] == "consultation" else 4)))
	v.add_child(T.rich("[color=#%s]%s[/color]" % [T.hex(T.FADED), "\n".join(lg)], 12))


func _member_card(parent: Control, id: String, b: Dictionary) -> void:
	var md: Dictionary = pol.member_def(id)
	var fcol: Color = Hemicycle.color(md["faction"]) if md["faction"] != "LEADER" else T.BAND
	var v := _panel(parent, pol.member_name(id), fcol.darkened(0.15), "Politbüro member" if id != "HONECKER" else "General Secretary")
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 14); v.add_child(top)
	top.add_child(_portrait(id, 72))
	var nv := VBoxContainer.new(); nv.add_theme_constant_override("separation", 3); nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(nv)
	if id == "HONECKER":
		nv.add_child(T.label("General Secretary of the SED – you chair the Politbüro.", 14, T.MUTED)); return
	var ms: Dictionary = pol.st()["members"][id]
	var role: String = pol.faction_name(md["faction"])
	if id == pol.faction_leader(md["faction"]): role += " · faction leader"
	nv.add_child(T.label(role, 14, Hemicycle.color(md["faction"]).darkened(0.2)))
	var chips := HFlowContainer.new(); chips.add_theme_constant_override("h_separation", 5); nv.add_child(chips)
	for t in md["traits"]: chips.add_child(_chip(pol.traits[t]["name"], T.MUTED, pol.traits[t]["description"]))
	if ms["file"]: chips.add_child(_chip("Stasi file", T.INK, "Kompromat is available."))
	if ms["enemy"]: chips.add_child(_chip("Enemy", T.BAD, "Votes against you, whatever you do."))
	var lh := HBoxContainer.new(); v.add_child(lh)
	var loy := float(ms["loyalty"])
	var ll := T.label("Loyalty %.0f" % loy, 14); ll.custom_minimum_size.x = 100; lh.add_child(ll)
	lh.add_child(T.bar(loy, 100.0, T.GOOD if loy >= 50.0 else T.WARN, 220))
	lh.add_child(T.label("discipline %.1f" % float(md["discipline"]), 13, T.MUTED))
	if b.is_empty() or b["stage"] != "consultation":
		_investigate_row(v, id); return
	var votes: Dictionary = pol.votes(b)
	var yes: bool = votes[id]
	var head := "Votes FOR" if yes else "Votes AGAINST"
	if b["won"].has(id): head += " – won over (%s)" % str(Politics.ACTION_NAMES.get(b["won"][id], "")).to_lower()
	elif not yes and pol.score(id, b) > -1.5 and pol.score(id, b) <= 0.0: head += " – wavering"
	var lead: String = pol.faction_leader(md["faction"])
	if not b["won"].has(id) and absf(pol.score(id, b)) < float(pol.p["follow_threshold"]) and id != lead and \
		clampf(float(md["discipline"]) + float(pol.mod(id, "discipline")), 0.0, 1.0) >= float(pol.p["discipline_follow"]):
		head += " – follows %s" % pol.member_name(lead)
	v.add_child(T.label_bold(head, 16, T.GOOD if yes else T.BAD))
	var rg := GridContainer.new(); rg.columns = 2; rg.add_theme_constant_override("h_separation", 18); rg.add_theme_constant_override("v_separation", 2); v.add_child(rg)
	for r in pol.reasons(id, b):
		if absf(float(r[1])) < 0.05: continue
		var rl := T.rich("[color=#%s][b]%s%.1f[/b][/color]  %s" % [T.hex(T.GOOD if float(r[1]) > 0.0 else T.BAD), "+" if float(r[1]) > 0.0 else "−", absf(float(r[1])), r[0]], 13)
		rl.custom_minimum_size.x = 230; rl.size_flags_horizontal = Control.SIZE_FILL; rg.add_child(rl)
	if not b["won"].has(id) and not ms["enemy"]:
		var ch: Dictionary = pol.chances(id, b)
		var grid := GridContainer.new(); grid.columns = 2; grid.add_theme_constant_override("h_separation", 6); grid.add_theme_constant_override("v_separation", 6)
		v.add_child(grid)
		for a in Politics.ACTIONS:
			if float(ch[a]) < 0.0 or b["tried"].has(id + ":" + a): continue
			var btn := _small_button("%s  %d%%" % [Politics.ACTION_NAMES[a], roundi(float(ch[a]) * 100.0)], func(): _act(pol.lobby(b, id, a)),
				"%s\nCost: %s" % [ACTION_TIPS[a], pol.cost_text(id, a)], a == "kompromat")
			btn.custom_minimum_size.y = 40; _chance_bar(btn, float(ch[a]))
			btn.custom_minimum_size.x = 200; grid.add_child(btn)
	_investigate_row(v, id)


func _investigate_row(v: Control, id: String) -> void:
	var ms: Dictionary = pol.st()["members"][id]
	if pol.can_investigate(id) and not ms["file"]:
		var btn := _small_button("Stasi: investigate him  (%d left)" % int(pol.st()["stasi"]), func(): _act(pol.investigate(id)),
			"Look for compromising material. Members with secrets are easy. If Mielke is disloyal (below %d) he may warn the target." % int(pol.p["stasi_warn_loyalty"]))
		btn.disabled = float(pol.st()["stasi"]) < 1.0
		_add_button(v, btn)
	elif not pol.can_investigate(id):
		v.add_child(T.label("The Stasi has nothing on him.", 13, T.FADED))


# ---------------- Draft a bill ----------------
func _open_laws(area: String) -> void:
	sel_area = area; sel_topic = []; sel_framing = "none"
	show_page("laws")


func _laws(c: Control) -> void:
	_message(c)
	_focus = null
	if sel_area == "": _law_board(c)
	else: _law_area(c, sel_area)
	if _focus != null:                          # bring the unfolded option or reform into view
		var sc := c.get_parent() as ScrollContainer
		var f: Control = _focus
		get_tree().process_frame.connect(_scroll_to.bind(sc, f), CONNECT_ONE_SHOT)


func _scroll_to(sc: ScrollContainer, f: Control) -> void:
	if is_instance_valid(f) and is_instance_valid(sc):
		sc.ensure_control_visible(f)


## The board: one card per core law with the option in force.
func _law_board(c: Control) -> void:
	var pv: Dictionary = game.principle_view()
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 14); c.add_child(top)
	var un: float = float(pv["unification"])
	top.add_child(T.label_bold("German unification pressure", 15, T.BAD if un >= float(pv["warning"]) else T.INK))
	top.add_child(T.bar(un, float(pv["limit"]), T.BAD, 260))
	top.add_child(T.label("%.0f / %.0f" % [un, float(pv["limit"])], 14, T.MUTED))
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(sp)
	top.add_child(T.label("Bills in consultation: %d of %d · next session %s" % [pol.active_bills().size(), int(pol.p["max_open_bills"]), pol.date_text(pol.next_session())], 14, T.MUTED))
	_opinion_panel(c)
	c.add_child(T.label("The core laws define the Republic. Open one to change it, or to work with the reforms it allows.", 14, T.MUTED))
	var grid := GridContainer.new(); grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12); grid.add_theme_constant_override("v_separation", 12); c.add_child(grid)
	for cv in pv["categories"]: grid.add_child(_area_card(cv))


## What the people are angry about, why, and what they want – and how much it weighs right now.
func _opinion_panel(c: Control) -> void:
	var gr: Dictionary = pol.opinion.grievances()
	var pr: float = pol.opinion.pressure()
	var v := _panel(c, "Public opinion", T.BAND, "satisfaction %.0f · the people's voice counts ×%.1f" % [float(game.macro()["Z"]), pr])
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 18); v.add_child(row)
	for gid in gr:
		var g: Dictionary = gr[gid]
		var val: float = g["value"]
		var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 3); col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.custom_minimum_size.x = 300; row.add_child(col)
		var h := HBoxContainer.new(); col.add_child(h)
		var nm := T.label_bold(g["name"], 14, T.BAD if val >= 60.0 else (T.WARN if val >= 40.0 else T.INK)); nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(nm)
		h.add_child(T.label("%.0f" % val, 14, T.MUTED))
		col.add_child(T.bar(val, 100.0, T.BAD if val >= 60.0 else (T.WARN if val >= 40.0 else T.ACCENT), 300))
		if val >= 25.0:
			var w := T.label("Wants " + g["demand"], 12, T.INK_SOFT); w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(w)
		if not g["causes"].is_empty():
			var cl := T.label("; ".join(g["causes"]).left(1).to_upper() + "; ".join(g["causes"]).substr(1), 12, T.MUTED)
			cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(cl)
	v.add_child(T.label("Economists and ideologues listen to the people on living standard, shortages and housing; when the people demand freedom, the security apparatus and the ideologues harden. The lower satisfaction, the more it counts – also in the Volkskammer.", 12, T.MUTED))


## "The people welcome it (shortages, living standard)" for a bill or a probe of one.
func _people_text(b: Dictionary) -> Array:
	var rc: Dictionary = pol.opinion.reception(b, pol)
	var val: float = rc["value"]
	if absf(val) < 0.03: return ["", T.MUTED]
	var names := []
	for w in rc["why"]:
		if absf(float(w[1])) >= 0.02 and signf(float(w[1])) == signf(val): names.append(w[0].to_lower())
	var word := ("welcome it" if val > 0.0 else "resent it") if absf(val) < 0.25 else ("demand it" if val > 0.0 else "are angry about it")
	return ["The people %s (%s)" % [word, ", ".join(names)], T.GOOD if val > 0.0 else T.BAD]


func _area_card(cv: Dictionary) -> Button:
	var id: String = cv["id"]
	var b := Button.new(); b.custom_minimum_size = Vector2(326, 170); b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", T.field(T.PAPER_DARK, T.PAPER_LINE, 14, 12))
	b.add_theme_stylebox_override("hover", T.field(T.PAPER_DARK, T.ACCENT, 14, 12))
	b.add_theme_stylebox_override("pressed", T.field(T.PAPER_DARK, T.ACCENT, 14, 12))
	var under := {}
	for bl in pol.bills_under_way():
		if bl["key"] == id or bl["key"] in cv["reforms"]: under = bl
	if not under.is_empty():
		for st_name in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(st_name, _glow_box())
		b.custom_minimum_size.y = 236
	b.pressed.connect(_open_laws.bind(id))
	b.tooltip_text = cv["description"]
	var v := VBoxContainer.new(); v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 14; v.offset_top = 12; v.offset_right = -14; v.offset_bottom = -12
	v.add_theme_constant_override("separation", 6); b.add_child(v)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8); v.add_child(h)
	h.add_child(T.icon(cv["icon"], 24))
	h.add_child(T.label(cv["name"].to_upper(), 13, T.MUTED))
	var cur: int = pol.level_of(id, false)
	var name := T.label_bold(pol.level_name(id, false, cur), 17); name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(name)
	if float(cv["progress"]) < 1.0:
		v.add_child(T.label("Phasing in – %.0f %% in force" % (float(cv["progress"]) * 100.0), 13, T.WARN))
	var sp := Control.new(); sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; v.add_child(sp)
	var on := 0
	for k in cv["available"]: if pol.level_of(k, not game.reg.module(k).is_empty()) > 0: on += 1
	v.add_child(T.label("%d of %d reform%s in force" % [on, cv["available"].size(), "" if cv["available"].size() == 1 else "s"] if cv["available"].size() > 0 else "No reforms under this option", 13, T.INK_SOFT))
	if not under.is_empty():
		v.add_child(T.label_bold("Being passed: " + pol.bill_name(under).get_slice(" (", 0), 13, T.ACCENT))
		var tr := StageTrack.new(); tr.set_bill(under); v.add_child(tr)
	for n in v.find_children("*", "Control", true, false): n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


## One core law: its options listed vertically, then the reforms that exist under the option in force.
func _law_area(c: Control, id: String) -> void:
	var cv: Dictionary = {}
	for x in game.principle_view()["categories"]: if x["id"] == id: cv = x
	var head := HBoxContainer.new(); head.add_theme_constant_override("separation", 12); c.add_child(head)
	head.add_child(_small_button("← All core laws", _open_laws.bind("")))
	head.add_child(T.icon(cv["icon"], 30))
	head.add_child(T.head(cv["name"], 22))
	c.add_child(T.label(cv["description"], 14, T.MUTED))
	var cur: int = pol.level_of(id, false)
	section(c, "Core law – exactly one option is in force")
	for i in cv["options"].size(): _option_row(c, cv, i, cur)
	section(c, "Reforms under \"%s\"" % pol.level_name(id, false, cur))
	if cv["available"].is_empty():
		c.add_child(T.label("No reforms exist under this option.", 14, T.MUTED))
	for k in cv["available"]: _reform_row(c, k)
	var gone := []
	for k in cv["reforms"]:
		if not k in cv["available"]: gone.append(_law_def(k)["name"].get_slice(" (", 0))
	if not gone.is_empty():
		c.add_child(T.label("Not possible under this option: " + ", ".join(gone), 13, T.FADED))


func _law_def(key: String) -> Dictionary:
	return game.reg.policy(key) if game.reg.module(key).is_empty() else game.reg.module(key)


func _option_row(parent: Control, cv: Dictionary, i: int, cur: int) -> void:
	var id: String = cv["id"]
	var o: Dictionary = cv["options"][i]
	var ub := _bill_for(id)
	var passing: bool = not ub.is_empty() and int(ub["level"]) == i
	var open: bool = sel_topic.size() > 0 and sel_topic[0] == id and sel_level == i and i != cur and ub.is_empty()
	var v := _card(parent, T.GOOD if i == cur else (T.ACCENT if open else Color.TRANSPARENT))
	if passing: _outline(v)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); v.add_child(h)
	var nm := T.label_bold(("●  " if i == cur else "○  ") + o["name"], 16, T.INK if i == cur or open else T.INK_SOFT)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(nm)
	if i == cur:
		var ph: float = float(cv["progress"])
		h.add_child(_chip("In force" + ("" if ph >= 1.0 else " – phasing in, %.0f %%" % (ph * 100.0)), T.GOOD))
	elif passing:
		h.add_child(_chip("Being passed", T.ACCENT))
	elif ub.is_empty():
		h.add_child(_small_button("Hide ▴" if open else "Propose ▾", func():
			sel_topic = [] if open else [id, false]; sel_level = i; sel_framing = "none"; refresh()))
	var t := T.label(o["text"], 14, T.INK_SOFT); t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(t)
	if i == cur: return
	if passing:
		_under_way(v, ub); _focus = v
		return
	var probe := {"key": id, "is_module": false, "level": i}
	if not open:
		var pro := []; var con := []
		for f in Hemicycle.ORDER:
			if f == "GS": continue
			var s0: float = pol.faction_line(f, probe)
			if s0 > 0.0: pro.append(SHORT[f])
			elif s0 < 0.0: con.append(SHORT[f])
		var bits := []
		if not pro.is_empty(): bits.append("For: " + ", ".join(pro))
		if not con.is_empty(): bits.append("Against: " + ", ".join(con))
		if float(o.get("unif", 0.0)) > 0.0: bits.append("Unification +%d / year" % int(o["unif"]))
		v.add_child(T.label(" · ".join(bits), 13, T.MUTED))
		var pt: Array = _people_text(probe)
		if pt[0] != "": v.add_child(T.label(pt[0], 13, pt[1]))
		return
	_focus = v
	var chips := HFlowContainer.new(); chips.add_theme_constant_override("h_separation", 6); chips.add_theme_constant_override("v_separation", 4); v.add_child(chips)
	for f in Hemicycle.ORDER:
		if f == "GS": continue
		var s: float = pol.faction_line(f, probe)
		chips.add_child(_chip("%s %s" % [SHORT[f], "for" if s > 0.0 else ("against" if s < 0.0 else "neutral")], T.GOOD if s > 0.0 else (T.BAD if s < 0.0 else T.MUTED)))
	if pol.break_penalty(probe) > 0.0:
		chips.add_child(_chip("Big break with the current line", T.BAD, "Every member is %.1f less inclined: the option is far from the one in force. Going step by step is easier." % pol.break_penalty(probe)))
	if float(o.get("unif", 0.0)) > 0.0:
		chips.add_child(_chip("Unification +%d / year" % int(o["unif"]), T.BAD if float(o["unif"]) >= 10.0 else T.WARN, "Pushes the German unification pressure every year it is in force. At 100 the GDR ceases to exist."))
	if float(o.get("reform", 0.0)) > 0.0:
		chips.add_child(_chip("Moscow sees a reform course", T.WARN, "Before 1985 this raises the risk of Soviet intervention; from 1985 Moscow welcomes it."))
	chips.add_child(_chip("Full effect after %d year%s" % [int(o["years"]), "" if int(o["years"]) == 1 else "s"], T.MUTED))
	var ptx: Array = _people_text(probe)
	if ptx[0] != "": chips.add_child(_chip(ptx[0], ptx[1], "Public opinion sways the economists, ideologues and security apparatus and the Volkskammer – the more, the lower satisfaction is."))
	var unlocks := []
	var ends := []
	for k in cv["reforms"]:
		var now: bool = k in cv["available"]
		var then: bool = game.law_available_under(k, o["id"])
		if then and not now: unlocks.append(_law_def(k)["name"].get_slice(" (", 0))
		if now and not then: ends.append(_law_def(k)["name"].get_slice(" (", 0))
	if not unlocks.is_empty(): v.add_child(T.label("Allows: " + ", ".join(unlocks), 13, T.GOOD))
	if not ends.is_empty(): v.add_child(T.label("Abolishes: " + ", ".join(ends), 13, T.BAD))
	_bill_box(v, id, false, cur)


func _reform_row(parent: Control, key: String) -> void:
	var is_mod: bool = not game.reg.module(key).is_empty()
	var d := _law_def(key)
	var lvl: int = pol.level_of(key, is_mod)
	var ub := _bill_for(key)
	var open: bool = sel_topic.size() > 0 and sel_topic[0] == key and ub.is_empty()
	var v := _card(parent, T.ACCENT if open else Color.TRANSPARENT)
	if not ub.is_empty(): _outline(v)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); v.add_child(h)
	var nm := T.label(d["name"], 15, T.INK if lvl > 0 else T.INK_SOFT); nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; nm.clip_text = true; h.add_child(nm)
	h.add_child(T.bar(lvl, 3.0, T.ACCENT, 90))
	var ln := T.label(pol.level_name(key, is_mod, lvl), 13, T.MUTED); ln.custom_minimum_size.x = 220; ln.clip_text = true; h.add_child(ln)
	var cap: int = game.law_cap(key)
	if not ub.is_empty():
		h.add_child(_chip("Being passed → %s" % pol.level_name(key, is_mod, int(ub["level"])), T.ACCENT))
		_under_way(v, ub)
		return
	if not open and lvl < cap:
		var pt: Array = _people_text({"key": key, "is_module": is_mod, "level": lvl + 1})
		if pt[0] != "" and absf(float(pol.opinion.reception({"key": key, "is_module": is_mod, "level": lvl + 1}, pol)["value"])) >= 0.15:
			h.add_child(_chip(pt[0].replace("The people ", "People "), pt[1], "How the people would receive the next level"))
	h.add_child(_small_button("Hide ▴" if open else "Change ▾", func():
		sel_topic = [] if open else [key, is_mod]; sel_framing = "none"
		sel_level = clampi(1 if lvl == 0 else (lvl - 1 if lvl >= cap else lvl + 1), 0, cap); refresh()))
	if not open: return
	_focus = v
	var t := T.label(d["description"], 14, T.INK_SOFT); t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(t)
	if cap < 3: v.add_child(T.label("The core laws in force allow at most level %d." % cap, 13, T.WARN))
	var lv := HBoxContainer.new(); lv.add_theme_constant_override("separation", 6); v.add_child(lv)
	lv.add_child(T.label("Target level ", 14))
	for i in 4:
		var b := T.button(pol.level_name(key, is_mod, i) if not is_mod else str(i), func(): sel_level = i; refresh()); b.toggle_mode = true
		b.set_pressed_no_signal(i == sel_level); b.disabled = i == lvl or i > cap; b.focus_mode = Control.FOCUS_NONE
		if is_mod: b.tooltip_text = d["levels"][i]
		lv.add_child(b)
	if is_mod: v.add_child(T.label("%d: %s" % [sel_level, d["levels"][sel_level]], 13, T.INK_SOFT))
	_bill_box(v, key, is_mod, lvl)


## The bill for the chosen option or level: framing, live preview of the vote, table it.
func _bill_box(parent: Control, key: String, is_mod: bool, cur: int) -> void:
	for bl in pol.active_bills():
		if bl["key"] == key:
			parent.add_child(T.label("A bill on this is already in consultation – %s." % _session_text(bl), 14, T.ACCENT))
			var bid: int = int(bl["id"])
			_add_button(parent, _small_button("Open it in the chamber", func(): sel_bill = bid; show_page("chamber"), "", true))
			return
	var kind: String = pol.bill_kind({"key": key, "is_module": is_mod, "level": sel_level})
	parent.add_child(T.label("Framing – the argument you lead with", 15, T.ACCENT))
	var fr := HFlowContainer.new(); fr.add_theme_constant_override("h_separation", 6); parent.add_child(fr)
	for f in pol.cfg["framings"]:
		var fid: String = f["id"]
		var b := T.button(f["name"], func(): sel_framing = fid; refresh()); b.toggle_mode = true; b.focus_mode = Control.FOCUS_NONE
		b.set_pressed_no_signal(fid == sel_framing); b.tooltip_text = f["description"]; fr.add_child(b)
	var ff: Dictionary = pol.framing(sel_framing)
	if not ff["fits"].is_empty() and not kind in ff["fits"]:
		parent.add_child(T.label("Hardly convincing for %s – the effect is weak." % kind.to_lower(), 13, T.WARN))
	var fx := HFlowContainer.new(); fx.add_theme_constant_override("h_separation", 6); parent.add_child(fx)
	for f in Hemicycle.ORDER:
		var bonus: float = pol.framing_bonus(sel_framing, f, kind)
		if absf(bonus) > 0.01: fx.add_child(_chip("%s %s%.1f" % [SHORT[f], "+" if bonus > 0.0 else "−", absf(bonus)], T.GOOD if bonus > 0.0 else T.BAD))
	var preview := {"key": key, "is_module": is_mod, "level": sel_level, "framing": sel_framing, "won": {}, "tried": {}, "deals": {}}
	var votes: Dictionary = pol.votes(preview)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 18); parent.add_child(row)
	var hc := Hemicycle.new(); hc.pol = pol; hc.custom_minimum_size = Vector2(520, 290); hc.votes = votes; hc.zk_yes = pol.zk_votes(votes)
	row.add_child(hc)
	var side := VBoxContainer.new(); side.add_theme_constant_override("separation", 10); side.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(side)
	var y: int = pol.tally(votes)
	side.add_child(T.label_bold("Support today: %d of %d (needs %d)" % [y, votes.size(), votes.size() / 2 + 1], 16, T.GOOD if y * 2 > votes.size() else T.BAD))
	var pt2: Array = _people_text(preview)
	if pt2[0] != "":
		var mv: int = pol.opinion_votes(preview)
		side.add_child(T.label("%s%s" % [pt2[0], "" if mv == 0 else " – %+d vote%s" % [mv, "" if absi(mv) == 1 else "s"]], 14, pt2[1]))
	side.add_child(T.label("You can still lobby members, make deals and\nbring in Moscow before the session.", 13, T.MUTED))
	var go := _small_button("Table the bill – session %s" % pol.date_text(pol.next_session()), _table.bind(key, is_mod), "", true)
	go.disabled = sel_level == cur or (not pol.is_core(key) and sel_level > game.law_cap(key))
	_add_button(side, go)


# ---------------- Cadres ----------------
func _cadres(c: Control) -> void:
	_message(c)
	var s: Dictionary = pol.st()
	var nc: int = pol.next_congress()
	c.add_child(T.rich("The Central Committee has [b]%d[/b] seats; [b]%d[/b] are your own cadres. %s" % [pol.zk_total(), int(s["zk"]["GS"]),
		("The next party congress (%d) re-elects it: your cadres grow with your backing, restless factions mobilise." % nc) if nc > 0 else ""], 15))
	# stacked seat bar
	var bar := Control.new(); bar.custom_minimum_size = Vector2(0, 34); c.add_child(bar)
	bar.draw.connect(func():
		var x := 0.0
		for f in Hemicycle.ORDER:
			var w: float = bar.size.x * float(s["zk"].get(f, 0)) / float(pol.zk_total())
			bar.draw_rect(Rect2(x, 0, w - 2.0, 34), Hemicycle.color(f))
			bar.draw_string(T.font("bold"), Vector2(x, 23), "%s %d" % [SHORT[f], int(s["zk"].get(f, 0))], HORIZONTAL_ALIGNMENT_CENTER, w, 14, T.CREAM)
			x += w)
	section(c, "Cadre policy in the Central Committee")
	c.add_child(T.label("Promote your own people into vacant posts: %d seats of a faction go to your cadres (−%d backing, the faction's discontent +%d, once per faction and year)." % [int(pol.p["promote_seats"]), int(pol.p["promote_cost"]), int(pol.p["promote_discontent"])], 14, T.MUTED))
	var pr := HFlowContainer.new(); pr.add_theme_constant_override("h_separation", 8); c.add_child(pr)
	for f in Hemicycle.ORDER:
		if f == "GS": continue
		var why: String = pol.can_promote(f)
		var b := _small_button("Promote cadres against the %s" % SHORT[f].to_lower(), func(): _act(pol.promote(f)), why)
		b.disabled = why != ""; b.add_theme_color_override("font_color", Hemicycle.color(f).darkened(0.2)); pr.add_child(b)
	section(c, "Politbüro members")
	c.add_child(T.label("Retire a member \"for health reasons\": a loyal successor takes the seat (−%d backing, climate of fear +%d, the faction's discontent +%d, once a year, not faction leaders)." % [int(pol.p["retire_cost"]), int(pol.p["retire_climate"]), int(pol.p["retire_discontent"])], 14, T.MUTED))
	var grid := GridContainer.new(); grid.columns = 2; grid.add_theme_constant_override("h_separation", 14); grid.add_theme_constant_override("v_separation", 10); c.add_child(grid)
	for f in Hemicycle.ORDER:
		for id in pol.faction_members(f):
			var v := _card(grid, Hemicycle.color(f)); v.get_parent().get_parent().custom_minimum_size.x = 640
			var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 12); v.add_child(h)
			h.add_child(_portrait(id, 44))
			var nv := VBoxContainer.new(); nv.add_theme_constant_override("separation", 2); nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(nv)
			nv.add_child(T.label_bold(pol.member_name(id), 15))
			var tr := []
			for t in pol.member_def(id)["traits"]: tr.append(pol.traits[t]["name"])
			nv.add_child(T.label("%s · loyalty %.0f%s" % [SHORT[f], float(pol.st()["members"][id]["loyalty"]), (" · " + ", ".join(tr)) if tr.size() > 0 else ""], 13, T.MUTED))
			var why: String = pol.can_retire(id)
			if why != "Faction leaders cannot be retired":
				var b := _small_button("Retire", func(): _act(pol.retire(id)), why)
				b.disabled = why != ""; h.add_child(b)
			var sb := _small_button("Seat", _show_seat.bind(id), "Show in the chamber")
			h.add_child(sb)


# ---------------- Rival ----------------
func _rival(c: Control) -> void:
	RivalPage.new(self).build(c)


# ---------------- Pledges & demands ----------------
func _demands(c: Control) -> void:
	_message(c)
	var s: Dictionary = pol.st()
	section(c, "Your pledges")
	if s["pledges"].is_empty():
		c.add_child(T.label("No open pledges. Deals with faction leaders create pledges.", 14, T.MUTED))
	for pl in s["pledges"]:
		var f: String = pl["faction"]
		var v := _panel(c, pl["item"]["text"], Hemicycle.color(f).darkened(0.15), "Pledge to " + SHORT[f].to_lower())
		v.add_child(T.label("Keep it by the end of %d. Kept: loyalty +%d, discontent %d. Broken: discontent +%d, loyalty %d." % [int(pl["due"]),
			int(pol.p["pledge_kept_loyalty"]), int(pol.p["pledge_kept_discontent"]), int(pol.p["pledge_broken_discontent"]), int(pol.p["pledge_broken_loyalty"])], 13, T.MUTED))
		var it: Dictionary = pl["item"]
		_add_button(v, _small_button("Draft it", func(): _prefill(it), "", true))
	section(c, "Faction demands")
	var any := false
	for f in pol.cfg["factions"]:
		var dem: Dictionary = s["factions"][f]["demand"]
		if dem.is_empty(): continue
		any = true
		var v := _panel(c, dem["item"]["text"], Hemicycle.color(f).darkened(0.15), "Demand of the " + SHORT[f].to_lower())
		v.add_child(T.label("Deadline: end of %d · raised because of %s. Fulfil it: loyalty up, discontent down. Ignore it: the opposite." % [int(dem["deadline"]) + 1, dem["reason"]], 13, T.MUTED))
		var it: Dictionary = dem["item"]
		_add_button(v, _small_button("Draft it", func(): _prefill(it), "", true))
	if not any:
		c.add_child(T.label("No open demands. Factions raise demands when discontent is high or when one of their goals has a majority.", 14, T.MUTED))


func _show_seat(id: String) -> void:
	sel_member = id; show_page("chamber")


func _table(key: String, is_mod: bool) -> void:
	var r: Dictionary = pol.draft(key, is_mod, sel_level, sel_framing)
	if not r["ok"]:
		_act(r); return
	sel_bill = int(r["bill"]["id"]); sel_topic = []; sel_framing = "none"
	show_page("chamber"); game.state_changed.emit()


func _prefill(item: Dictionary) -> void:
	var d: Dictionary = game.reg.module(item["key"]) if item["module"] else game.reg.policy(item["key"])
	sel_area = d.get("core", ""); sel_topic = [item["key"], item["module"]]; sel_level = int(item["level"]); sel_framing = "none"
	show_page("laws")


# ---------------- Laws ----------------
func _history(c: Control) -> void:
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 24); c.add_child(row)
	var right := VBoxContainer.new(); right.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(right)
	section(right, "History of bills")
	var bills: Array = pol.st()["bills"].duplicate(); bills.reverse()
	if bills.is_empty(): right.add_child(T.label("No bills yet.", 14, T.MUTED))
	for b in bills:
		var col: Color = {"consultation": T.ACCENT, "passed": T.GOOD, "enacted": T.GOOD, "rejected": T.BAD, "withdrawn": T.FADED}[b["stage"]]
		var v := _panel(right, pol.bill_name(b).get_slice(" (", 0), col.darkened(0.1) if b["stage"] != "withdrawn" else T.FADED, b["stage"])
		v.add_child(T.rich("[color=#%s]%s[/color]" % [T.hex(T.FADED), "\n".join(b["log"])], 12))
	section(right, "Politbüro log")
	var lg: Array = pol.st()["log"].slice(maxi(0, pol.st()["log"].size() - 14)); lg.reverse()
	right.add_child(T.rich("[color=#%s]%s[/color]" % [T.hex(T.MUTED), "\n".join(lg)], 12))
