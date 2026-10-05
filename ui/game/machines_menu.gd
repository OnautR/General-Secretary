extends Panel
## Update machines (production methods, like Victoria 3): which generation of machines a Kombinat runs on.
##   Top    – domestic machine production this year: what upkeep takes (automatic), what is left for building
##   Left   – the Kombinate with their machines, technology and retooling under way
##   Right  – the chosen Kombinat: its methods as a ladder of cards (old → standard → Western → modern domestic
##            after research) with technology, what switching brings a year, retooling cost and time, upkeep
##            or spare parts; financing for Western machines; its works with their machines and "Renew"
## Switching runs game.execute({"type": "set_method"}); renewing {"type": "build", "project": "modernise"}.

signal closed

const T := preload("res://ui/game/game_theme.gd")
const PaperBox := preload("res://ui/game/proto/paper_box.gd")
const ProtoBar := preload("res://ui/game/proto/proto_bar.gd")
const BuildMenu := preload("res://ui/game/build_menu.gd")
const SIZE := Vector2(1280, 790)
const GOOD_ORDER := ["MACH", "CONS", "RAW", "ARMS"]
const FIN := [["credit", "Credit"], ["cash", "Cash"], ["compensation", "Compensation"]]
const ORIGIN_ICON := {"DOM": "machines", "WEST": "mode_industry"}
const CARD_W := 212.0

var hud
var game
var sel := ""                 # Kombinat shown
var financing := "credit"
var list_scroll: ScrollContainer
var keep_scroll := 0


func _init() -> void:
	add_theme_stylebox_override("panel", PaperBox.new(0))
	mouse_filter = Control.MOUSE_FILTER_STOP


func setup(h, kombinat_id: String = "") -> void:
	hud = h; game = h.game
	size = SIZE; custom_minimum_size = SIZE
	sel = kombinat_id
	refresh()


func refresh() -> void:
	if is_instance_valid(list_scroll): keep_scroll = list_scroll.scroll_vertical
	for c in get_children(): c.queue_free()
	var ov: Array = game.methods_overview()
	if sel == "" and ov.size() > 0: sel = ov[0]["id"]
	var band := T.title_band("Update machines", "", "production methods of the Kombinate")
	band.get_child(0).add_child(T.close_button(func(): closed.emit()))
	_at(self, band, Vector2(8, 8), Vector2(SIZE.x - 16, 44))
	_machine_strip()
	_list(ov)
	if sel != "": _kombinat(game.method_view(sel, financing))
	if is_inside_tree(): _restore.call_deferred(keep_scroll)


func _restore(v: int) -> void:
	await get_tree().process_frame
	if is_instance_valid(list_scroll): list_scroll.scroll_vertical = v


# ---------------- top: domestic machines ----------------
func _machine_strip() -> void:
	var m: Dictionary = game.machine_balance()
	var supply := float(m["supply"]); var need := float(m["upkeep_need"]); var cov := float(m["coverage"])
	_at(self, T.label("Domestic machine production", 12, T.ACCENT), Vector2(20, 60))
	_at(self, T.num("%.1f bn M a year" % supply, 19), Vector2(20, 74))
	var bar := ProtoBar.new("gold" if cov >= 0.999 else "red", Vector2(300, 22)); bar.font_size = 13
	bar.value = need / maxf(supply, 0.01); bar.text = "upkeep takes %.1f" % need
	bar.tooltip_text = "Every year domestic machines replace the worn ones in all works – automatically, before anything is built.\nBetter machines need more upkeep. If machine-building cannot deliver, the stockpile fills the gap; beyond that technology ages."
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_at(self, bar, Vector2(250, 66), Vector2(300, 22))
	var left := maxf(0.0, supply - need)
	var msg := "%.1f bn M left for building projects" % left if cov >= 0.999 else "only %.0f %% of the upkeep delivered – technology ages" % (cov * 100.0)
	_at(self, T.label(msg, 13, T.GOOD if cov >= 0.999 else T.BAD), Vector2(250, 92), Vector2(300, 18))
	var mv: Dictionary = game.machinery_view()
	_at(self, T.label("Western machines", 12, T.ACCENT), Vector2(600, 60))
	_at(self, T.num("%.2f bn VM spare parts a year" % mv["spare"], 19), Vector2(600, 74))
	var credit := "credit freeze – cash or compensation only" if mv["credit_freeze"] else "reserves %.2f bn VM · KoKo heat %.0f %%" % [mv["reserves"], float(mv["heat"]) * 100.0]
	_at(self, T.label(credit, 13, T.BAD if mv["credit_freeze"] else T.MUTED), Vector2(600, 96), Vector2(380, 18))
	var note := T.label("Upkeep is automatic. New machines – a better production method – are your decision, per Kombinat.", 13, T.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_at(self, note, Vector2(990, 62), Vector2(270, 50))
	var r := ColorRect.new(); r.color = T.RULE; r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(self, r, Vector2(8, 120), Vector2(SIZE.x - 16, 1))


# ---------------- left: the Kombinate ----------------
func _list(ov: Array) -> void:
	list_scroll = ScrollContainer.new(); list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_at(self, list_scroll, Vector2(12, 130), Vector2(320, SIZE.y - 142))
	var v := VBoxContainer.new(); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; v.add_theme_constant_override("separation", 4)
	list_scroll.add_child(v)
	for good in GOOD_ORDER:
		var first := true
		for k in ov:
			if k["good"] != good: continue
			if first:
				var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6); v.add_child(h)
				var sw := ColorRect.new(); sw.color = T.GOOD_COLORS[good]; sw.custom_minimum_size = Vector2(10, 10)
				sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(sw)
				h.add_child(T.head(T.GOOD_NAMES[good], 13, T.MUTED)); first = false
			v.add_child(_kombinat_card(k))


func _kombinat_card(k: Dictionary) -> Control:
	var on: bool = k["id"] == sel
	var b := Button.new(); b.focus_mode = Control.FOCUS_NONE; b.custom_minimum_size = Vector2(0, 56)
	b.add_theme_stylebox_override("normal", T.field(T.GOLD_FILL if on else T.PAPER_DARK, T.GOLD if on else T.PAPER_LINE, 0, 0))
	b.add_theme_stylebox_override("hover", T.field(T.GOLD_FILL if on else Color("#fbf1dc"), T.GOLD, 0, 0))
	b.add_theme_stylebox_override("pressed", T.field(T.GOLD_FILL, T.GOLD, 0, 0))
	var kid: String = k["id"]
	b.pressed.connect(func(): sel = kid; refresh())
	var stripe := ColorRect.new(); stripe.color = T.GOOD_COLORS[k["good"]]; stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(b, stripe, Vector2.ZERO, Vector2(4, 56))
	var nm := T.label_bold(k["name"], 14); nm.clip_text = true; nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(b, nm, Vector2(14, 6), Vector2(240, 20))
	var t := T.num("%.0f" % k["tech"], 18, T.GOOD if float(k["tech"]) > 101.0 else (T.BAD if float(k["tech"]) < 97.0 else T.INK))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(b, t, Vector2(250, 4), Vector2(50, 24))
	var sub := "%s%s" % [k["method_name"], "" if k["pending"] == 0 else " · retooling (%d)" % k["pending"]]
	var sl := T.label(sub, 12, T.ACCENT if k["pending"] > 0 else T.MUTED); sl.clip_text = true; sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(b, sl, Vector2(14, 30), Vector2(290, 18))
	b.tooltip_text = "%s\nRuns on: %s (%d of %d works)\nTechnology %.0f (1970 standard = 100)" % [k["name"], k["method_name"], k["on"], k["works"], k["tech"]]
	return b


# ---------------- right: the chosen Kombinat ----------------
func _kombinat(v: Dictionary) -> void:
	var x0 := 348.0
	_at(self, T.head(v["name"], 22, T.INK_SOFT), Vector2(x0, 128))
	var cur_name := ""
	for m in v["methods"]: if m["current"]: cur_name = m["name"]
	var info := T.label("%s · %d works · runs on %s · new machines work ×%.1f here" % [T.GOOD_NAMES.get(v["good"], ""), v["works"].size(), cur_name, v["gain_factor"]], 13, T.MUTED)
	T.with_tip(info, "The modernisation effect of this Kombinat: how much a better machine generation lifts its technology.")
	_at(self, info, Vector2(x0, 160), Vector2(700, 18))
	# financing for Western machines
	_at(self, T.label("Western machines paid by:", 13, T.MUTED), Vector2(x0 + 520, 132))
	for i in FIN.size():
		var f: Array = FIN[i]
		var on: bool = financing == f[0]
		var b := Button.new(); b.text = f[1]; b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("normal", T.field(T.GOLD_FILL if on else T.PAPER_DARK, T.GOLD if on else T.PAPER_LINE, 4, 0))
		b.add_theme_font_size_override("font_size", 13)
		b.tooltip_text = {"credit": "Western credit, paid on delivery – adds to the debt", "cash": "Paid at once from the hard-currency reserves",
			"compensation": "The works pays back in goods for some years – no hard currency, fewer goods at home"}[f[0]]
		var fid: String = f[0]
		b.pressed.connect(func(): financing = fid; refresh())
		_at(self, b, Vector2(x0 + 700 + i * 76, 128), Vector2(72, 28))
	# the ladder
	var cw := CARD_W; var gap := 18.0
	for i in v["methods"].size():
		var m: Dictionary = v["methods"][i]
		_at(self, _method_card(v, m), Vector2(x0 + i * (cw + gap), 188), Vector2(cw, 330))
		if i < v["methods"].size() - 1:
			var arrow := T.label("›", 30, T.RIM); arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_at(self, arrow, Vector2(x0 + i * (cw + gap) + cw + 2, 330))
	_works(v, x0)


## One method card: what it is, how good, what switching costs and brings, and the button.
func _method_card(v: Dictionary, m: Dictionary) -> Control:
	var locked: bool = m["locked"] != ""
	var p := PanelContainer.new()
	var border: Color = T.GOLD if m["current"] else (Color("#c9bfae") if locked else T.PAPER_LINE)
	p.add_theme_stylebox_override("panel", T.field(T.GOLD_FILL if m["current"] else (Color("#ece4d4") if locked else T.PAPER_DARK), border, 12, 10))
	if locked: p.modulate = Color(1, 1, 1, 0.75)
	p.tooltip_text = m["text"]
	var c := VBoxContainer.new(); c.add_theme_constant_override("separation", 5); p.add_child(c)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 8); c.add_child(top)
	top.add_child(BuildMenu.medallion(ORIGIN_ICON.get(m["origin"], "machines"), 40))
	var tv := VBoxContainer.new(); tv.add_theme_constant_override("separation", 0); tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(tv)
	var nm := T.label_bold(m["name"], 14); nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nm.custom_minimum_size.x = CARD_W - 76; tv.add_child(nm)
	tv.add_child(T.label(("Western · " if m["western"] else "Domestic · ") + m["era"], 12, T.ACCENT))
	var lvl := HBoxContainer.new(); c.add_child(lvl)
	lvl.add_child(T.label("Technology", 12, T.MUTED))
	var cur_level := 100.0
	for x in v["methods"]: if x["current"]: cur_level = x["level"]
	var d: float = float(m["level"]) - cur_level
	var big := T.num("%.0f" % m["level"], 26, T.GOOD if d > 0.5 else (T.BAD if d < -0.5 else T.INK))
	big.size_flags_horizontal = Control.SIZE_EXPAND_FILL; big.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; lvl.add_child(big)
	var bar := ProtoBar.new("gold", Vector2(0, 10)); bar.value = float(m["level"]) / 180.0; bar.custom_minimum_size = Vector2(0, 10)
	c.add_child(bar)
	if m["current"]:
		_line(c, "Your machines now", T.INK)
		_line(c, "%d of %d works switched" % [m["on"], m["works"]], T.MUTED)
	elif locked:
		_line(c, m["locked"], T.BAD)
		_line(c, "Research will develop them.", T.MUTED)
	else:
		if m.has("gain"):
			var g: float = m["gain"]
			_line(c, ("%s%.2f bn M a year" % ["+" if g >= 0.0 else "−", absf(g)]), T.GOOD if g > 0.005 else T.BAD, true)
		var price := "%.2f bn VM · arrives in %d yr" % [m["cost"], m["years"]] if m["currency"] == "VM" else "%.2f bn M · %d yr retooling" % [m["cost"], m["years"]]
		_line(c, "Switch: " + price, T.INK_SOFT)
		if m.get("payback", -1) > 0: _line(c, "pays back in %d years" % m["payback"], T.MUTED)
	if m["western"]:
		_line(c, "Spare parts %.2f bn VM a year" % m["spare_vm"] if not m["current"] else "Spare parts in hard currency", T.MUTED)
	_line(c, "Upkeep %.2f bn M machines a year" % m["upkeep"], T.MUTED)
	var sp := Control.new(); sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; c.add_child(sp)
	if not m["current"] and not locked:
		var mid: String = m["id"]
		var b := T.action_button("Switch to these", func(): _switch(v["kombinat"], mid, m["name"]), m["available"], 0, 36)
		b.add_theme_font_size_override("font_size", 14); b.focus_mode = Control.FOCUS_NONE
		b.disabled = not m["available"]
		b.tooltip_text = m["reason"] if not m["available"] else _switch_tip(m)
		c.add_child(b)
	return p


func _switch_tip(m: Dictionary) -> String:
	var lines := ["Retool every works of the Kombinat:"]
	for w in m["switch_works"]:
		lines.append("· %s – %.2f bn %s%s" % [w["name"], w["cost"], m["currency"], (" (%s%s)" % [w.get("package_name", ""), ", via KoKo" if w.get("koko", false) else ""]) if w.get("package", "") != "" else ""])
	return "\n".join(lines)


func _line(c: VBoxContainer, text: String, color: Color, bold: bool = false) -> void:
	var l := T.label_bold(text, 13, color) if bold else T.label(text, 12, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x = CARD_W - 24; c.add_child(l)


## The Kombinat's works: machines, technology against their level, retooling, Renew.
func _works(v: Dictionary, x0: float) -> void:
	var y := 532.0
	_at(self, T.label("Works", 16, T.ACCENT), Vector2(x0, y))
	var pend := {}
	for pr in v["pending"]["projects"]: pend[pr["target"]] = "retooling %.0f %%" % (game.project_progress(pr) * 100.0)
	for o in v["pending"]["orders"]: pend[o["factory"]] = "Western machines arrive end of %d" % int(o["arrive_year"])
	var sc := ScrollContainer.new(); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_at(self, sc, Vector2(x0, y + 26), Vector2(SIZE.x - x0 - 16, SIZE.y - y - 38))
	var col := VBoxContainer.new(); col.size_flags_horizontal = Control.SIZE_EXPAND_FILL; col.add_theme_constant_override("separation", 4); sc.add_child(col)
	for w in v["works"]:
		var row := Control.new(); row.custom_minimum_size = Vector2(0, 40); col.add_child(row)
		var bg := Panel.new(); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.add_theme_stylebox_override("panel", T.field(T.PAPER_DARK, T.PAPER_LINE, 0, 0))
		_at(row, bg, Vector2.ZERO, Vector2(SIZE.x - x0 - 30, 40))
		var nm := T.label_bold(w["name"], 14); nm.clip_text = true; nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_at(row, nm, Vector2(10, 3), Vector2(300, 18))
		_at(row, T.label("%s · %.1f bn M" % [w["bezirk_name"], w["output"]], 12, T.MUTED), Vector2(10, 20), Vector2(300, 16))
		_at(row, T.label(w["method_name"] + ("" if w["western"] == 0 else " ✦"), 13, T.INK_SOFT), Vector2(320, 11), Vector2(200, 18))
		var worn: bool = float(w["tech"]) < float(w["level"]) - 3.0
		var bar := ProtoBar.new("red" if worn else "gold", Vector2(150, 20)); bar.font_size = 13
		bar.value = float(w["tech"]) / 180.0; bar.text = "%.0f of %.0f" % [w["tech"], w["level"]]
		bar.tooltip_text = "Technology %.0f – its machines allow %.0f.%s" % [w["tech"], w["level"], "\nWorn: machine upkeep fell short. Renew the machines to get it back." if worn else ""]
		bar.mouse_filter = Control.MOUSE_FILTER_STOP
		_at(row, bar, Vector2(530, 10), Vector2(150, 20))
		if pend.has(w["id"]):
			_at(row, T.label(pend[w["id"]], 13, T.ACCENT), Vector2(700, 11), Vector2(200, 18))
		elif worn:
			var wid: String = w["id"]
			var cost: Dictionary = game.works_cost(wid, "modernise")
			var rb := T.action_button("Renew %.2f" % cost["cost"], func(): _renew(wid, w["name"]), false, 120, 30)
			rb.add_theme_font_size_override("font_size", 13); rb.focus_mode = Control.FOCUS_NONE
			rb.tooltip_text = "Replace the worn machines: technology back to %.0f (%.2f bn M from the fund, 1 year)" % [w["level"], cost["cost"]]
			_at(row, rb, Vector2(700, 5), Vector2(120, 30))


func _switch(kid: String, mid: String, mname: String) -> void:
	var r: Dictionary = game.execute({"type": "set_method", "kombinat": kid, "method": mid, "financing": financing})
	if r["ok"]:
		var what := "%d works, %.2f bn %s" % [r["works"], r["cost"], r["currency"]]
		hud.notify("Retooling to " + mname, what, "good")
	else:
		hud.notify("Not possible", str(r.get("error", "")), "bad")
	hud.refresh()
	refresh()


func _renew(fid: String, wname: String) -> void:
	var r: Dictionary = game.execute({"type": "build", "project": "modernise", "factory": fid})
	if r["ok"]: hud.notify("Renewing machines", wname, "good")
	else: hud.notify("Not possible", str(r.get("error", "")), "bad")
	hud.refresh()
	refresh()


func _at(parent: Control, c: Control, pos: Vector2, sz: Vector2 = Vector2.ZERO) -> Control:
	parent.add_child(c); c.position = pos
	if sz != Vector2.ZERO: c.custom_minimum_size = sz; c.size = sz
	return c
