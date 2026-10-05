extends RefCounted
## Economy screen, page "Five-Year Plan" (core/systems/plan_system.gd).
##   Before a party congress: the draft – growth (modest / as planned / bold) and up to two public promises,
##   each level with what it means today, the congress's reaction, reward and penalty; "Proclaim the plan".
##   The running plan: its promises with progress bars (on track / behind).
##   Past plans: verdict stamps, every promise kept or broken, backing won or lost.
## The proclamation is the `proclaim_plan` command.

const T := preload("res://ui/game/game_theme.gd")
const ICON := {"growth": "growth", "housing": "housing", "living": "population", "tech": "modernisation", "debt": "debt", "mood": "satisfaction"}

var scr                    # the Economy screen
var sel_growth := 1
var sel := {}              # promise id -> level
var msg := ""


func _init(screen) -> void:
	scr = screen


func build(c: Control) -> void:
	var v: Dictionary = scr.game.plan_view()
	if msg != "":
		c.add_child(T.label_bold(msg, 15, T.BAD)); msg = ""
	if not v["draft"].is_empty(): _draft(c, v)
	var running := {}
	for p in v["plans"]:
		if p["start"] <= v["year"] and v["year"] <= p["end"] and p["status"] != "draft": running = p
	if not running.is_empty(): _running(c, v, running)
	elif v["draft"].is_empty():
		var nxt := {}
		for p in v["plans"]:
			if p["status"] == "ahead" and nxt.is_empty(): nxt = p
		var txt := "The first plan of your own is proclaimed at the IX Party Congress in 1976. Until then the plan path grows %.1f %% a year." % (float(v["growth"]) * 100.0)
		if not nxt.is_empty() and v["year"] > 1976: txt = "The next plan is proclaimed at the %s in %d." % [nxt["congress"], nxt["start"]]
		c.add_child(T.rich("[color=#%s]%s[/color]" % [T.hex(T.MUTED), txt], 15))
	var past := []
	for p in v["plans"]:
		if p["status"] in ["judged", "default"] and not (p["start"] <= v["year"] and v["year"] <= p["end"]): past.append(p)
	if past.size() > 0:
		scr.section(c, "Past plans")
		for p in past: _verdict(c, p)


func _card(parent: Control, stripe: Color) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", T.field(T.PAPER_DARK, T.PAPER_LINE, 14, 10)); parent.add_child(p)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 12); p.add_child(h)
	var r := ColorRect.new(); r.color = stripe; r.custom_minimum_size.x = 4; h.add_child(r)
	var b := VBoxContainer.new(); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.add_theme_constant_override("separation", 6); h.add_child(b)
	return b


func _level_buttons(parent: Control, id: String, texts: Array, current: int, allow_none: bool) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8); parent.add_child(h)
	var names: Array = scr.game.reg.plans["params"]["levels"]
	if allow_none:
		var nb := _choice("No promise", "", current < 0, func(): sel.erase(id); scr.refresh())
		h.add_child(nb)
	for k in 3:
		var b := _choice(names[k], texts[k], current == k, _pick.bind(id, k))
		h.add_child(b)


func _choice(title: String, sub: String, on: bool, cb: Callable) -> Button:
	var b := Button.new(); b.toggle_mode = true; b.focus_mode = Control.FOCUS_NONE
	b.set_pressed_no_signal(on); b.custom_minimum_size = Vector2(190 if sub != "" else 120, 50)
	b.text = title if sub == "" else "%s\n%s" % [title, sub]
	b.add_theme_font_size_override("font_size", 13)
	if on:
		var sb := T.field(T.GOLD_FILL, T.GOLD, 8, 4); b.add_theme_stylebox_override("normal", sb); b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_stylebox_override("hover", sb)
	b.pressed.connect(cb)
	return b


func _pick(id: String, k: int) -> void:
	if id == "growth": sel_growth = k
	else:
		var others := 0
		for x in sel: if x != id: others += 1
		if others >= int(scr.game.reg.plans["params"]["max_promises"]):
			msg = "At most %d promises – take one back first." % int(scr.game.reg.plans["params"]["max_promises"])
		else: sel[id] = k
	scr.refresh()


func _draft(c: Control, v: Dictionary) -> void:
	var d: Dictionary = v["draft"]
	var par: Dictionary = v["params"]
	scr.section(c, "%s – %s" % [d["congress"], d["name"]])
	var days: int = int(v["days_to_congress"])
	c.add_child(T.rich("[color=#%s]The congress meets in [b]%d days[/b]. Proclaim the plan before then – or the Planning Commission's draft is adopted: %.1f %% growth, no promises.[/color]" % [T.hex(T.MUTED), days, float(scr.game.reg.params["plan_g"]) * 100.0], 15))
	var gc := _card(c, T.BAND)
	var gt: Dictionary = v["targets"][0]
	gc.add_child(T.label_bold("Growth target (sets the plan path)", 16, T.ACCENT))
	gc.add_child(T.rich("[color=#%s]%s[/color]" % [T.hex(T.MUTED), gt["text"]], 13))
	_level_buttons(gc, "growth", v["level_texts"]["growth"], sel_growth, false)
	c.add_child(T.label_bold("Public promises – up to %d (%d chosen)" % [int(par["max_promises"]), sel.size()], 15, T.INK))
	var grid := GridContainer.new(); grid.columns = 2; grid.add_theme_constant_override("h_separation", 12); grid.add_theme_constant_override("v_separation", 12); c.add_child(grid)
	for t in v["targets"]:
		if t.get("mandatory", false): continue
		var tc := _card(grid, T.GOLD if sel.has(t["id"]) else T.PAPER_LINE)
		tc.get_parent().get_parent().custom_minimum_size.x = 640
		var hh := HBoxContainer.new(); hh.add_theme_constant_override("separation", 10); tc.add_child(hh)
		hh.add_child(T.icon(ICON.get(t["id"], "plan_disc"), 28))
		hh.add_child(T.label_bold(t["name"], 15, T.INK))
		tc.add_child(T.rich("[color=#%s]%s[/color]" % [T.hex(T.MUTED), t["text"]], 12))
		_level_buttons(tc, t["id"], v["level_texts"][t["id"]], int(sel.get(t["id"], -1)), true)
	# the congress's reaction
	var pb := float(par["proclaim_pb"][sel_growth]); var ex := 0.0
	for k in sel:
		pb += float(par["proclaim_pb"][sel[k]])
		if k in ["housing", "living", "mood"]: ex += float(par["expectations"][sel[k]])
	var sm := HBoxContainer.new(); sm.add_theme_constant_override("separation", 18); c.add_child(sm)
	sm.add_child(T.label_bold("Congress reaction: backing %+.0f" % pb, 15, T.GOOD if pb > 0 else (T.BAD if pb < 0 else T.MUTED)))
	if ex > 0: sm.add_child(T.label_bold("expectations +%.0f" % ex, 15, T.WARN))
	sm.add_child(T.label("Kept: backing +%s · broken: %s (modest / as planned / bold)" % ["/".join(par["met_pb"].map(func(x): return str(int(x)))),
		"/".join(par["missed_pb"].map(func(x): return str(int(x))))], 13, T.MUTED))
	var b := T.action_button("Proclaim the plan", _proclaim, true, 260, 46)
	var bh := HBoxContainer.new(); c.add_child(bh); bh.add_child(b)


func _proclaim() -> void:
	var targets := {"growth": sel_growth}
	for k in sel: targets[k] = sel[k]
	var r: Dictionary = scr.game.execute({"type": "proclaim_plan", "targets": targets})
	if not r["ok"]: msg = r["error"]
	sel = {}; sel_growth = 1
	scr.refresh()


func _running(c: Control, v: Dictionary, p: Dictionary) -> void:
	scr.section(c, "%s – year %d of 5" % [p["name"], clampi(int(v["year"]) - int(p["start"]) + 1, 1, 5)])
	var head := HBoxContainer.new(); head.add_theme_constant_override("separation", 12); c.add_child(head)
	head.add_child(_stamp("DRAFT ADOPTED" if p["status"] == "default" else "PROCLAIMED", T.MUTED if p["status"] == "default" else T.BAND))
	head.add_child(T.label("Plan path: +%.1f %% a year · %s" % [float(v["growth"]) * 100.0, p["congress"]], 14, T.INK_SOFT))
	if p["rows"].is_empty():
		c.add_child(T.label("No public promises in this plan.", 14, T.MUTED)); return
	var names: Array = scr.game.reg.plans["params"]["levels"]
	for r in p["rows"]:
		var cd := _card(c, T.BAND)
		var hh := HBoxContainer.new(); hh.add_theme_constant_override("separation", 10); cd.add_child(hh)
		hh.add_child(T.icon(ICON.get(r["id"], "plan_disc"), 26))
		var nm := T.label_bold(r["name"], 15, T.INK); nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hh.add_child(nm)
		hh.add_child(T.label(names[int(r["level"])], 13, T.MUTED))
		var res: Dictionary = r["result"]
		if res.is_empty():
			cd.add_child(T.label("Progress shows after the first plan year.", 13, T.FADED)); continue
		var ok: bool = res["met"]
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); cd.add_child(row)
		var debt: bool = r["id"] == "debt"
		var frac := clampf(float(res["value"]) / maxf(float(res["target"]), 0.001), 0.0, 1.0) if not debt else (1.0 if ok else 0.5)
		var bar := T.bar(frac * 100.0, 100.0, T.GOOD if ok else T.BAD, 380); bar.custom_minimum_size.y = 12; row.add_child(bar)
		row.add_child(T.label_bold((str(res["fmt"]) % float(res["value"])) + " / " + (str(res["fmt"]) % float(res["target"])), 14, T.INK))
		row.add_child(T.label_bold("on track" if ok else "behind", 14, T.GOOD if ok else T.BAD))


func _verdict(c: Control, p: Dictionary) -> void:
	var cd := _card(c, T.GOOD if p["status"] == "judged" and _kept(p) == p["rows"].size() else (T.BAD if p["status"] == "judged" else T.PAPER_LINE))
	var hh := HBoxContainer.new(); hh.add_theme_constant_override("separation", 12); cd.add_child(hh)
	var nm := T.label_bold("%s (%s)" % [p["name"], p["congress"]], 15, T.INK); nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hh.add_child(nm)
	if p["status"] == "default":
		hh.add_child(_stamp("NO PROMISES", T.MUTED)); return
	var kept := _kept(p)
	hh.add_child(_stamp("FULFILLED" if kept == p["rows"].size() else "%d OF %d KEPT" % [kept, p["rows"].size()], T.GOOD if kept == p["rows"].size() else T.BAD))
	hh.add_child(T.label_bold("backing %+.0f" % float(p["pb"]), 14, T.GOOD if float(p["pb"]) >= 0 else T.BAD))
	for r in p["rows"]:
		var res: Dictionary = r["result"]
		if res.is_empty(): continue
		cd.add_child(T.label("%s: %s – %s of %s" % ["Kept" if res["met"] else "Broken", r["name"], str(res["fmt"]) % float(res["value"]), str(res["fmt"]) % float(res["target"])],
			13, T.GOOD if res["met"] else T.BAD))


func _kept(p: Dictionary) -> int:
	var n := 0
	for r in p["rows"]:
		if not r["result"].is_empty() and r["result"]["met"]: n += 1
	return n


func _stamp(text: String, col: Color) -> Label:
	var l := T.head(text, 15, col)
	l.add_theme_stylebox_override("normal", T.field(Color(col, 0.06), col, 10, 2))
	return l
