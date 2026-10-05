extends Panel
## Build panel (BUILD button, lower left). Narrow, so the map stays free: building happens on the map.
##   Fund bar – the construction fund against what the projects under way need this year
##   Tabs     – New works (one per Kombinat) · Bezirk projects · Upgrades (expand, renew machines, overhaul, Update machines ›) ·
##              Under way (the queue: progress, First, Cancel)
##   Cards    – every building with its cost and build time, and what it brings at its best place
##              (bn M national income a year and the payback, or mood and flats). Picking a card starts
##              placing it on the map (hud.begin_placement): the map shows what it brings in every Bezirk
##              (or at every works) and a click builds there. The picked card unfolds: what it does, inputs.
## Reads game.build_catalogue / build_sites / build_targets / build_estimate / construction_view.

signal closed
signal picked(entry: Dictionary)          # {} = nothing picked any more

const T := preload("res://ui/game/game_theme.gd")
const PaperBox := preload("res://ui/game/proto/paper_box.gd")
const ProtoBar := preload("res://ui/game/proto/proto_bar.gd")
const SIZE := Vector2(450, 772)
const POS := Vector2(118, 96)
const TABS := [["works", "New works", "Found a new works of a Kombinat"],
	["bezirk", "Bezirk", "Housing, railways, shops, filters, power stations, mining fields"],
	["upgrade", "Upgrades", "Expand, renew or overhaul a works – or update a Kombinat's machines"],
	["underway", "Under way", "Everything being built, in the order the fund pays it"]]
const GOOD_ORDER := ["MACH", "CONS", "RAW", "ARMS"]
# The figure that decides where a building goes: [field, best = highest?]
const METRIC := {"new_works": ["logistics", true], "infrastructure": ["logistics", false], "power": ["logistics", false],
	"housing": ["satisfaction", false], "supply": ["satisfaction", false], "environment": ["pollution", true],
	"mine": ["deposit", true], "expand": ["tech", true], "overhaul": ["wear", true]}

var hud
var game
var group := "works"
var picked_key := ""
var list_scroll: ScrollContainer
var keep_scroll := 0
var est_cache := {}          # catalogue key -> estimate at the best place
var cache_sig := ""


func _init() -> void:
	add_theme_stylebox_override("panel", PaperBox.new(0))
	mouse_filter = Control.MOUSE_FILTER_STOP


func setup(h, key: String = "") -> void:
	hud = h; game = h.game
	position = POS; size = SIZE; custom_minimum_size = SIZE
	if key != "": select(key)
	refresh()


## Opens a tab ("underway") or picks a building by its key ("housing", "new_works:ELECTRONICS", "expand" …).
func select(key: String) -> void:
	if key == "underway":
		group = "underway"; unpick()
	var cat: Dictionary = game.build_catalogue()
	for g in cat:
		for e in cat[g]:
			if e["key"] == key:
				group = g; pick(e)
				return
	if is_inside_tree(): refresh()


func pick(e: Dictionary) -> void:
	picked_key = e["key"]
	picked.emit(e)
	refresh()


func unpick() -> void:
	if picked_key == "": return
	picked_key = ""
	picked.emit({})
	refresh()


func picked_entry() -> Dictionary:
	for e in game.build_catalogue().get(group, []):
		if e["key"] == picked_key: return e
	return {}


func refresh() -> void:
	if is_instance_valid(list_scroll): keep_scroll = list_scroll.scroll_vertical
	for c in get_children(): c.queue_free()
	var band := T.title_band("Build")
	band.get_child(0).add_child(T.close_button(func(): closed.emit()))
	_at(self, band, Vector2(8, 8), Vector2(SIZE.x - 16, 44))
	var projects: Array = game.construction_view()
	_fund_bar(projects)
	_tabs(projects)
	list_scroll = _scroll(Rect2(12, 178, SIZE.x - 24, SIZE.y - 190))
	var v: VBoxContainer = list_scroll.get_child(0)
	if group == "underway": _under_way(v, projects)
	else: _catalogue(v, game.build_catalogue()[group])
	if is_inside_tree(): _restore_scroll.call_deferred(keep_scroll)


func _restore_scroll(value: int) -> void:
	await get_tree().process_frame
	if is_instance_valid(list_scroll): list_scroll.scroll_vertical = value


# ---------------- fund ----------------
func _fund_bar(projects: Array) -> void:
	var fund: float = float(game.state["budget"]["construction"]) * float(game.macro()["NI"])
	var need := 0.0
	for pr in projects: need += float(pr["annual_need"])
	var free := fund - need
	_at(self, T.label("Construction fund", 12, T.ACCENT), Vector2(16, 58))
	_at(self, T.num("%.1f bn M a year" % fund, 19), Vector2(16, 72))
	var bar := ProtoBar.new("red" if free < 0.0 else "gold", Vector2(250, 22)); bar.font_size = 13
	bar.value = need / maxf(fund, 0.01); bar.text = "projects take %.1f" % need
	bar.tooltip_text = "The fund pays the projects in queue order, each at most cost ÷ years a year.\nThe bar shows how much of this year's fund they take.\nChange the fund in Economy → Construction."
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_at(self, bar, Vector2(184, 62), Vector2(250, 22))
	var msg := "%.1f bn M short – projects run late" % -free if free < 0.0 else ("fully used – new projects wait" if free < 0.05 else "%.1f bn M free for new projects" % free)
	var ml := T.label(msg, 13, T.BAD if free < 0.0 else (T.WARN if free < 0.05 else T.GOOD))
	ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_at(self, ml, Vector2(184, 88), Vector2(250, 18))


func _tabs(projects: Array) -> void:
	var late := 0
	for pr in projects:
		if float(pr["years_left"]) < 0.0 or float(pr["overrun"]) > 0.005: late += 1
	var tw := (SIZE.x - 24.0 - 3 * 4.0) / TABS.size()
	for i in TABS.size():
		var t: Array = TABS[i]
		var on: bool = group == t[0]
		var b := Button.new(); b.focus_mode = Control.FOCUS_NONE; b.tooltip_text = t[2]
		b.text = t[1] + (" (%d)" % projects.size() if t[0] == "underway" else "")
		b.add_theme_stylebox_override("normal", T.field(T.GOLD_FILL if on else T.PAPER_DARK, T.GOLD if on else T.PAPER_LINE, 4, 0))
		b.add_theme_stylebox_override("hover", T.field(T.GOLD_FILL if on else Color("#fbf1dc"), T.GOLD, 4, 0))
		b.add_theme_font_override("font", T.font("bold" if on else "body")); b.add_theme_font_size_override("font_size", 14)
		var col: Color = T.BAD if t[0] == "underway" and late > 0 else (T.INK if on else T.FADED)
		b.add_theme_color_override("font_color", col); b.add_theme_color_override("font_hover_color", T.INK)
		var gid: String = t[0]
		b.pressed.connect(func():
			if group == gid: return
			group = gid; keep_scroll = 0; picked_key = ""; picked.emit({}); refresh())
		_at(self, b, Vector2(12 + i * (tw + 4.0), 128), Vector2(tw, 40))
	var hint := "Pick a building – then click on the map where it should go." if group != "underway" else "The fund pays from the top."
	_at(self, T.label(hint, 12, T.MUTED), Vector2(16, 108), Vector2(SIZE.x - 32, 16))


# ---------------- cards ----------------
func _catalogue(v: VBoxContainer, items: Array) -> void:
	if group != "works":
		for e in items: v.add_child(_card(e))
		if group == "upgrade": v.add_child(_machines_card())
		return
	for good in GOOD_ORDER:
		var first := true
		for e in items:
			if e["good"] != good: continue
			if first:
				var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6); v.add_child(h)
				var sw := ColorRect.new(); sw.color = T.GOOD_COLORS[good]; sw.custom_minimum_size = Vector2(10, 10)
				sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(sw)
				h.add_child(T.head(T.GOOD_NAMES[good], 13, T.MUTED)); first = false
			v.add_child(_card(e))


## A card: icon, name, cost · time, and what it brings at its best place. The picked card unfolds.
func _card(e: Dictionary) -> Control:
	var on: bool = e["key"] == picked_key
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", T.field(T.GOLD_FILL if on else T.PAPER_DARK, T.GOLD if on else T.PAPER_LINE, 0, 0))
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 6); p.add_child(v)
	var b := Button.new(); b.flat = true; b.focus_mode = Control.FOCUS_NONE; b.custom_minimum_size = Vector2(0, 66)
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]: b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.tooltip_text = "Click again to stop placing" if on else "Place it on the map"
	b.pressed.connect(_toggle.bind(e))
	v.add_child(b)
	if e.get("good") != null:
		var stripe := ColorRect.new(); stripe.color = T.GOOD_COLORS[e["good"]]; stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_at(b, stripe, Vector2.ZERO, Vector2(4, 66))
	_at(b, entry_icon(e, 42), Vector2(12, 12), Vector2(42, 42))
	var w := SIZE.x - 100
	var nm := T.label_bold(e["name"], 15); nm.clip_text = true; nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(b, nm, Vector2(64, 5), Vector2(w, 20))
	var cost := T.label(_price(e), 13, T.MUTED); cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost.clip_text = true; cost.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_at(b, cost, Vector2(64, 25), Vector2(w, 18))
	var est := _best_estimate(e)
	var y := yield_text(e, est)
	var gl := T.label_bold(y[0], 13, [T.BAD, T.MUTED, T.GOOD][y[1] + 1]); gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gl.clip_text = true; gl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_at(b, gl, Vector2(64, 44), Vector2(w, 18))
	if est.has("where"): b.tooltip_text += "\n%s: %s – %s" % ["Best of the big works" if est.get("up_to", false) else "Best place by " + _metric_name(e), est["where"], y[0]]
	if on: _unfold(v, e)
	return p


## Upgrades: new machines are changed per Kombinat in the Update machines menu.
func _machines_card() -> Control:
	var b := Button.new(); b.focus_mode = Control.FOCUS_NONE; b.custom_minimum_size = Vector2(0, 66)
	b.add_theme_stylebox_override("normal", T.field(T.PAPER_DARK, T.PAPER_LINE, 0, 0))
	b.add_theme_stylebox_override("hover", T.field(Color("#fbf1dc"), T.GOLD, 0, 0))
	b.tooltip_text = "Better machines for a whole Kombinat: domestic or Western production methods"
	b.pressed.connect(func(): hud.open_machines())
	_at(b, medallion("machines", 42), Vector2(12, 12), Vector2(42, 42))
	_at(b, T.label_bold("Update machines ›", 15), Vector2(64, 8), Vector2(SIZE.x - 100, 20))
	var l := T.label("New production methods per Kombinat – domestic or Western machines", 13, T.MUTED); l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(b, l, Vector2(64, 30), Vector2(SIZE.x - 100, 18))
	return b


func _metric_name(e: Dictionary) -> String:
	return {"logistics": "transport", "satisfaction": "mood", "pollution": "pollution", "deposit": "deposit",
		"tech": "technology", "wear": "wear"}.get(METRIC.get(e["project"], [""])[0], "")


func _toggle(e: Dictionary) -> void:
	if e["key"] == picked_key: unpick()
	else: pick(e)


## The picked card: what it does, missing inputs, where to click.
func _unfold(v: VBoxContainer, e: Dictionary) -> void:
	var m := MarginContainer.new()
	for side in ["left", "right", "bottom"]: m.add_theme_constant_override("margin_" + side, 12)
	v.add_child(m)
	var inner := VBoxContainer.new(); inner.add_theme_constant_override("separation", 4); m.add_child(inner)
	_wrap(inner, e.get("text", ""), 13, T.INK_SOFT)
	for line in effect_lines(e): _effect(inner, line[0], line[1])
	if e["project"] == "new_works":
		for wn in _input_warnings(e): _effect(inner, wn, -1)
	var where := "Click a works on the map" if e.get("per_works", false) else "Click a Bezirk on the map"
	_wrap(inner, where + " – the darker the green, the more it brings. Esc stops placing.", 12, T.ACCENT)


func _price(e: Dictionary) -> String:
	var yrs := "%d year%s" % [int(e["years"]), "" if int(e["years"]) == 1 else "s"]
	if e.get("per_works", false): return "from %.2f bn M · %s · price depends on the works" % [e["min_cost"], yrs]
	return "%.1f bn M · %s · %.2f a year from the fund" % [e["cost"], yrs, e["annual"]]


## Estimate at the best place by the deciding figure (cached until the year or the projects change).
func _best_estimate(e: Dictionary) -> Dictionary:
	var sig := "%d:%d" % [game.year(), game.state["projects"].size()]
	if sig != cache_sig: est_cache.clear(); cache_sig = sig
	if est_cache.has(e["key"]): return est_cache[e["key"]]
	var mt: Array = METRIC.get(e["project"], ["name", false])
	var by_works: bool = e.get("per_works", false)
	var rows: Array = game.build_targets(e["project"]) if by_works else game.build_sites(e["project"], e.get("kombinat", ""))
	rows = rows.filter(func(r): return r["available"])
	var est := {}
	if by_works:      # upgrades: the best of the six biggest works ("up to")
		rows.sort_custom(func(a, b): return float(a["capacity"]) > float(b["capacity"]))
		for r in rows.slice(0, 6):
			var x: Dictionary = game.build_estimate({"project": e["project"], "factory": r["id"]})
			if est.is_empty() or float(x.get("gain", 0.0)) > float(est.get("gain", 0.0)):
				est = x; est["where"] = r["name"]; est["up_to"] = true
	elif not rows.is_empty():
		rows.sort_custom(func(a, b): return _better(a, b, mt))
		est = game.build_estimate({"project": e["project"], "kombinat": e.get("kombinat", ""), "bezirk": rows[0]["bezirk"]})
		est["where"] = rows[0]["name"]
	est_cache[e["key"]] = est
	return est


static func _value(r: Dictionary, f: String):
	return (1 if r.get(f, "") != "" else 0) if f == "deposit" else r.get(f, 0)


static func _better(a: Dictionary, b: Dictionary, mt: Array) -> bool:
	var x = _value(a, mt[0]); var y = _value(b, mt[0])
	return x > y if mt[1] else x < y


## The indicator: [text, +1 good / 0 neutral / -1 bad] – national income a year and the payback,
## or what a building for the people brings. Used on the cards, the map labels and the map banner.
static func yield_text(e: Dictionary, est: Dictionary, short: bool = false) -> Array:
	if est.is_empty(): return ["nowhere possible right now", -1]
	if est.get("gain", 0.0) > 0.005:
		var g := ("+%.2f/yr" if short else "+%.2f bn M a year") % est["gain"]
		if est.get("up_to", false) and not short: g = "up to " + g
		var pb: int = est["payback"]
		if float(est["cost"]) <= 0.0: return [g + (" · free" if short else " · free from the stockpile"), 1]
		if pb < 0: return [g + (" · no payback" if short else " · does not pay back in 15 years"), 0]
		return [g + (" · %d yrs" % pb if short else " · pays back in %d years" % pb), 1]
	var parts := []
	if est.get("mood", 0.0) > 0.05: parts.append("mood +%.0f" % est["mood"])
	if est.get("flats", 0.0) > 0.5: parts.append("%.0fk flats" % est["flats"])
	var fx: Dictionary = e.get("effect", {})
	if fx.has("supply") and not short: parts.append("fuller shops")
	if fx.has("reserves"): parts.append("extraction +%.0f %%" % (float(fx.get("capacity", 0.0)) * 100.0))
	if fx.has("pollution") and float(fx["pollution"]) < 0.0: parts.append("pollution %.0f" % fx["pollution"])
	if parts.is_empty(): return ["little effect here", 0]
	return [" · ".join(parts), 1]


## Readable effect lines: [[text, +1 good / -1 bad / 0 neutral], …].
func effect_lines(e: Dictionary) -> Array:
	match e["project"]:
		"new_works":
			return [["+%.1f bn M output a year for the Kombinat" % e["capacity"], 1],
				["Modern plant: technology %.0f, little wear" % e["tech"], 1],
				["Needs %.0fk workers from farms, crafts and services nearby" % e["workers"], 0]]
	var out := []
	var fx: Dictionary = e.get("effect", {})
	for k in fx:
		var x: float = fx[k]
		match k:
			"logistics": out.append(["Better transport in the Bezirk (%s) – its works grow faster" % T.signed(x, 0), 1])
			"mood": out.append(["Mood in the Bezirk %s" % T.signed(x, 0), 1])
			"supply": out.append(["Fuller shops nationwide", 1])
			"pollution": out.append(["Pollution in the Bezirk %s" % T.signed(x, 0), 1 if x < 0.0 else -1])
			"growth": out.append(["Works in the Bezirk grow %s %% a year faster" % T.signed(x * 100.0), 1])
			"reserves": out.append(["Reserves of the deposit %s %%" % T.signed(x * 100.0, 0), 1])
			"capacity": out.append([("Extraction %s %%" if e["project"] == "mine" else "Output %s %%") % T.signed(x * 100.0, 0), 1])
			"wear": out.append(["Wear %s" % T.signed(x, 0), 1 if x < 0.0 else -1])
			"flats_per_bn": out.append(["New flats against the housing shortage", 1])
	return out


## Inputs of a new works' Kombinat that ran short last year.
func _input_warnings(e: Dictionary) -> Array:
	var out := []
	var k: Dictionary = game.reg.kombinat(e["kombinat"])
	var bal := {}
	for r in game.resource_view()["resources"]: bal[r["id"]] = r["balance"]
	for res in k.get("inputs", {}):
		var b: Dictionary = bal.get(res, {})
		var demand := float(b.get("demand", 0.0)); var short := float(b.get("shortage", 0.0))
		if demand > 0.0 and short > 1e-6:
			out.append("%s ran %.0f %% short last year – buy it in Trade, or the new works lacks it too" % [game.reg.resource(res).get("name", res), short / demand * 100.0])
	return out


# ---------------- Under way ----------------
func _under_way(v: VBoxContainer, projects: Array) -> void:
	v.add_theme_constant_override("separation", 6)
	if projects.is_empty():
		_wrap(v, "Nothing is being built. Pick a building in one of the other tabs.", 14, T.INK_SOFT); return
	var icons := {}
	for g in game.build_catalogue().values():
		for e in g: icons[e["project"]] = e
	for i in projects.size():
		var pr: Dictionary = projects[i]
		var left: float = pr["years_left"]
		var late: bool = left < 0.0 or float(pr["overrun"]) > 0.005
		var row := Control.new(); row.custom_minimum_size = Vector2(0, 84); v.add_child(row)
		var bg := Panel.new(); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.add_theme_stylebox_override("panel", T.field(T.PAPER_DARK, T.BAD if late else T.PAPER_LINE, 0, 0))
		_at(row, bg, Vector2.ZERO, Vector2(SIZE.x - 36, 84))
		var machines: bool = pr["type"] in ["retool", "modernise", "install"]
		_at(row, entry_icon(icons.get(pr["type"], {"icon": "machines" if machines else "build"}), 36), Vector2(10, 10), Vector2(36, 36))
		var title: String = "New machines" if pr["kind"] == "install" else pr["name"]
		var where: String = pr["bezirk_name"] if pr["kind"] in ["bezirk", "new_works"] else "%s · %s" % [pr["target_name"], pr["bezirk_name"]]
		var nm := T.label_bold("%d. %s" % [i + 1, title], 14); nm.clip_text = true; nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_at(row, nm, Vector2(54, 6), Vector2(SIZE.x - 100, 20))
		var wl := T.label(where, 12, T.MUTED); wl.clip_text = true
		_at(row, wl, Vector2(54, 26), Vector2(SIZE.x - 100, 18))
		var bar := ProtoBar.new("red" if late else "gold", Vector2(170, 20)); bar.value = pr["progress"]; bar.font_size = 13
		bar.text = "%.0f %% · %s" % [float(pr["progress"]) * 100.0, "stalled" if left < 0.0 else ("this year" if left <= 1.0 else "%.0f yrs" % ceilf(left))]
		bar.tooltip_text = "free – machines from the stockpile" if pr["kind"] == "install" else "%.2f of %.2f bn M paid%s" % [pr["paid"], pr["cost"], "" if float(pr["overrun"]) < 0.005 else " – %.2f dearer because it ran late" % pr["overrun"]]
		bar.mouse_filter = Control.MOUSE_FILTER_STOP
		_at(row, bar, Vector2(54, 52), Vector2(170, 20))
		var pid: int = int(pr["id"])
		if i > 0 and pr["kind"] != "install":
			var fb := T.action_button("First", func(): _queue({"type": "prioritise_project", "id": pid}, "Moved to the front", title), false, 70, 30)
			fb.add_theme_font_size_override("font_size", 13); fb.focus_mode = Control.FOCUS_NONE; fb.tooltip_text = "Pay this project first"
			_at(row, fb, Vector2(236, 47), Vector2(70, 30))
		var cb := T.action_button("Cancel", func(): _queue({"type": "cancel_project", "id": pid}, "Project cancelled", "%.2f bn M are lost" % pr["paid"]), false, 84, 30)
		cb.add_theme_font_size_override("font_size", 13); cb.focus_mode = Control.FOCUS_NONE; cb.tooltip_text = "Stop it – money already spent is lost"
		_at(row, cb, Vector2(312, 47), Vector2(84, 30))


func _queue(cmd: Dictionary, title: String, text: String) -> void:
	if game.execute(cmd)["ok"]: hud.notify(title, text, "good")
	hud.refresh()
	refresh()


# ---------------- building blocks ----------------
func _at(parent: Control, c: Control, pos: Vector2, sz: Vector2 = Vector2.ZERO) -> Control:
	parent.add_child(c); c.position = pos
	if sz != Vector2.ZERO: c.custom_minimum_size = sz; c.size = sz
	return c


func _scroll(r: Rect2) -> ScrollContainer:
	var sc := ScrollContainer.new(); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_at(self, sc, r.position, r.size)
	var v := VBoxContainer.new(); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4); sc.add_child(v)
	return sc


func _effect(v: VBoxContainer, text: String, kind: int) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6); v.add_child(h)
	var mark := T.label_bold(["▼", "•", "▲"][kind + 1], 12, [T.BAD, T.MUTED, T.GOOD][kind + 1])
	mark.custom_minimum_size = Vector2(12, 0); h.add_child(mark)
	var l := T.label(text, 13, T.INK_SOFT); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(l)


func _wrap(v: VBoxContainer, text: String, fs: int, color: Color) -> void:
	if text == "": return
	var l := T.label(text, fs, color); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; v.add_child(l)


## Icon of a building: the good's badge for a new works, else the project symbol on a paper medallion.
static func entry_icon(e: Dictionary, d: float) -> Control:
	if e.get("project", "") == "new_works": return T.icon(T.GOOD_ICONS[e["good"]], int(d))
	return medallion(e.get("icon", "build"), d)


static func medallion(name: String, d: float) -> Control:
	var c := Control.new(); c.custom_minimum_size = Vector2(d, d); c.size = Vector2(d, d)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = T.ui_tex(name)
	c.draw.connect(func():
		var m := Vector2(d, d) * 0.5
		c.draw_circle(m, d * 0.5, T.PAPER_DARK)
		c.draw_arc(m, d * 0.5 - 1.0, 0, TAU, 48, T.RIM, 2.0, true)
		c.draw_arc(m, d * 0.5 - 4.0, 0, TAU, 48, Color(T.GOLD, 0.55), 1.0, true)
		if tex != null:
			var s := d * 0.64
			c.draw_texture_rect(tex, Rect2(m - Vector2(s, s) * 0.5, Vector2(s, s)), false))
	return c
