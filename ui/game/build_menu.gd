extends Panel
## Build menu (BUILD button, lower left) – the one place to build. Choose WHAT, then WHERE.
##   Fund bar – the construction fund against what the projects under way need this year
##   Tabs     – New works (one per Kombinat) · Bezirk projects · Upgrades (expand, modernise, overhaul) ·
##              Under way (the queue: progress, First, Cancel)
##   Left     – the buildings of the tab
##   Middle   – the chosen building: cost, what it does; a new works also its Kombinat and missing inputs
##   Right    – where it can go: every Bezirk (or works) with the one figure that matters for it, best first,
##              unavailable ones greyed with the reason. "Choose on map" builds with a click on the map.
## Reads game.build_catalogue / build_sites / build_targets / construction_view; builds through game.execute.

signal closed

const T := preload("res://ui/game/game_theme.gd")
const PaperBox := preload("res://ui/game/proto/paper_box.gd")
const ProtoBar := preload("res://ui/game/proto/proto_bar.gd")
const SIZE := Vector2(1240, 772)
const POS := Vector2(118, 96)
const TOP := 186.0                       # content starts below fund bar and tabs
const COL_LIST := Rect2(16, TOP, 300, SIZE.y - TOP - 16)
const COL_DETAIL := Rect2(328, TOP, 404, SIZE.y - TOP - 16)
const COL_WHERE := Rect2(744, TOP, 480, SIZE.y - TOP - 16)
const ROW_H := 52.0
const TABS := [["works", "New works", "Found a new works of a Kombinat"],
	["bezirk", "Bezirk projects", "Housing, railways, shops, filters, power stations, mining fields"],
	["upgrade", "Upgrades", "Expand, modernise or overhaul a works you already have"],
	["underway", "Under way", "Everything being built, in the order the fund pays it"]]
const GOOD_ORDER := ["MACH", "CONS", "RAW", "ARMS"]
# The one figure that decides where a building goes: [field, best = highest?, column, bar kind, full bar at]
const METRIC := {"new_works": ["logistics", true, "Transport", "green", 100.0],
	"infrastructure": ["logistics", false, "Transport", "green", 100.0], "power": ["logistics", false, "Transport", "green", 100.0],
	"housing": ["satisfaction", false, "Mood", "gold", 100.0], "supply": ["satisfaction", false, "Mood", "gold", 100.0],
	"environment": ["pollution", true, "Pollution", "red", 100.0], "mine": ["deposit", true, "Deposit", "", 0.0],
	"expand": ["tech", true, "Technology", "gold", 200.0], "modernise": ["tech", false, "Technology", "gold", 200.0],
	"overhaul": ["wear", true, "Wear", "red", 100.0]}
const WHY := {"logistics": "Transport: how well rail and road serve the Bezirk (100 = good).",
	"satisfaction": "Mood of the people in the Bezirk (below 35: unrest).", "pollution": "Pollution in the Bezirk – hurts the mood.",
	"tech": "Technology of the works (100 = 1970 average).", "wear": "Wear of the plant – worn plants produce less and break down.",
	"deposit": "The Bezirk's deposit and how long it lasts."}

var hud
var game
var group := "works"
var sel := {}                 # selected catalogue key per tab
var sel_bezirk := ""          # Bezirk picked on the map: its row (or its works) is highlighted
var list_scroll: ScrollContainer
var where_scroll: ScrollContainer
var keep_scroll := {}         # scroll positions kept across a refresh
var focus_row := -1           # row to scroll into view after the next refresh
var restoring := false        # a scroll restore is queued


func _init() -> void:
	add_theme_stylebox_override("panel", PaperBox.new(0))
	mouse_filter = Control.MOUSE_FILTER_STOP


func setup(h, key: String = "") -> void:
	hud = h; game = h.game
	position = POS; size = SIZE; custom_minimum_size = SIZE
	if key != "": select(key)
	refresh()


## Selects a tab ("underway") or a building by its catalogue key ("housing", "new_works:ELECTRONICS", "modernise" …).
func select(key: String) -> void:
	if key == "underway": group = "underway"
	var cat: Dictionary = game.build_catalogue()
	for g in cat:
		for e in cat[g]:
			if e["key"] == key:
				group = g; sel[g] = key
				keep_scroll.erase("where")
	if is_inside_tree(): refresh()


## A Bezirk clicked on the map (or "Build here" in its window): highlight its row and scroll to it.
func focus_bezirk(bz: String) -> void:
	sel_bezirk = bz
	if group == "underway": group = "bezirk"
	refresh()


func selected() -> Dictionary:
	var items: Array = game.build_catalogue().get(group, [])
	for e in items:
		if e["key"] == sel.get(group, ""): return e
	return items[0] if items.size() > 0 else {}


func refresh() -> void:
	if is_instance_valid(list_scroll): keep_scroll["list"] = list_scroll.scroll_vertical
	if is_instance_valid(where_scroll): keep_scroll["where"] = where_scroll.scroll_vertical
	focus_row = -1
	for c in get_children(): c.queue_free()
	var band := T.title_band("Build")
	band.get_child(0).add_child(T.close_button(func(): closed.emit()))
	_at(self, band, Vector2(8, 8), Vector2(SIZE.x - 16, 44))
	var projects: Array = game.construction_view()
	_fund_bar(projects)
	_tabs(projects)
	if group == "underway":
		_under_way(projects)
	else:
		var e := selected()
		_catalogue(game.build_catalogue()[group])
		_detail(e, projects)
		_where(e)
	if not restoring and is_inside_tree():
		restoring = true
		_restore_scroll()


## After the containers have laid out: scroll back where the player was, or to the focused row.
func _restore_scroll() -> void:
	for i in 2: await get_tree().process_frame
	restoring = false
	if is_instance_valid(list_scroll): list_scroll.scroll_vertical = int(keep_scroll.get("list", 0))
	if not is_instance_valid(where_scroll): return
	if focus_row >= 0:
		var y := focus_row * ROW_H
		where_scroll.scroll_vertical = int(clampf(y - where_scroll.size.y * 0.5 + ROW_H, 0.0, y))
	else:
		where_scroll.scroll_vertical = int(keep_scroll.get("where", 0))


# ---------------- fund bar ----------------
## One line instead of a page of figures: the fund, what the projects need, and what that means.
func _fund_bar(projects: Array) -> void:
	var fund: float = float(game.state["budget"]["construction"]) * float(game.macro()["NI"])
	var need := 0.0
	for pr in projects: need += float(pr["annual_need"])
	var y := 62.0
	_at(self, T.label("Construction fund", 13, T.ACCENT), Vector2(20, y))
	_at(self, T.num("%.1f bn M a year" % fund, 22), Vector2(20, y + 16))
	var short := need > fund + 1e-6
	var bar := ProtoBar.new("red" if short else "gold", Vector2(460, 26)); bar.font_size = 14
	bar.value = need / maxf(fund, 0.01)
	bar.text = "%d project%s need %.1f bn M this year" % [projects.size(), "" if projects.size() == 1 else "s", need]
	bar.tooltip_text = "The fund pays the projects in queue order, each at most cost ÷ years a year.\nThe bar shows how much of this year's fund they take."
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_at(self, bar, Vector2(230, y + 8), Vector2(460, 26))
	var msg := ("%.1f bn M short – the last projects in the queue run late and get dearer" % (need - fund)) if short \
		else ("fully used – new projects will wait" if fund - need < 0.05 else "%.1f bn M free for new projects" % (fund - need))
	_at(self, T.label(msg, 14, T.BAD if short else (T.WARN if fund - need < 0.05 else T.GOOD)), Vector2(706, y + 11), Vector2(330, 22))
	var change := T.action_button("Change fund ›", func(): hud.open("economy", "construction"), false, 170, 40)
	change.focus_mode = Control.FOCUS_NONE; change.tooltip_text = "The fund is a share of national income (Economy → Construction)"
	_at(self, change, Vector2(SIZE.x - 186, y + 2), Vector2(170, 40))


func _tabs(projects: Array) -> void:
	var late := 0
	for pr in projects:
		if float(pr["years_left"]) < 0.0 or float(pr["overrun"]) > 0.005: late += 1
	var tw := (SIZE.x - 32.0 - 3 * 6.0) / TABS.size()
	for i in TABS.size():
		var t: Array = TABS[i]
		var on: bool = group == t[0]
		var label: String = t[1]
		if t[0] == "underway": label += " (%d)" % projects.size() + ("  ·  %d late" % late if late > 0 else "")
		var b := Button.new(); b.text = label; b.focus_mode = Control.FOCUS_NONE; b.tooltip_text = t[2]
		b.add_theme_stylebox_override("normal", T.field(T.GOLD_FILL if on else T.PAPER_DARK, T.GOLD if on else T.PAPER_LINE, 6, 0))
		b.add_theme_stylebox_override("hover", T.field(T.GOLD_FILL if on else Color("#fbf1dc"), T.GOLD, 6, 0))
		b.add_theme_font_override("font", T.font("bold" if on else "body")); b.add_theme_font_size_override("font_size", 16)
		var col: Color = T.BAD if t[0] == "underway" and late > 0 else (T.INK if on else T.FADED)
		b.add_theme_color_override("font_color", col); b.add_theme_color_override("font_hover_color", T.INK)
		var gid: String = t[0]
		b.pressed.connect(func(): group = gid; keep_scroll.clear(); refresh())
		_at(self, b, Vector2(16 + i * (tw + 6.0), 132), Vector2(tw, 40))


# ---------------- left: the buildings ----------------
func _catalogue(items: Array) -> void:
	list_scroll = _scroll(COL_LIST)
	var v: VBoxContainer = list_scroll.get_child(0)
	v.add_theme_constant_override("separation", 4)
	if group != "works":
		for e in items: v.add_child(_item(e))
		return
	for good in GOOD_ORDER:
		var first := true
		for e in items:
			if e["good"] != good: continue
			if first: v.add_child(_good_head(good)); first = false
			v.add_child(_item(e))


func _good_head(good: String) -> Control:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6)
	var sw := ColorRect.new(); sw.color = T.GOOD_COLORS[good]; sw.custom_minimum_size = Vector2(10, 10)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(sw)
	h.add_child(T.head(T.GOOD_NAMES[good], 14, T.MUTED))
	return h


## One card: icon, name, price and time; gold when selected.
func _item(e: Dictionary) -> Control:
	var on: bool = e["key"] == sel.get(group, "")
	var b := Button.new(); b.focus_mode = Control.FOCUS_NONE; b.custom_minimum_size = Vector2(0, 60)
	b.add_theme_stylebox_override("normal", T.field(T.GOLD_FILL if on else T.PAPER_DARK, T.GOLD if on else T.PAPER_LINE, 0, 0))
	b.add_theme_stylebox_override("hover", T.field(T.GOLD_FILL if on else Color("#fbf1dc"), T.GOLD, 0, 0))
	b.add_theme_stylebox_override("pressed", T.field(T.GOLD_FILL, T.GOLD, 0, 0))
	b.tooltip_text = e.get("text", "")
	var key: String = e["key"]
	b.pressed.connect(func(): sel[group] = key; keep_scroll.erase("where"); refresh())
	if e.get("good") != null:
		var stripe := ColorRect.new(); stripe.color = T.GOOD_COLORS[e["good"]]; stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_at(b, stripe, Vector2.ZERO, Vector2(4, 60))
	_at(b, entry_icon(e, 42), Vector2(12, 9), Vector2(42, 42))
	var nm := T.label_bold(e["name"], 15); nm.clip_text = true; nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(b, nm, Vector2(64, 8), Vector2(216, 22))
	var sub := T.label(_price(e), 13, T.MUTED); sub.clip_text = true; sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(b, sub, Vector2(64, 31), Vector2(216, 20))
	return b


func _years(n: int) -> String:
	return "%d year%s" % [n, "" if n == 1 else "s"]


## "4.8 bn M · 3 years"; upgrades depend on the works.
func _price(e: Dictionary) -> String:
	if e.get("per_works", false): return "from %.2f bn M · %s" % [e["min_cost"], _years(int(e["years"]))]
	return "%.1f bn M · %s" % [e["cost"], _years(int(e["years"]))]


# ---------------- middle: the chosen building ----------------
func _detail(e: Dictionary, projects: Array) -> void:
	var bg := Panel.new(); bg.add_theme_stylebox_override("panel", T.field(Color("#f3e7cf"), T.PAPER_LINE, 0, 0))
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(self, bg, COL_DETAIL.position, COL_DETAIL.size)
	if e.is_empty(): return
	var sc := _scroll(Rect2(COL_DETAIL.position + Vector2(14, 12), COL_DETAIL.size - Vector2(20, 20)))
	var v: VBoxContainer = sc.get_child(0)
	v.add_theme_constant_override("separation", 10)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 12); v.add_child(top)
	top.add_child(entry_icon(e, 64))
	var tv := VBoxContainer.new(); tv.add_theme_constant_override("separation", 0); tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER; top.add_child(tv)
	var nm := T.head(e["name"], 21, T.INK_SOFT); nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; tv.add_child(nm)
	if e.get("good") != null: tv.add_child(T.label(T.GOOD_NAMES[e["good"]], 14, T.ACCENT))
	_wrap(v, e.get("text", ""), 14, T.INK_SOFT)
	# cost: two figures, the details in the tooltip
	var g := GridContainer.new(); g.columns = 2
	g.add_theme_constant_override("h_separation", 6); v.add_child(g)
	var machines := "\nPart of every payment (%.0f %%) must come as domestic machines; without them the project waits." % (float(e.get("machine_share", 0.0)) * 100.0)
	if e.get("per_works", false):
		_fact(g, "Cost", "%.0f %% of capacity" % (float(e["cost_per_output"]) * 100.0), "Scales with the size of the works – the list on the right shows each price." + machines)
	else:
		_fact(g, "Cost", "%.1f bn M" % e["cost"], "Paid from the construction fund, %.2f bn M a year." % e["annual"] + machines)
	_fact(g, "Build time", _years(int(e["years"])), "Longer if the fund runs short – and dearer.")
	v.add_child(T.section_head("What it does"))
	for line in effect_lines(e): _effect(v, line[0], line[1])
	if e["project"] == "new_works": _kombinat(v, e)
	var where := []
	for pr in projects:
		if pr["type"] == e["project"] or (e["project"] == "modernise" and pr["type"] == "install"):
			if e["project"] != "new_works" or pr["target"] == e["kombinat"]:
				where.append(pr["bezirk_name"] if pr["kind"] in ["bezirk", "new_works"] else pr["target_name"])
	if not where.is_empty():
		var l := T.label("Already under way: " + ", ".join(where), 13, T.MUTED); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; v.add_child(l)


## Readable effect lines: [[text, +1 good / -1 bad / 0 neutral], …].
func effect_lines(e: Dictionary) -> Array:
	match e["project"]:
		"new_works":
			return [["+%.1f bn M output a year for the Kombinat" % e["capacity"], 1],
				["Modern plant: technology %.0f, little wear" % e["tech"], 1],
				["Needs %.0fk workers from farms, crafts and services nearby" % e["workers"], 0]]
		"modernise":
			return [["Technology up – the works grows faster for years", 1],
				["Free when the stockpile has enough machines", 1]]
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
			"flats_per_bn":
				var p: Dictionary = game.reg.params
				var flats: float = float(e["cost"]) * float(p["w_eff0"]) * pow(1.0 + float(p["learn"]), game.year() - 1971) * x
				out.append(["About %.0fk new flats" % flats, 1])
	return out


## A new works: its Kombinat in one line, and a warning for every input that ran short.
func _kombinat(v: VBoxContainer, e: Dictionary) -> void:
	var k: Dictionary = {}
	for kk in game.kombinate():
		if kk["id"] == e["kombinat"]: k = kk
	if k.is_empty(): return
	var names := []
	for s in k["sites"]: names.append(s["bezirk_name"])
	v.add_child(T.section_head("The Kombinat today"))
	var plan := float(k["plan"]) * 100.0
	var l := T.label("%.1f bn M output · plan %.0f %% · works in %s" % [k["output"], plan, ", ".join(names)], 13, T.INK if plan >= 100.0 else T.BAD)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; v.add_child(l)
	var bal := {}
	for r in game.resource_view()["resources"]: bal[r["id"]] = r["balance"]
	for res in k["inputs"]:
		var b: Dictionary = bal.get(res, {})
		var demand := float(b.get("demand", 0.0)); var short := float(b.get("shortage", 0.0))
		if demand > 0.0 and short > 1e-6:
			_effect(v, "%s ran %.0f %% short last year – a new works would lack it too" % [game.reg.resource(res).get("name", res), short / demand * 100.0], -1)


# ---------------- right: where to build ----------------
func _where(e: Dictionary) -> void:
	var col := COL_WHERE
	_at(self, T.head("Where to build", 20, T.ACCENT), col.position + Vector2(0, -2))
	if e.is_empty(): return
	var by_works: bool = group == "upgrade"
	var mt: Array = METRIC.get(e["project"], ["name", false, "", "", 0.0])
	var rows: Array = game.build_targets(e["project"]) if by_works else game.build_sites(e["project"], e.get("kombinat", ""))
	var n_ok := 0
	for r in rows: if r["available"]: n_ok += 1
	_at(self, T.label("%d of %d possible · best first" % [n_ok, rows.size()], 13, T.MUTED), col.position + Vector2(0, 28), Vector2(300, 18))
	if not by_works:
		var pick := T.action_button("Choose on map", func(): hud.begin_placement(e), true, 170, 38)
		pick.focus_mode = Control.FOCUS_NONE; pick.disabled = n_ok == 0
		pick.tooltip_text = "Hide this menu and click a Bezirk on the map (green = possible)"
		_at(self, pick, col.position + Vector2(col.size.x - 170, 0), Vector2(170, 38))
	rows.sort_custom(func(a, b): return _before(a, b, mt))
	var hy := col.position.y + 54.0
	_at(self, T.label("Works" if by_works else "Bezirk", 12, T.FADED), Vector2(col.position.x + 8, hy))
	var mh := T.label(mt[2], 12, T.FADED); T.with_tip(mh, WHY.get(mt[0], ""))
	_at(self, mh, Vector2(col.position.x + 236, hy))
	where_scroll = _scroll(Rect2(col.position + Vector2(0, 74), col.size - Vector2(0, 74)))
	var v: VBoxContainer = where_scroll.get_child(0)
	v.add_theme_constant_override("separation", 0)
	# "best" only when the top row really is better than another possible one
	var best := false
	for r in rows:
		if r["available"] and _value(r, mt[0]) != _value(rows[0], mt[0]): best = rows[0]["available"]
	for i in rows.size():
		var r: Dictionary = rows[i]
		var hit: bool = sel_bezirk != "" and r.get("bezirk", "") == sel_bezirk
		if hit and focus_row < 0: focus_row = i
		v.add_child(_row(e, r, i, hit, mt, best and r["available"], by_works))
		if r["available"]: best = false


func _value(r: Dictionary, f: String):
	return (1 if r.get(f, "") != "" else 0) if f == "deposit" else r.get(f, 0)


func _before(a: Dictionary, b: Dictionary, mt: Array) -> bool:
	if a["available"] != b["available"]: return a["available"]
	var x = _value(a, mt[0]); var y = _value(b, mt[0])
	if x == y: return str(a.get("name", "")) < str(b.get("name", ""))
	return x > y if mt[1] else x < y


## One row: name (and "best"), a note or the reason it can't be built, the deciding figure, Build.
func _row(e: Dictionary, r: Dictionary, i: int, hit: bool, mt: Array, best: bool, by_works: bool) -> Control:
	var ok: bool = r["available"]
	var row := Control.new(); row.custom_minimum_size = Vector2(0, ROW_H)
	var bg := Panel.new(); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = T.GOLD_FILL if hit else (Color(201 / 255.0, 184 / 255.0, 147 / 255.0, 0.22) if i % 2 == 0 else Color(0, 0, 0, 0))
	if hit: sb.border_color = T.GOLD; sb.set_border_width_all(2)
	bg.add_theme_stylebox_override("panel", sb)
	_at(row, bg, Vector2.ZERO, Vector2(COL_WHERE.size.x - 12, ROW_H))
	if by_works:
		var stripe := ColorRect.new(); stripe.color = T.GOOD_COLORS.get(r["good"], T.RIM); stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_at(row, stripe, Vector2.ZERO, Vector2(4, ROW_H))
	var nm := T.label_bold(r["name"], 15 if not by_works else 14, T.INK if ok else T.MUTED)
	nm.clip_text = true; nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_at(row, nm, Vector2(10, 5), Vector2(170 if best else 220, 22))
	if best:
		var tag := T.label_bold("BEST", 11, T.CREAM); tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.add_theme_stylebox_override("normal", T.field(T.GOOD, T.GOOD, 4, 0)); tag.tooltip_text = "Best choice by " + mt[2].to_lower()
		tag.mouse_filter = Control.MOUSE_FILTER_STOP
		_at(row, tag, Vector2(184, 8), Vector2(42, 17))
	var note: Array = [r["reason"], r["reason"]] if not ok else _note(e, r, by_works)
	var sub := T.label(note[0], 12, T.BAD if not ok else T.MUTED)
	sub.clip_text = true; sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_at(row, sub, Vector2(10, 28), Vector2(372, 18))
	T.with_tip(sub, note[1])
	if mt[3] != "":
		var x := float(r[mt[0]])
		var bar := ProtoBar.new(mt[3], Vector2(120, 20)); bar.value = x / float(mt[4]); bar.font_size = 13
		bar.text = "%.0f%s" % [x, " %" if mt[0] == "wear" else ""]; bar.tooltip_text = WHY[mt[0]]; bar.mouse_filter = Control.MOUSE_FILTER_STOP
		_at(row, bar, Vector2(236, 7), Vector2(120, 20))
	if ok:
		var b := T.action_button("Build", func(): _build(e, r, by_works), true, 84, 34)
		b.add_theme_font_size_override("font_size", 14); b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Start %s: %s" % [e["name"], r["name"]]
		_at(row, b, Vector2(380, 9), Vector2(84, 34))
	return row


## The second line of a row: [text, tooltip].
func _note(e: Dictionary, r: Dictionary, by_works: bool) -> Array:
	if by_works:
		var price := "free – machines from the stockpile" if r.get("stock", false) else "%.2f bn M · %s" % [r["cost"], _years(int(r["years"]))]
		var t: String = "%s · %s" % [r["bezirk_name"], price]
		if r["shortfall"] > 0.005: t += " · −%.0f %% %s" % [r["shortfall"] * 100.0, r["shortfall_reason"]]
		return [t, "%s (%s)\n%s" % [r["name"], r["kombinat_name"], t]]
	match e["project"]:
		"new_works":
			var here := ("%d of its works here" % r["kombinat_works"]) if r["kombinat_works"] > 0 else "no works of it here yet"
			return [here + " · %.2f m people" % r["population"], "Inhabitants of the Bezirk; the new works hires from its farms, crafts and services."]
		"mine":
			var left := ""
			for d in game.resource_view()["deposits"]:
				if d["bezirk"] == r["bezirk"] and float(d["years_left"]) >= 0.0: left = " · %.0f years left" % d["years_left"]
			return [r["deposit"] + left, "The deposit and how long it lasts at today's extraction"]
		"housing": return ["%.2f m people%s" % [r["population"], "" if r["flats"] < 1.0 else " · %.0fk flats built" % r["flats"]], "Inhabitants and flats built here"]
	return ["%.2f m people · %.1f bn M output" % [r["population"], r["output"]], "Inhabitants and industrial output of the Bezirk"]


func _build(e: Dictionary, r: Dictionary, by_works: bool) -> void:
	var cmd := {"type": "build", "project": e["project"]}
	if by_works: cmd["factory"] = r["id"]
	else: cmd["bezirk"] = r["bezirk"]
	if e.has("kombinat"): cmd["kombinat"] = e["kombinat"]
	var res: Dictionary = game.execute(cmd)
	if res["ok"]: hud.notify("%s started" % e["name"], r["name"], "good")
	else: hud.notify("Not possible", str(res.get("error", "")), "bad")
	hud.refresh()
	refresh()


# ---------------- Under way: the queue ----------------
func _under_way(projects: Array) -> void:
	var y := TOP
	_at(self, T.label("The fund pays from the top. First moves a project up; Cancel stops it (money spent is lost).", 14, T.MUTED), Vector2(20, y))
	var sc := _scroll(Rect2(16, y + 30, SIZE.x - 32, SIZE.y - y - 46))
	var v: VBoxContainer = sc.get_child(0)
	v.add_theme_constant_override("separation", 6)
	if projects.is_empty():
		v.add_child(T.label("Nothing is being built. Pick a building in one of the other tabs.", 15, T.INK_SOFT)); return
	var icons := {}
	for g in game.build_catalogue().values():
		for e in g: icons[e["project"]] = e
	for i in projects.size():
		var pr: Dictionary = projects[i]
		var left: float = pr["years_left"]
		var late: bool = left < 0.0 or float(pr["overrun"]) > 0.005
		var row := Control.new(); row.custom_minimum_size = Vector2(0, 56); v.add_child(row)
		var bg := Panel.new(); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.add_theme_stylebox_override("panel", T.field(T.PAPER_DARK, T.BAD if late else T.PAPER_LINE, 0, 0))
		_at(row, bg, Vector2.ZERO, Vector2(SIZE.x - 44, 56))
		_at(row, T.num("%d" % (i + 1), 20, T.FADED), Vector2(12, 14), Vector2(26, 26))
		var ic: Dictionary = icons.get("modernise" if pr["type"] == "install" else pr["type"], {"icon": "build"})
		_at(row, entry_icon(ic, 40), Vector2(42, 8), Vector2(40, 40))
		var where: String = pr["bezirk_name"] if pr["kind"] in ["bezirk", "new_works"] else "%s · %s" % [pr["target_name"], pr["bezirk_name"]]
		var title: String = "Modernise" if pr["kind"] == "install" else pr["name"]
		var nm := T.label_bold(title, 15); nm.clip_text = true; nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_at(row, nm, Vector2(94, 6), Vector2(420, 22))
		_at(row, T.label(where, 13, T.MUTED), Vector2(94, 29), Vector2(420, 20))
		var bar := ProtoBar.new("red" if late else "gold", Vector2(260, 24)); bar.value = pr["progress"]; bar.font_size = 14
		bar.text = "%.0f %%" % (float(pr["progress"]) * 100.0); bar.mouse_filter = Control.MOUSE_FILTER_STOP
		bar.tooltip_text = "free – machines from the stockpile" if pr["kind"] == "install" else "%.2f of %.2f bn M paid%s" % [pr["paid"], pr["cost"], "" if float(pr["overrun"]) < 0.005 else " – %.2f bn M dearer because it ran late" % pr["overrun"]]
		_at(row, bar, Vector2(530, 16), Vector2(260, 24))
		var eta := "stalled – no money or machines" if left < 0.0 else ("done this year" if left <= 1.0 else "about %.0f more years" % ceilf(left))
		_at(row, T.label(eta, 13, T.BAD if late else T.MUTED), Vector2(804, 18), Vector2(190, 20))
		var pid: int = int(pr["id"])
		if i > 0 and pr["kind"] != "install":
			var fb := T.action_button("First", func(): _queue({"type": "prioritise_project", "id": pid}, "Moved to the front", pr["name"]), false, 80, 34)
			fb.add_theme_font_size_override("font_size", 14); fb.focus_mode = Control.FOCUS_NONE; fb.tooltip_text = "Pay this project first"
			_at(row, fb, Vector2(1006, 11), Vector2(80, 34))
		var cb := T.action_button("Cancel", func(): _queue({"type": "cancel_project", "id": pid}, "Project cancelled", "%.2f bn M are lost" % pr["paid"]), false, 90, 34)
		cb.add_theme_font_size_override("font_size", 14); cb.focus_mode = Control.FOCUS_NONE; cb.tooltip_text = "Stop it – money already spent is lost"
		_at(row, cb, Vector2(1092, 11), Vector2(90, 34))


func _queue(cmd: Dictionary, title: String, text: String) -> void:
	var r: Dictionary = game.execute(cmd)
	if r["ok"]: hud.notify(title, text, "good")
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
	var v := VBoxContainer.new(); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(v)
	return sc


func _fact(g: GridContainer, cap: String, val: String, tip: String) -> void:
	var p := PanelContainer.new(); p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", T.field(T.PAPER_DARK, T.PAPER_LINE, 10, 5))
	p.tooltip_text = cap + "\n" + tip
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 0); p.add_child(v)
	v.add_child(T.label(cap, 12, T.ACCENT))
	v.add_child(T.num(val, 19))
	g.add_child(p)


func _effect(v: VBoxContainer, text: String, kind: int) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8); v.add_child(h)
	var mark := T.label_bold(["▼", "•", "▲"][kind + 1], 13, [T.BAD, T.MUTED, T.GOOD][kind + 1])
	mark.custom_minimum_size = Vector2(14, 0); h.add_child(mark)
	var l := T.label(text, 14, T.INK_SOFT); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
