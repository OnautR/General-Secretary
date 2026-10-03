extends Panel
## Build menu (BUILD button, lower left): choose WHAT to build first, then WHERE.
##   Header  – construction fund, what the projects under way need, free money, stalled projects, stockpile
##   Left    – catalogue: new works per Kombinat (by good) · Bezirk projects · upgrades of existing works
##   Middle  – the chosen building: cost, time, domestic machines, what it does on completion; a new works
##             also shows what it will be like and its Kombinat today (output, plan, inputs and shortages)
##   Right   – where it can go: every Bezirk (or every works, for upgrades) with the figures that matter,
##             sorted best first, and whether it can start there. "Choose on map" tints the Bezirke and
##             builds on a click (hud.begin_placement).
## Reads game.build_catalogue / build_sites / build_targets; builds through game.execute({"type": "build"}).

signal closed

const T := preload("res://ui/game/game_theme.gd")
const PaperBox := preload("res://ui/game/proto/paper_box.gd")
const ProtoBar := preload("res://ui/game/proto/proto_bar.gd")
const SIZE := Vector2(1240, 772)
const POS := Vector2(118, 96)
const COL_LIST := Rect2(16, 140, 300, 616)
const COL_DETAIL := Rect2(328, 140, 404, 616)
const COL_WHERE := Rect2(744, 140, 480, 616)
const ROW_H := 52.0
const GROUPS := [["works", "New works", "mode_industry", "Found a new works of a Kombinat"],
	["bezirk", "Bezirk", "plattenbau_tile", "Housing, railways, shops, filters, power stations, mining fields"],
	["upgrade", "Upgrades", "machines", "Expand, modernise or overhaul a works, or install stockpiled machines"]]
const GOOD_ORDER := ["MACH", "CONS", "RAW", "ARMS"]
# How the "where" list is sorted per building: [field, descending?, caption]
const SORT := {"new_works": ["logistics", true, "best transport first"], "infrastructure": ["logistics", false, "worst transport first"],
	"housing": ["satisfaction", false, "lowest mood first"], "supply": ["satisfaction", false, "lowest mood first"],
	"environment": ["pollution", true, "most polluted first"], "power": ["logistics", false, "worst transport first"],
	"mine": ["deposit", true, "Bezirke with a deposit first"],
	"expand": ["tech", true, "most modern works first"], "modernise": ["tech", false, "most outdated works first"],
	"overhaul": ["wear", true, "most worn works first"], "install": ["tech", false, "most outdated works first"]}

var hud
var game
var group := "works"
var sel := {}                 # selected catalogue key per group
var sel_bezirk := ""          # Bezirk picked on the map: its row (or its works) is highlighted
var list_scroll: ScrollContainer
var where_scroll: ScrollContainer
var keep_scroll := {}         # scroll positions kept across a refresh
var focus_row := -1           # row to scroll into view after the next refresh
var restoring := false        # a scroll restore is queued (one per frame)


func _init() -> void:
	add_theme_stylebox_override("panel", PaperBox.new(0))
	mouse_filter = Control.MOUSE_FILTER_STOP


func setup(h, key: String = "") -> void:
	hud = h; game = h.game
	position = POS; size = SIZE; custom_minimum_size = SIZE
	if key != "": select(key)
	refresh()


## Selects a building by its catalogue key ("housing", "new_works:ELECTRONICS", "modernise" …).
func select(key: String) -> void:
	var cat: Dictionary = game.build_catalogue()
	for g in cat:
		for e in cat[g]:
			if e["key"] == key:
				group = g; sel[g] = key
				keep_scroll.erase("where")
	if is_inside_tree(): refresh()


## A Bezirk clicked on the map while the menu is open: highlight its row and scroll to it.
func focus_bezirk(bz: String) -> void:
	sel_bezirk = bz
	refresh()


func selected() -> Dictionary:
	var items: Array = game.build_catalogue()[group]
	for e in items:
		if e["key"] == sel.get(group, ""): return e
	return items[0] if items.size() > 0 else {}


func refresh() -> void:
	if is_instance_valid(list_scroll): keep_scroll["list"] = list_scroll.scroll_vertical
	if is_instance_valid(where_scroll): keep_scroll["where"] = where_scroll.scroll_vertical
	focus_row = -1
	for c in get_children(): c.queue_free()
	var band := T.title_band("Build", "", "choose what to build, then where")
	band.get_child(0).add_child(T.close_button(func(): closed.emit()))
	_at(self, band, Vector2(8, 8), Vector2(SIZE.x - 16, 44))
	_header()
	var cat: Dictionary = game.build_catalogue()
	if not sel.has(group) and cat[group].size() > 0: sel[group] = cat[group][0]["key"]
	var e := selected()
	_catalogue(cat[group])
	_detail(e)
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
		focus_row = -1
	else:
		where_scroll.scroll_vertical = int(keep_scroll.get("where", 0))


# ---------------- header: the construction fund ----------------
func _header() -> void:
	var fund: float = float(game.state["budget"]["construction"]) * float(game.macro()["NI"])
	var need := 0.0; var stalled := 0; var n := 0
	for pr in game.construction_view():
		need += float(pr["annual_need"]); n += 1
		if float(pr["years_left"]) < 0.0 or float(pr["overrun"]) > 0.005: stalled += 1
	var free := fund - need
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6)
	_at(self, h, Vector2(16, 62), Vector2(0, 64))
	h.add_child(T.tile("Fund", "%.1f bn M" % fund, T.INK, 150, "", "Construction fund this year: %.1f %% of national income (Economy → Construction).\nIt pays the projects in queue order, each at most cost ÷ years." % (float(game.state["budget"]["construction"]) * 100.0)))
	h.add_child(T.tile("Projects need", "%.1f bn M" % need, T.INK, 150))
	h.add_child(T.tile("Free this year", "%s bn M" % T.signed(free), T.GOOD if free >= 0.0 else T.BAD, 150, "",
		"Fund minus what the projects under way need this year.\nBelow zero, projects at the end of the queue run late and get dearer (overrun)."))
	h.add_child(T.tile("Under way", str(n), T.INK, 110, "", "Building projects under way in all Bezirke (at most %d per Bezirk)." % int(game.reg.construction["max_per_bezirk"])))
	h.add_child(T.tile("Late", str(stalled), T.BAD if stalled > 0 else T.INK, 90, "", "Projects without money or machines, or over budget."))
	h.add_child(T.tile("Machine stock", "%.2f bn M" % game.machines_total(), T.INK, 150, "", "Machines in the state stockpile (bought or received as aid).\nUpgrades → Install puts them into a works without money from the fund."))
	var plan := T.action_button("Construction plan ›", func(): hud.open("economy", "construction"), false, 200, 44)
	plan.tooltip_text = "Projects in queue order, the fund and its steppers (Economy → Construction)"
	plan.focus_mode = Control.FOCUS_NONE
	_at(self, plan, Vector2(SIZE.x - 216, 72), Vector2(200, 44))
	var r := ColorRect.new(); r.color = T.RULE; r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(self, r, Vector2(8, 132), Vector2(SIZE.x - 16, 1))


# ---------------- left: catalogue ----------------
func _catalogue(items: Array) -> void:
	var col := COL_LIST
	var tw := (col.size.x - 8.0) / GROUPS.size()
	for i in GROUPS.size():
		var g: Array = GROUPS[i]
		var on: bool = group == g[0]
		var b := Button.new(); b.text = g[1]; b.focus_mode = Control.FOCUS_NONE; b.tooltip_text = g[3]
		b.add_theme_stylebox_override("normal", T.field(T.GOLD_FILL if on else T.PAPER_DARK, T.GOLD if on else T.PAPER_LINE, 6, 0))
		b.add_theme_stylebox_override("hover", T.field(T.GOLD_FILL if on else Color("#fbf1dc"), T.GOLD, 6, 0))
		b.add_theme_font_override("font", T.font("bold" if on else "body")); b.add_theme_font_size_override("font_size", 15)
		b.add_theme_color_override("font_color", T.INK if on else T.FADED); b.add_theme_color_override("font_hover_color", T.INK)
		var gid: String = g[0]
		b.pressed.connect(func(): group = gid; keep_scroll.clear(); refresh())
		_at(self, b, col.position + Vector2(i * (tw + 4.0), 0), Vector2(tw, 34))
	list_scroll = _scroll(Rect2(col.position + Vector2(0, 42), col.size - Vector2(0, 42)))
	var v: VBoxContainer = list_scroll.get_child(0)
	v.add_theme_constant_override("separation", 4)
	if group == "works":
		for good in GOOD_ORDER:
			var any := false
			for e in items:
				if e["good"] != good: continue
				if not any: v.add_child(_good_head(good)); any = true
				v.add_child(_item(e))
	else:
		for e in items: v.add_child(_item(e))


func _good_head(good: String) -> Control:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6)
	var sw := ColorRect.new(); sw.color = T.GOOD_COLORS[good]; sw.custom_minimum_size = Vector2(10, 10)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(sw)
	h.add_child(T.head(T.GOOD_NAMES[good], 14, T.MUTED))
	return h


## One catalogue card: icon, name, cost and time; gold when selected.
func _item(e: Dictionary) -> Control:
	var on: bool = e["key"] == sel.get(group, "")
	var b := Button.new(); b.focus_mode = Control.FOCUS_NONE; b.custom_minimum_size = Vector2(0, 60)
	b.add_theme_stylebox_override("normal", T.field(T.GOLD_FILL if on else T.PAPER_DARK, T.GOLD if on else T.PAPER_LINE, 0, 0))
	b.add_theme_stylebox_override("hover", T.field(T.GOLD_FILL if on else Color("#fbf1dc"), T.GOLD, 0, 0))
	b.add_theme_stylebox_override("pressed", T.field(T.GOLD_FILL, T.GOLD, 0, 0))
	b.tooltip_text = e.get("text", "")
	var key: String = e["key"]
	b.pressed.connect(func(): sel[group] = key; keep_scroll.erase("where"); refresh())
	if e.has("good") and e["good"] != null:
		var stripe := ColorRect.new(); stripe.color = T.GOOD_COLORS[e["good"]]; stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_at(b, stripe, Vector2(0, 0), Vector2(4, 60))
	_at(b, entry_icon(e, 42), Vector2(12, 9), Vector2(42, 42))
	var nm := T.label_bold(e["name"], 15, T.INK); nm.clip_text = true; nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(b, nm, Vector2(64, 8), Vector2(216, 22))
	var sub := T.label(_item_line(e), 13, T.MUTED); sub.clip_text = true; sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(b, sub, Vector2(64, 31), Vector2(216, 20))
	return b


func _item_line(e: Dictionary) -> String:
	var yrs := "%d yr%s" % [int(e["years"]), "" if int(e["years"]) == 1 else "s"]
	match e["project"]:
		"new_works": return "%.1f bn M · %s · +%.1f bn M/yr" % [e["cost"], yrs, e["capacity"]]
		"install": return "stockpile machines · %s" % yrs
	if e.get("per_works", false): return "from %.2f bn M · %s · per works" % [e["min_cost"], yrs]
	return "%.1f bn M · %s · %.0f %% machines" % [e["cost"], yrs, float(e["machine_share"]) * 100.0]


# ---------------- middle: the chosen building ----------------
func _detail(e: Dictionary) -> void:
	var bg := Panel.new(); bg.add_theme_stylebox_override("panel", T.field(Color("#f3e7cf"), T.PAPER_LINE, 0, 0))
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(self, bg, COL_DETAIL.position, COL_DETAIL.size)
	if e.is_empty(): return
	var sc := _scroll(Rect2(COL_DETAIL.position + Vector2(14, 12), COL_DETAIL.size - Vector2(20, 20)))
	var v: VBoxContainer = sc.get_child(0)
	v.add_theme_constant_override("separation", 10)
	# title
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 12); v.add_child(top)
	top.add_child(entry_icon(e, 64))
	var tv := VBoxContainer.new(); tv.add_theme_constant_override("separation", 0); tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER; top.add_child(tv)
	var nm := T.head(e["name"], 21, T.INK_SOFT); nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; tv.add_child(nm)
	tv.add_child(T.label(_kind_line(e), 14, T.ACCENT))
	_wrap(v, e.get("text", ""), 14, T.INK_SOFT)
	# cost & time
	v.add_child(T.section_head("Cost & time", "Paid from the construction fund over the build years, at most cost ÷ years a year.\nPart of every payment needs domestic machines; without them the project waits."))
	var g := _grid(v)
	match e["project"]:
		"install":
			_fact(g, "Machines needed", "%.0f %% of capacity" % (float(e["machines_per_output"]) * 100.0), T.INK, "Taken from the state stockpile – no money from the fund.")
			_fact(g, "In the stockpile", "%.2f bn M" % game.machines_total())
			_fact(g, "Build time", "%d year%s" % [e["years"], "" if int(e["years"]) == 1 else "s"])
			_fact(g, "Quality", "West ×2.4 · USSR ×0.9", T.INK, "Western machines raise technology most, Soviet ones least.")
		_:
			if e.get("per_works", false):
				_fact(g, "Cost", "%.0f %% of capacity" % (float(e["cost_per_output"]) * 100.0), T.INK, "Scales with the works' capacity; the list on the right shows the price at each works.")
				_fact(g, "At least", "%.2f bn M" % e["min_cost"])
			else:
				_fact(g, "Cost", "%.1f bn M" % e["cost"])
				_fact(g, "From the fund", "%.2f bn M / yr" % e["annual"], T.INK, "What the project asks from the construction fund each year.")
			_fact(g, "Build time", "%d year%s" % [e["years"], "" if int(e["years"]) == 1 else "s"], T.INK, "If the fund runs short, it takes longer and costs more.")
			var ms := float(e["machine_share"])
			_fact(g, "Domestic machines", ("%.2f bn M · %.0f %%" % [e["machines"], ms * 100.0]) if e.has("machines") else "%.0f %% of cost" % (ms * 100.0),
				T.INK, "Share of every payment that must come as machines from domestic machine-building.")
	# effects
	v.add_child(T.section_head("On completion"))
	for line in effect_lines(e): _effect(v, line[0], line[1])
	if e["project"] == "new_works": _new_works(v, e)
	_under_way(v, e)


func _kind_line(e: Dictionary) -> String:
	match group:
		"works": return "%s · %s" % [T.GOOD_NAMES[e["good"]], str(e["sector"]).capitalize()]
		"bezirk": return "Bezirk project" + (" · needs a deposit" if e.get("needs_deposit", false) else "")
	return "Upgrade of an existing works"


## Readable effect lines: [[text, +1 good / -1 bad / 0 neutral], …].
func effect_lines(e: Dictionary) -> Array:
	var fx: Dictionary = e.get("effect", {})
	var out := []
	match e["project"]:
		"new_works":
			out.append(["+%.1f bn M capacity a year for the Kombinat" % e["capacity"], 1])
			out.append(["New equipment: technology %.0f, wear only %.0f %%" % [e["tech"], e["wear"]], 1])
			out.append(["%.1fk workers move from the region's other economy" % e["workers"], 0])
			return out
		"install":
			return [["Technology of the works rises – the more, the better the machines", 1], ["Growth of the works up for years", 1]]
		"modernise":
			return [["Technology up (× the Kombinat's modernisation effect)", 1], ["Growth of the works up for years", 1]]
	for k in fx:
		var x: float = fx[k]
		match k:
			"logistics": out.append(["%s logistics in the Bezirk – fewer bottlenecks, its works grow faster" % T.signed(x, 0), 1])
			"mood": out.append(["%s mood in the Bezirk" % T.signed(x, 0), 1])
			"supply": out.append(["Shop supply nationwide %s %%" % T.signed(x * 100.0), 1])
			"pollution": out.append(["%s pollution in the Bezirk" % T.signed(x, 0), 1 if x < 0.0 else -1])
			"environment": out.append(["%s national environment" % T.signed(x), 1])
			"growth": out.append(["Works in the Bezirk grow %s %% a year faster" % T.signed(x * 100.0), 1])
			"reserves": out.append(["Reserves of the deposit %s %%" % T.signed(x * 100.0, 0), 1])
			"capacity": out.append([("Extraction capacity %s %%" if e["project"] == "mine" else "Capacity %s %%") % T.signed(x * 100.0, 0), 1])
			"workers": out.append(["%s %% workers, taken from the Bezirk's other economy" % T.signed(x * 100.0, 0), 0])
			"wear": out.append(["Wear %s" % T.signed(x, 0), 1 if x < 0.0 else -1])
			"flats_per_bn":
				var p: Dictionary = game.reg.params
				var flats: float = float(e["cost"]) * float(p["w_eff0"]) * pow(1.0 + float(p["learn"]), game.year() - 1971) * x
				out.append(["About %.0fk new flats against the housing shortage" % flats, 1])
	return out


func _new_works(v: VBoxContainer, e: Dictionary) -> void:
	var k: Dictionary = {}
	for kk in game.kombinate():
		if kk["id"] == e["kombinat"]: k = kk
	if k.is_empty(): return
	v.add_child(T.section_head("Kombinat today", "%s: all its works together. A new works adds to its output and plan." % k["name"]))
	var g := _grid(v)
	var dk: float = float(k["output"]) - float(k["output_prev"])
	_fact(g, "Output", "%.1f bn M  %s" % [k["output"], T.signed(dk, 2)], T.INK, "Output a year and the change against last year.")
	_fact(g, "Plan fulfilment", "%.0f %%" % (float(k["plan"]) * 100.0), T.INK if float(k["plan"]) >= 1.0 else T.BAD)
	_fact(g, "Technology · wear", "%.0f · %.0f %%" % [k["tech"], k["wear"]])
	_fact(g, "Per worker", "%.0f k M" % k["productivity"], T.GOOD if float(k["productivity_index"]) >= 100.0 else T.BAD,
		"Output per worker, %.0f %% of 1970." % k["productivity_index"])
	var names := []
	for s in k["sites"]: names.append(s["bezirk_name"])
	_wrap(v, "%d works: %s" % [names.size(), ", ".join(names)], 13, T.MUTED)
	if k["inputs"].is_empty(): return
	v.add_child(T.section_head("Inputs last year", "A new works needs these too. Where they ran short, more capacity also runs short.\n* = critical: without it the works stops."))
	var bal := {}
	for r in game.resource_view()["resources"]: bal[r["id"]] = r["balance"]
	for res in k["inputs"]:
		var b: Dictionary = bal.get(res, {})
		var demand := float(b.get("demand", 0.0)); var short := float(b.get("shortage", 0.0))
		var nm: String = game.reg.resource(res).get("name", res) + (" *" if res in k["critical"] else "")
		if demand <= 0.0: _effect(v, "%s – no figures yet" % nm, 0)
		elif short > 1e-6: _effect(v, "%s – %.0f %% short" % [nm, short / demand * 100.0], -1)
		else: _effect(v, "%s – covered" % nm, 1)


## Where this building is under way now: target, progress, when it is done.
func _under_way(v: VBoxContainer, e: Dictionary) -> void:
	var prs := []
	for pr in game.construction_view():
		if pr["type"] == e["project"] and (e["project"] != "new_works" or pr["target"] == e["kombinat"]): prs.append(pr)
	v.add_child(T.section_head("Under way (%d)" % prs.size()))
	if prs.is_empty():
		_wrap(v, "Not being built anywhere at the moment.", 13, T.MUTED); return
	for pr in prs:
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8); v.add_child(h)
		var nm := T.label_bold(pr["bezirk_name"] if pr["kind"] in ["bezirk", "new_works"] else pr["target_name"], 14)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; nm.clip_text = true; nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		h.add_child(nm)
		var left: float = pr["years_left"]
		var late: bool = left < 0.0 or float(pr["overrun"]) > 0.005
		var eta := T.label("stalled" if left < 0.0 else ("this year" if left <= 1.0 else "%.0f more yrs" % ceilf(left)), 13, T.BAD if late else T.MUTED)
		eta.custom_minimum_size = Vector2(90, 0); eta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; h.add_child(eta)
		var bar := ProtoBar.new("red" if late else "gold", Vector2(110, 20)); bar.value = pr["progress"]; bar.font_size = 13
		bar.text = "%.0f %%" % (float(pr["progress"]) * 100.0); bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.tooltip_text = "%.2f of %.2f bn M paid%s" % [pr["paid"], pr["cost"], "" if float(pr["overrun"]) < 0.005 else " (overrun +%.2f)" % pr["overrun"]]
		h.add_child(bar)


# ---------------- right: where to build ----------------
func _where(e: Dictionary) -> void:
	var col := COL_WHERE
	_at(self, T.head("Where to build", 20, T.ACCENT), col.position + Vector2(0, -2))
	if e.is_empty(): return
	var srt: Array = SORT.get(e["project"], ["name", false, ""])
	var by_works: bool = group == "upgrade"
	var rows: Array = game.build_targets(e["project"]) if by_works else game.build_sites(e["project"], e.get("kombinat", ""))
	var n_ok := 0
	for r in rows: if r["available"]: n_ok += 1
	var info := T.label("%d of %d possible · %s" % [n_ok, rows.size(), srt[2]], 13, T.MUTED)
	_at(self, info, col.position + Vector2(0, 28), Vector2(300, 18))
	if not by_works:
		var pick := T.action_button("Choose on map", func(): hud.begin_placement(e), true, 170, 38)
		pick.focus_mode = Control.FOCUS_NONE
		pick.tooltip_text = "Hide this menu and click a Bezirk on the map (green = can be built there)"
		pick.disabled = n_ok == 0
		_at(self, pick, col.position + Vector2(col.size.x - 170, 0), Vector2(170, 38))
	rows.sort_custom(func(a, b): return _before(a, b, srt))
	# column heads
	var hy := col.position.y + 54.0
	var heads: Array = [["Works", 8.0], ["Capacity", 206.0], ["Tech", 268.0], ["Wear", 328.0]] if by_works \
		else [["Bezirk", 8.0], ["Projects", 150.0], ["Logistics", 200.0], ["Pollution", 262.0], ["Mood", 324.0]]
	for hd in heads:
		_at(self, T.label(hd[0], 12, T.FADED), Vector2(col.position.x + hd[1], hy))
	where_scroll = _scroll(Rect2(col.position + Vector2(0, 74), col.size - Vector2(0, 74)))
	var v: VBoxContainer = where_scroll.get_child(0)
	v.add_theme_constant_override("separation", 0)
	for i in rows.size():
		var r: Dictionary = rows[i]
		var hit: bool = sel_bezirk != "" and r.get("bezirk", "") == sel_bezirk
		if hit and focus_row < 0: focus_row = i
		v.add_child(_works_row(e, r, i, hit) if by_works else _site_row(e, r, i, hit))


func _before(a: Dictionary, b: Dictionary, srt: Array) -> bool:
	if a["available"] != b["available"]: return a["available"]
	var f: String = srt[0]
	var x = (1 if a.get(f, "") != "" else 0) if f == "deposit" else a.get(f, 0)
	var y = (1 if b.get(f, "") != "" else 0) if f == "deposit" else b.get(f, 0)
	if x == y: return str(a.get("name", "")) < str(b.get("name", ""))
	return x > y if srt[1] else x < y


func _row_base(i: int, hit: bool, ok: bool) -> Control:
	var row := Control.new(); row.custom_minimum_size = Vector2(0, ROW_H)
	var bg := Panel.new(); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := T.GOLD_FILL if hit else (Color(201 / 255.0, 184 / 255.0, 147 / 255.0, 0.22) if i % 2 == 0 else Color(0, 0, 0, 0))
	var sb := StyleBoxFlat.new(); sb.bg_color = fill
	if hit: sb.border_color = T.GOLD; sb.set_border_width_all(2)
	bg.add_theme_stylebox_override("panel", sb)
	_at(row, bg, Vector2.ZERO, Vector2(COL_WHERE.size.x - 12, ROW_H))
	if not ok: row.modulate = Color(1, 1, 1, 0.78)
	return row


## One Bezirk: name and the figure that matters for this building, project slots, three bars, Build.
func _site_row(e: Dictionary, r: Dictionary, i: int, hit: bool) -> Control:
	var ok: bool = r["available"]
	var row := _row_base(i, hit, ok)
	var nm := T.label_bold(r["name"], 15, T.INK if ok else T.MUTED); nm.clip_text = true
	_at(row, nm, Vector2(8, 5), Vector2(140, 22))
	var note: Array = [r["reason"], r["reason"]] if not ok else _site_note(e, r)
	var sub := T.label(note[0], 12, T.BAD if not ok else T.MUTED)
	sub.clip_text = true; sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_at(row, sub, Vector2(8, 28), Vector2(372, 18))
	T.with_tip(sub, note[1])
	# project slots: one square per project under way
	var slots := Control.new(); slots.mouse_filter = Control.MOUSE_FILTER_STOP
	slots.tooltip_text = "Projects here: %d of %d%s" % [r["active"], r["max"], "" if r["under_way"].is_empty() else "\n" + "\n".join(r["under_way"])]
	_at(row, slots, Vector2(150, 8), Vector2(46, 14))
	var act: int = r["active"]; var mx: int = r["max"]
	slots.draw.connect(func():
		for k in mx:
			var rc := Rect2(k * 11.0, 0, 9, 9)
			if k < act: slots.draw_rect(rc, T.BAND)
			else: slots.draw_rect(rc, T.PAPER_LINE, false, 1.2))
	_bar(row, "green", r["logistics"] / 100.0, "%.0f" % r["logistics"], Vector2(200, 7), "Logistics: how well rail and road serve the works")
	_bar(row, "red", r["pollution"] / 100.0, "%.0f" % r["pollution"], Vector2(262, 7), "Pollution – hurts the mood")
	_bar(row, "gold", r["satisfaction"] / 100.0, "%.0f" % r["satisfaction"], Vector2(324, 7), "Mood of the Bezirk (below 35: unrest)")
	if ok:
		var bz: String = r["bezirk"]
		var b := T.action_button("Build", func(): _build(e, {"bezirk": bz}, r["name"]), true, 84, 34)
		b.add_theme_font_size_override("font_size", 14); b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Start %s in %s" % [e["name"], r["name"]]
		_at(row, b, Vector2(386, 9), Vector2(84, 34))
	return row


## The figure that matters for this building in this Bezirk (second line of the row): [text, tooltip].
func _site_note(e: Dictionary, r: Dictionary) -> Array:
	match e["project"]:
		"new_works":
			var region: String = game.reg.region(r["region"])["name"]
			var here := ("%d of its works here" % r["kombinat_works"]) if r["kombinat_works"] > 0 else "no works here yet"
			return ["%s · labour pool %.2f m" % [here, r["labour"] / 1000.0],
				"Labour pool: %.2f m people work in the other economy of %s (farms, crafts, services).\nThe new works takes its workers from there." % [r["labour"] / 1000.0, region]]
		"mine":
			var left := ""
			for d in game.resource_view()["deposits"]:
				if d["bezirk"] == r["bezirk"] and float(d["years_left"]) >= 0.0: left = " · %.0f years left" % d["years_left"]
			return [r["deposit"] + left, "Deposit: %s%s at today's extraction" % [r["deposit"], left]]
		"housing": return ["%.2f m people%s" % [r["population"], "" if r["flats"] < 1.0 else " · %.0fk flats built" % r["flats"]], "Inhabitants and flats built here by housing estates"]
		"supply": return ["%.2f m people" % r["population"], "Inhabitants of the Bezirk"]
	return ["%.1f bn M output · %.2f m people" % [r["output"], r["population"]], "Industrial output a year and inhabitants of the Bezirk"]


## One works (upgrades): name, Kombinat · Bezirk · price, capacity, technology and wear, Build.
func _works_row(e: Dictionary, r: Dictionary, i: int, hit: bool) -> Control:
	var ok: bool = r["available"]
	var row := _row_base(i, hit, ok)
	var stripe := ColorRect.new(); stripe.color = T.GOOD_COLORS.get(r["good"], T.RIM); stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(row, stripe, Vector2(0, 0), Vector2(4, ROW_H))
	var nm := T.label_bold(r["name"], 14, T.INK if ok else T.MUTED); nm.clip_text = true; nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_at(row, nm, Vector2(10, 5), Vector2(190, 22))
	T.with_tip(nm, "%s\n%s · Bezirk %s" % [r["name"], r["kombinat_name"], r["bezirk_name"]])
	var price := "%.2f bn M" % r["cost"] if e["project"] != "install" else "%.2f machines" % r["machines"]
	var note: String = r["reason"] if not ok else "%s · %s" % [r["bezirk_name"], price]
	if ok and r["shortfall"] > 0.005: note += " · −%.0f %% %s" % [r["shortfall"] * 100.0, r["shortfall_reason"]]
	var sub := T.label(note, 12, T.BAD if not ok else T.MUTED); sub.clip_text = true; sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_at(row, sub, Vector2(10, 28), Vector2(376, 18))
	T.with_tip(sub, note + ("" if r["busy"].is_empty() else "\nUnder way here: " + ", ".join(r["busy"])))
	var cap := T.num("%.2f" % r["capacity"], 16); cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_at(row, cap, Vector2(200, 4), Vector2(56, 22))
	T.with_tip(cap, "Capacity %.2f bn M a year (producing %.2f)" % [r["capacity"], r["output"]])
	_bar(row, "gold", r["tech"] / 200.0, "%.0f" % r["tech"], Vector2(268, 7), "Technology level (100 = 1970 average)")
	_bar(row, "red", r["wear"] / 100.0, "%.0f %%" % r["wear"], Vector2(328, 7), "Wear of the plant – worn plants produce less and break down")
	if ok:
		var fid: String = r["id"]
		var b := T.action_button("Build", func(): _build(e, {"factory": fid}, r["name"]), true, 76, 34)
		b.add_theme_font_size_override("font_size", 14); b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "%s: %s\n%s, %d year%s" % [e["name"], r["name"], price, r["years"], "" if int(r["years"]) == 1 else "s"]
		_at(row, b, Vector2(394, 9), Vector2(76, 34))
	return row


func _build(e: Dictionary, target: Dictionary, where: String) -> void:
	var cmd := {"type": "build", "project": e["project"]}
	cmd.merge(target)
	if e.has("kombinat"): cmd["kombinat"] = e["kombinat"]
	var r: Dictionary = game.execute(cmd)
	if r["ok"]: hud.notify("%s started" % e["name"], where, "good")
	else: hud.notify("Not possible", str(r.get("error", "")), "bad")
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


func _grid(parent: Control) -> GridContainer:
	var g := GridContainer.new(); g.columns = 2
	g.add_theme_constant_override("h_separation", 6); g.add_theme_constant_override("v_separation", 6)
	parent.add_child(g)
	return g


func _fact(g: GridContainer, cap: String, val: String, color: Color = T.INK, tip: String = "") -> void:
	var p := PanelContainer.new(); p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", T.field(T.PAPER_DARK, T.PAPER_LINE, 10, 5))
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 0); p.add_child(v)
	var ch := HBoxContainer.new(); ch.add_theme_constant_override("separation", 4); v.add_child(ch)
	ch.add_child(T.label(cap, 12, T.ACCENT))
	if tip != "":
		p.tooltip_text = cap + "\n" + tip
		var dot := T.info("", 12.0); dot.mouse_filter = Control.MOUSE_FILTER_IGNORE; ch.add_child(dot)
	var val_l := T.num(val, 18, color); val_l.clip_text = true; v.add_child(val_l)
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


func _bar(row: Control, kind: String, value: float, txt: String, pos: Vector2, tip: String) -> void:
	var b := ProtoBar.new(kind, Vector2(56, 20)); b.value = value; b.text = txt; b.font_size = 13
	b.tooltip_text = tip; b.mouse_filter = Control.MOUSE_FILTER_STOP
	_at(row, b, pos, Vector2(56, 20))


## Icon of a catalogue entry: the good's badge for a new works, else the project symbol on a paper medallion.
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
