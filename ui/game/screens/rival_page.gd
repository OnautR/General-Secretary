extends RefCounted
## Politbüro screen, page "Rival" (core/rival.gd): the dossier of the comrade who wants your chair – his
## power (exact only under a Stasi watch), what feeds him, his known conspirators, the vote if he moved
## today, your counter-moves and his moves so far. Without a rival: where pressure is building by
## archetype, and the rivals who fell. Uses the screen's building blocks.

const T := preload("res://ui/game/game_theme.gd")

var scr     # the Politbüro screen


func _init(screen) -> void:
	scr = screen


## A label that wraps inside its column.
## A full-width panel straight on the page (a minimum width so its paper frame never draws at size 0).
func _wide_panel(c: Control, title: String, band: Color) -> VBoxContainer:
	var col := VBoxContainer.new(); col.custom_minimum_size.x = 900; c.add_child(col)
	return scr._panel(col, title, band)


func _text(text: String, size: int = 14, color: Color = T.MUTED) -> RichTextLabel:
	return T.rich("[color=#%s]%s[/color]" % [T.hex(color), text], size)


func build(c: Control) -> void:
	scr._message(c)
	var rv = scr.pol.rival
	var s: Dictionary = rv.st()
	if rv.ousted():
		var o := _wide_panel(c, "You have been ousted", T.BAD)
		o.add_child(T.label("%s's motion passed. The Politbüro retired you \"for health reasons\"." % s["name"], 15))
		_rival_history(c)
		return
	if not rv.active():
		_no_rival(c)
		return
	var a: Dictionary = rv.arch()
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 18); c.add_child(row)
	var left := VBoxContainer.new(); left.custom_minimum_size.x = 470; left.add_theme_constant_override("separation", 12); row.add_child(left)
	var mid := VBoxContainer.new(); mid.custom_minimum_size.x = 400; mid.add_theme_constant_override("separation", 12); row.add_child(mid)
	var right := VBoxContainer.new(); right.size_flags_horizontal = Control.SIZE_EXPAND_FILL; right.add_theme_constant_override("separation", 10); row.add_child(right)
	# dossier
	var d: VBoxContainer = scr._panel(left, "Dossier – " + str(a["name"]), T.BAND, "since %d" % int(s["since"]))
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 14); d.add_child(h)
	h.add_child(scr._portrait(s["id"], 84))
	var nv := VBoxContainer.new(); nv.add_theme_constant_override("separation", 2); nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(nv)
	nv.add_child(T.head(s["name"], 24, T.INK))
	nv.add_child(T.label("%s · %s" % [s["office"], scr.pol.faction_name(scr.pol.member_def(s["id"])["faction"])], 14, T.MUTED))
	nv.add_child(T.label("\"%s\"" % a["epithet"], 14, T.ACCENT))
	var chips := HFlowContainer.new(); chips.add_theme_constant_override("h_separation", 6); nv.add_child(chips)
	if s["heir"]: chips.add_child(scr._chip("YOUR HEIR", T.GOOD, "Designated successor – he does not plot while you stay strong"))
	if rv.showdown_pending(): chips.add_child(scr._chip("MOVES ON %s" % scr.pol.date_text(int(s["showdown"])).to_upper(), T.BAD, "He will move for your retirement at this session"))
	if rv.watched(): chips.add_child(scr._chip("WATCHED", T.INK_SOFT, "The Stasi follows him until %s" % scr.pol.date_text(int(s["watch_until"]))))
	if scr.pol.st()["members"][s["id"]]["file"]: chips.add_child(scr._chip("STASI FILE", T.INK_SOFT, "Kompromat is possible"))
	if a.get("moscow_backed", false): chips.add_child(scr._chip("MOSCOW'S FRIEND", T.BAD, "Moscow protects him while relations are below %d" % int(rv.p["moscow_protects_below"])))
	d.add_child(T.rich("[color=#%s]%s[/color]" % [T.hex(T.MUTED), a["text"]], 14))
	# power
	var pv: Array = rv.power_view()
	var ph := HBoxContainer.new(); d.add_child(ph)
	var pl := T.label_bold("Power %s" % ("%.0f" % pv[0] if pv[2] else "%.0f–%.0f (estimate)" % [pv[0], pv[1]]), 16, T.BAD)
	pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ph.add_child(pl)
	ph.add_child(T.label("at %d he moves" % int(rv.p["showdown_power"]), 13, T.MUTED))
	_power_gauge(d, pv)
	if not pv[2]:
		d.add_child(T.label("Only a Stasi watch shows the exact figure%s." % (" – Mielke's hints narrow the guess" if rv.loyalty("MIELKE") >= float(rv.p["mielke_intel_loyalty"]) else ""), 12, T.FADED))
	# feeds
	var fp: VBoxContainer = scr._panel(left, "What feeds him", T.BAND, "per month")
	if s["heir"]:
		fp.add_child(_text("Nothing – as your heir he waits. He stops waiting if your backing falls below %d or his loyalty below %d." % [int(rv.p["heir_break_backing"]), int(rv.p["heir_break_loyalty"])], 14, T.MUTED))
	else:
		var tot := 0.0
		for r in rv.breakdown():
			var hidden: bool = str(r[0]).contains("conspirator") and not rv.watched()
			if not hidden: tot += float(r[1])
			var rr := HBoxContainer.new(); fp.add_child(rr)
			var tl := T.label("His conspirators" if hidden else str(r[0]), 14); tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; rr.add_child(tl)
			rr.add_child(T.label_bold("?" if hidden else "%+.1f" % float(r[1]), 14, T.MUTED if hidden else (T.BAD if float(r[1]) > 0.0 else T.GOOD)))
		var tr := HBoxContainer.new(); fp.add_child(tr)
		var tt := T.label_bold("This month", 14); tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL; tr.add_child(tt)
		tr.add_child(T.label_bold(("%+.1f" if rv.watched() else "at least %+.1f") % tot, 15, T.BAD if tot > 0.0 else T.GOOD))
		fp.add_child(_text("Grudges add at once: defeated bills, broken pledges, ignored demands, laws against his faction's line, purges.", 12, T.FADED))
	# conspirators
	var cp: VBoxContainer = scr._panel(mid, "Conspirators", T.BAND, ("%d" % s["supporters"].size()) if rv.watched() else "%d known" % s["known"].size())
	if s["known"].is_empty():
		cp.add_child(T.label("None that you know of." if not rv.watched() else "Nobody – yet.", 14, T.MUTED))
	for id in s["known"]:
		var ch := HBoxContainer.new(); ch.add_theme_constant_override("separation", 10); cp.add_child(ch)
		ch.add_child(scr._portrait(id, 34))
		var cv := VBoxContainer.new(); cv.add_theme_constant_override("separation", 0); cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ch.add_child(cv)
		cv.add_child(T.label_bold(scr.pol.member_name(id), 14))
		cv.add_child(T.label("%s · loyalty %.0f" % [scr.SHORT.get(scr.pol.member_def(id)["faction"], ""), rv.loyalty(id)], 12, T.MUTED))
		var why: String = rv.can("win_back", id)
		var wb: Button = scr._small_button("Win back %.0f %%" % (rv.win_back_chance(id) * 100.0), func(): scr._act(rv.act("win_back", id)),
			why if why != "" else "Costs %s. Success: he leaves the conspiracy, loyalty +%d." % [rv.cost_text("win_back"), int(rv.p["win_back_loyalty"])])
		wb.disabled = why != ""; scr._chance_bar(wb, rv.win_back_chance(id)); ch.add_child(wb)
	if not rv.watched():
		cp.add_child(_text("The Stasi has no full picture. In the chamber, members who have quietly cooled on you show a \"(?)\".", 12, T.FADED))
	# the vote
	var vp: VBoxContainer = scr._panel(mid, "If it came to a vote today", T.BAND)
	var sv: Dictionary = rv.showdown_votes()
	var pvv: Dictionary = rv.purge_votes()
	var n: int = sv.size()
	if rv.watched():
		var against: int = n - scr.pol.tally(sv)
		vp.add_child(T.label_bold("His motion to retire you: %d of %d against you" % [against, n], 15, T.BAD if against * 2 > n else T.GOOD))
		vp.add_child(T.label_bold("Your motion to expel him: %d of %d with you" % [scr.pol.tally(pvv), n], 15, T.GOOD if scr.pol.tally(pvv) * 2 > n else T.BAD))
	else:
		var known_against := 1
		for id in sv:
			if not sv[id] and id != s["id"] and (id in s["known"] or not id in s["supporters"]): known_against += 1
		vp.add_child(T.label_bold("At least %d of %d against you" % [known_against, n], 15, T.BAD if known_against * 2 > n else T.INK))
		vp.add_child(_text("Hidden conspirators would add to this. %d votes are needed to oust you." % (n / 2 + 1), 13, T.MUTED))
	vp.add_child(_text("Against you: his conspirators, your enemies, members with loyalty below %d and the disciplined followers of a conspiring faction leader." % int(rv.p["showdown_loyalty"]), 12, T.FADED))
	# your moves
	right.add_child(T.head("Your moves", 20))
	for act in rv.ACTIONS:
		var v: VBoxContainer = scr._card(right, T.BAND)
		var top := HBoxContainer.new(); v.add_child(top)
		var tl2 := T.label_bold(rv.ACTION_NAMES[act], 16); tl2.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(tl2)
		top.add_child(T.label(rv.cost_text(act), 13, T.MUTED))
		v.add_child(T.rich("[color=#%s]%s[/color]" % [T.hex(T.MUTED), rv.ACTION_TEXT[act]], 13))
		var why2: String = rv.can(act)
		var b: Button = scr._small_button(rv.ACTION_NAMES[act], func(): scr._act(rv.act(act)), why2, act in ["watch", "rally"])
		b.disabled = why2 != ""; scr._add_button(v, b)
		if why2 != "": v.add_child(T.label(why2, 12, T.FADED))
	_rival_history(left)


func _power_gauge(parent: Control, pv: Array) -> void:
	var g := Control.new(); g.custom_minimum_size = Vector2(0, 24); parent.add_child(g)
	g.draw.connect(func():
		var w := g.size.x
		g.draw_rect(Rect2(0, 3, w, 18), Color(T.PAPER_LINE, 0.6))
		var lo: float = float(pv[0]) / 100.0 * w
		var hi: float = float(pv[1]) / 100.0 * w
		g.draw_rect(Rect2(0, 3, lo, 18), T.BAD)
		if not pv[2]:
			g.draw_rect(Rect2(lo, 3, hi - lo, 18), Color(T.BAD, 0.3))
			var x := lo
			while x < hi:
				g.draw_line(Vector2(x, 21), Vector2(minf(x + 10.0, hi), 3), Color(T.BAD, 0.6), 1.5)
				x += 7.0
		for t in [25, 50, 75]: g.draw_line(Vector2(w * t / 100.0, 3), Vector2(w * t / 100.0, 21), Color(T.CREAM, 0.6), 1.0)
		g.draw_rect(Rect2(0, 3, w, 18), T.RULE, false, 1.0))


## No rival yet: where pressure is building (by archetype), then the rivals who fell.
func _no_rival(c: Control) -> void:
	var rv = scr.pol.rival
	var s: Dictionary = rv.st()
	var y: int = scr.game.year() + 1
	var p := _wide_panel(c, "No rival – yet", T.BAND)
	var when := ""
	if y < int(rv.p["emerge_year"]): when = "In the first years after the change at the top nobody dares. From %d someone will." % int(rv.p["emerge_year"])
	elif y < int(s["cooldown_until"]): when = "After the last rival's fall nobody dares – until %d at the earliest." % int(s["cooldown_until"])
	else: when = "Someone rises as soon as enough pressure has built up behind him."
	p.add_child(_text(when + " Who it will be depends on what you do: every faction remembers its grudges, and every failure feeds a different kind of man.", 14, T.MUTED))
	scr.section(c, "Where pressure is building")
	var grid := GridContainer.new(); grid.columns = 2; grid.add_theme_constant_override("h_separation", 14); grid.add_theme_constant_override("v_separation", 10); c.add_child(grid)
	var thr := float(rv.p["emerge_score"])
	for a in rv.cfg["archetypes"]:
		var v: VBoxContainer = scr._card(grid, T.BAND); v.get_parent().get_parent().custom_minimum_size.x = 640
		var sc: float = rv.emerge_score(a)
		var top := HBoxContainer.new(); v.add_child(top)
		top.add_child(T.icon(a.get("icon", "politburo"), 30))
		var tl := T.label_bold("%s – %s" % [a["name"], a["epithet"]], 15); tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(tl)
		var fs := []
		for f in a["factions"]: fs.append(scr.SHORT.get(f, f))
		top.add_child(T.label(", ".join(fs), 13, T.MUTED))
		var bar := T.bar(minf(sc, thr * 2.0), thr * 2.0, T.BAD if sc >= thr else T.WARN, 600); bar.custom_minimum_size.y = 8
		bar.tooltip_text = "Pressure %.0f – a rival rises at about %.0f" % [sc, thr]; v.add_child(bar)
		var fe: Array = rv.feeds(a)
		var txt := []
		for f in fe: txt.append(str(f[0]))
		var gr := 0.0
		for f in a["factions"]: gr += float(s["pools"].get(f, 0.0))
		if gr >= 1.0: txt.append("grudges %.0f" % gr)
		v.add_child(T.label(", ".join(txt) if txt.size() > 0 else "Nothing feeds him.", 13, T.MUTED))
	_rival_history(c)


func _rival_history(c: Control) -> void:
	var s: Dictionary = scr.pol.rival.st()
	if s["moves"].size() > 0:
		scr.section(c, "His moves")
		var mv: Array = s["moves"].slice(-10)
		mv.reverse()
		for m in mv: c.add_child(_text(str(m), 13))
	if s["fallen"].size() > 0:
		scr.section(c, "Rivals who fell")
		for f in s["fallen"]:
			c.add_child(_text("%s (%s, %s) – %d–%d, %s%s" % [f["name"], f["office"], scr.pol.rival.arch(f["arch"]).get("name", ""), int(f["since"]), int(f["year"]),
				f["outcome"], (" – " + str(f["detail"])) if str(f.get("detail", "")) != "" else ""], 14, T.INK))
