extends Control
## The UI layer above the map, built after the UI prototype "DDR Strategiespiel – UI Papier"
## (1920×1080 base resolution; all positions below are the prototype's pixel positions).
##   TopBar        – paper strip: menu, state budget, Western debt, date, mood | coat of arms |
##                   national income, plan, Moscow, Politbüro | commander's clock = game speed
##   LeftBar       – seven section buttons with badges and a paper hover bubble
##   BuildRing     – paper quarter disc lower left: BUILD opens the build menu (what to build → where)
##   Hints         – round alert buttons at the bottom (shortages, demands, plan …)
##   Notifications – paper cards on the right under the clock
##   MapModes      – paper panel lower right: current mode, legend, seven mode buttons
##   InfoHost      – Kombinat window / Bezirk window (right of centre)
##   BuildMenu     – narrow build panel; a picked building is placed on the map (tinted, labelled, click)
##   ScreenHost    – modal screens (centred) and side panels (slide in from the left)
## Everything reads from `game` (core/game.gd) and `pol` (Politics).

const T := preload("res://ui/game/game_theme.gd")
const PaperBox := preload("res://ui/game/proto/paper_box.gd")
const FrameButton := preload("res://ui/game/proto/frame_button.gd")
const ProtoBar := preload("res://ui/game/proto/proto_bar.gd")
const BuildRing := preload("res://ui/game/proto/build_ring.gd")
const Legend := preload("res://ui/game/proto/legend.gd")
const PanelScreen := preload("res://ui/game/screens/panel_screen.gd")
const KombinatWindow := preload("res://ui/game/kombinat_window.gd")
const BezirkWindow := preload("res://ui/game/bezirk_window.gd")
const BuildMenu := preload("res://ui/game/build_menu.gd")
const MachinesMenu := preload("res://ui/game/machines_menu.gd")
const Industry := preload("res://core/systems/industry_system.gd")
const TipArea := preload("res://ui/game/proto/tip_area.gd")
const HoverCards := preload("res://ui/game/hover_cards.gd")

# id, label, screen script, test-bench panel, kind (modal = centred, side = slides in)
const SCREENS := [
	["politburo", "Politbüro", "res://ui/game/screens/politburo_screen.gd", null, "modal"],
	["economy", "Economy", "res://ui/game/screens/economy_screen.gd", null, "modal"],
	["foreign", "Foreign", "res://ui/game/screens/foreign_screen.gd", null, "modal"],
	["industry", "Industry", "res://ui/game/screens/industry_screen.gd", null, "side"],
	["resources", "Resources", "res://ui/game/screens/resources_screen.gd", null, "side"],
	["trade", "Trade", "res://ui/game/screens/trade_screen.gd", null, "side"],
]
# Left bar in prototype order: id, title, screen, page, icon
const LEFT_BAR := [
	["kombinate", "Kombinate", "industry", "", "side_kombinate"],
	["economy", "Economy", "economy", "", "side_economy"],
	["politburo", "Politbüro", "politburo", "", "side_politburo"],
	["foreign", "Foreign affairs", "foreign", "", "side_foreign"],
	["defence", "Defence", "foreign", "military", "side_defence"],
	["trade", "Trade", "trade", "", "side_trade"],
	["population", "Population", "economy", "living", "side_population"],
]
# Map mode buttons: title, icon, modes (clicking the active button again switches to the next one)
const MAP_BUTTONS := [
	["Plan fulfilment", "plan_disc", ["plan"]],
	["Industry", "mode_industry", ["output", "industry", "tech", "productivity"]],
	["Resources", "mode_resources", ["resources"]],
	["Energy", "mode_energy", ["energy", "pollution"]],
	["Transport", "mode_transport", ["logistics"]],
	["Population", "plattenbau_tile", ["population"]],
	["Security", "mode_security", ["satisfaction"]],
	["Construction", "build", ["construction", "wear", "western"]],
]
const BUILD_MODES := ["construction", "wear", "western"]     # map modes of the Construction button
const MODE_TITLES := {"plan": "Plan fulfilment", "output": "Industrial output", "industry": "Leading industry",
	"tech": "Modernisation", "productivity": "Productivity", "resources": "Deposits", "energy": "Energy & fuels",
	"pollution": "Pollution", "logistics": "Transport & supply", "population": "Population", "satisfaction": "Mood (unrest risk)",
	"construction": "Construction under way", "wear": "Wear of plants", "western": "Western machinery"}
# Top-bar figure → screen and page a click opens (the hover card shows the details first)
const STAT_LINKS := {"Bal": ["economy", "budget"], "D": ["economy", "valuta"], "Z": ["economy", "living"],
	"NI": ["economy", "income"], "PE": ["economy", "income"], "MB": ["foreign", "moscow"], "PB": ["politburo", "chamber"]}
const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const RESOURCE_NAMES := {"lignite": "Lignite", "hard_coal": "Hard coal", "iron_ore": "Iron ore", "oil": "Crude oil",
	"gas": "Natural gas", "copper": "Copper", "potash": "Potash"}
const KINDS := {"bad": [Color("#b3261e"), "warning"], "good": [Color("#5f8f3e"), "plan_disc"],
	"politburo": [Color("#b3261e"), "notif_politburo"], "info": [Color("#a88f66"), "national_income"]}
const MAX_NOTIFICATIONS := 6

var game
var pol
var map_view
var app                     # game_main.gd (saving, loading, settings)
var clock
# top bar
var budget := {}
var debt := {}
var date_label: Label
var date_ticks: Control
var mood_label: Label
var ni_label: Label
var ni_delta: Label
var plan_label: Label
var moscow_label: Label
var pb_label: Label
var stat_boxes := {}
var clock_box: Control
var speed_buttons := []
# left bar, build ring, hints, notifications, map modes
var left_buttons := {}
var bubble: Control
var bubble_title: Label
var bubble_text: Label
var build_button
var machines_menu = null    # Update machines: production methods of the Kombinate
var build_menu = null       # BUILD pressed: the build menu (what to build → where)
var placing := {}           # catalogue entry being placed on the map (picked in the build panel)
var place_rows := {}        # Bezirk or works id -> {row, est} while placing
var placement_bar: Panel
var placement_hover := ""
var hint_row: Control
var hint_sig := ""
var notif_box: VBoxContainer
var right_bar: Control      # notifications (settings can hide them)
var mode_title: Label
var mode_info: Control
var legend
var mode_buttons := []
var mode_button_index := 0
# windows
var screen_host: Control
var dim: ColorRect
var open_screen = null
var open_id := ""
var open_page := ""
var side_panel = null
var side_id := ""
var info_host: Control
var info_window = null
var menu_resume := 0


func setup(g, politics, mv, game_clock) -> void:
	game = g; pol = politics; map_view = mv; clock = game_clock
	theme = T.build()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar(); _left_bar(); _build_ring(); _hints(); _notifications(); _map_modes()
	_info_host(); _screen_host(); _bubble()
	game.state_changed.connect(refresh)
	game.week_sampled.connect(func(_s): refresh(true))
	game.event_raised.connect(_on_event)
	map_view.bezirk_clicked.connect(_on_bezirk_clicked)
	map_view.bezirk_hovered.connect(_on_bezirk_hovered)
	map_view.works_hovered.connect(_on_works_hovered)
	map_view.works_clicked.connect(_on_works_clicked)
	clock.speed_changed.connect(func(_s): _update_clock())
	clock.day_passed.connect(func(_d): _update_clock())
	map_view.set_mode("plan")      # prototype default: plan fulfilment
	if map_view.mode_id not in MAP_BUTTONS[0][2]:
		for i in MAP_BUTTONS.size():
			if map_view.mode_id in MAP_BUTTONS[i][2]: mode_button_index = i
	refresh()


# ======================= layout helpers =======================
func _at(parent: Control, c: Control, pos: Vector2, sz: Vector2 = Vector2.ZERO) -> Control:
	parent.add_child(c); c.position = pos
	if sz != Vector2.ZERO: c.size = sz; c.custom_minimum_size = sz
	return c


## Icon of the prototype at its nominal size (outlined game-icons are drawn 544/512 larger).
func _icon(name: String, s: float) -> TextureRect:
	var outlined := not (name.begins_with("side_") or name in ["confirm", "plan_disc", "plattenbau_tile", "money_m",
		"national_income", "warning", "plan", "plattenbau", "wappen", "clock"])
	var t := T.ui_icon(name, s * (544.0 / 512.0 if outlined else 1.0))
	if outlined: t.set_meta("outset", s * 16.0 / 512.0)
	return t


func _place_icon(parent: Control, name: String, s: float, pos: Vector2) -> TextureRect:
	var t := _icon(name, s)
	var o: float = t.get_meta("outset", 0.0)
	_at(parent, t, pos - Vector2(o, o), t.custom_minimum_size)
	return t


func _field_label(parent: Control, pos: Vector2, sz: Vector2, font_size: int = 19, align := HORIZONTAL_ALIGNMENT_RIGHT) -> Label:
	var l := T.label("", font_size, T.INK)
	l.add_theme_stylebox_override("normal", T.field(T.PAPER_DARK, T.PAPER_LINE, 10, 0))
	l.horizontal_alignment = align; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; l.clip_text = true
	_at(parent, l, pos, sz)
	return l


## Hover area of a top-bar figure: after the tooltip delay it shows the rich card from
## hover_cards.gd (chart, breakdown); a click opens the matching screen (STAT_LINKS).
func _stat_area(parent: Control, key: String, pos: Vector2, sz: Vector2) -> Control:
	var c := TipArea.new(); c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.builder = HoverCards.builder(self, key)
	_at(parent, c, pos, sz); stat_boxes[key] = c
	if STAT_LINKS.has(key):
		c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		c.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				open(STAT_LINKS[key][0], STAT_LINKS[key][1]); c.accept_event())
	return c


func _frame_button(frame: String, frame_on: String, glyph: String, glyph_size: float, cb: Callable, tip: String = "") -> Button:
	var b := FrameButton.new()
	b.frame = FrameButton.tex(frame) if frame != "" else null
	b.frame_on = FrameButton.tex(frame_on) if frame_on != "" else null
	b.glyph = T.ui_tex(glyph); b.glyph_size = glyph_size
	var outlined := not (glyph.begins_with("side_") or glyph in ["confirm", "plan_disc", "plattenbau_tile", "money_m", "warning", "national_income"])
	b.glyph_scale = 544.0 / 512.0 if outlined else 1.0
	if T.ui_tex(glyph + "_on") != null: b.glyph_on = T.ui_tex(glyph + "_on")
	b.pressed.connect(cb); b.tooltip_text = tip
	return b


# ======================= top bar =======================
const TOP_H := 72.0          # height of the paper strip (prototype: 62, enlarged for readability)


func _top_bar() -> void:
	var top := Panel.new(); add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE); top.offset_bottom = TOP_H
	var pb := PaperBox.new(0); pb.only_bottom = true; pb.ragged_bottom = Vector2(5.0, 2.6)
	pb.shadow = Vector2(0, 4); pb.glow = false
	top.add_theme_stylebox_override("panel", pb)
	# left group
	var menu := _frame_button("", "", "menu", 42, open_settings, "Menu & settings (Esc)")
	_at(top, menu, Vector2(12, 14), Vector2(42, 42))
	budget = _money_stat(top, "Bal", Vector2(66, 12))
	debt = _money_stat(top, "D", Vector2(292, 12))
	var dbox := _stat_area(top, "date", Vector2(518, 12), Vector2(200, 46))
	date_label = _field_label(dbox, Vector2.ZERO, Vector2(200, 34), 21, HORIZONTAL_ALIGNMENT_CENTER)
	date_ticks = Control.new(); _at(dbox, date_ticks, Vector2(0, 39), Vector2(200, 7))
	date_ticks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	date_ticks.draw.connect(_draw_ticks)
	var mbox := _stat_area(top, "Z", Vector2(730, 16), Vector2(128, 38))
	_place_icon(mbox, "plattenbau_tile", 38, Vector2.ZERO)
	mood_label = _field_label(mbox, Vector2(46, 2), Vector2(82, 34), 21)
	# right-of-centre group (x relative to the screen centre)
	var mid := Control.new(); add_child(mid); mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.anchor_left = 0.5; mid.anchor_right = 0.5; mid.offset_left = 0; mid.offset_right = 0; mid.offset_top = 0
	var nbox := _stat_area(mid, "NI", Vector2(100, 14), Vector2(248, 42))
	_place_icon(nbox, "national_income", 42, Vector2.ZERO)
	ni_label = T.label_bold("", 23); ni_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ni_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; _at(nbox, ni_label, Vector2(48, 5), Vector2(104, 32))
	ni_delta = T.label_bold("", 17, T.GOOD); ni_delta.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_at(nbox, ni_delta, Vector2(160, 5), Vector2(88, 32))
	var pbox := _stat_area(mid, "PE", Vector2(358, 16), Vector2(148, 38))
	_place_icon(pbox, "plan_disc", 38, Vector2.ZERO)
	plan_label = _field_label(pbox, Vector2(44, 2), Vector2(104, 34), 21)
	var mobox := _stat_area(mid, "MB", Vector2(516, 16), Vector2(110, 38))
	_place_icon(mobox, "moscow", 38, Vector2.ZERO)
	moscow_label = _field_label(mobox, Vector2(44, 2), Vector2(66, 34), 21)
	var pbbox := _stat_area(mid, "PB", Vector2(636, 16), Vector2(110, 38))
	_place_icon(pbbox, "politburo_top", 38, Vector2.ZERO)
	pb_label = _field_label(pbbox, Vector2(44, 2), Vector2(66, 34), 21)
	# coat of arms, centred and reaching over the bar
	var arms := Control.new(); add_child(arms); arms.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arms.anchor_left = 0.5; arms.anchor_right = 0.5; arms.offset_left = -87; arms.offset_right = 87
	arms.offset_top = 2; arms.offset_bottom = 177
	var arms_tex := T.ui_tex("wappen")
	arms.draw.connect(func():
		var hov: bool = arms.get_meta("hover", false)
		if hov: arms.draw_circle(arms.size * 0.5, arms.size.x * 0.5 + 2.0, Color(1.0, 0.82, 0.4, 0.35))
		arms.draw_texture_rect(arms_tex, Rect2(Vector2(0, 3), arms.size), false, Color(0, 0, 0, 0.3))
		arms.draw_texture_rect(arms_tex, Rect2(Vector2.ZERO, arms.size), false, Color(1.08, 1.05, 1.0) if hov else Color.WHITE))
	# the coat of arms opens the Politbüro chamber
	arms.mouse_filter = Control.MOUSE_FILTER_STOP; arms.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	arms.tooltip_text = "Politbüro – the chamber, bills and factions"
	arms.mouse_entered.connect(func(): arms.set_meta("hover", true); arms.queue_redraw())
	arms.mouse_exited.connect(func(): arms.set_meta("hover", false); arms.queue_redraw())
	arms.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT \
			and e.position.distance_to(arms.size * 0.5) <= arms.size.x * 0.5:
			open("politburo", "chamber"); arms.accept_event())
	# commander's clock = game speed (top right)
	clock_box = Control.new(); add_child(clock_box); clock_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_box.anchor_left = 1.0; clock_box.anchor_right = 1.0
	clock_box.offset_left = -193; clock_box.offset_right = -6; clock_box.offset_top = 4; clock_box.offset_bottom = 245
	var clock_tex := T.ui_tex("clock")
	clock_box.draw.connect(func():
		clock_box.draw_texture_rect(clock_tex, Rect2(Vector2(2, 5), clock_box.size), false, Color(0, 0, 0, 0.35))
		clock_box.draw_texture_rect(clock_tex, Rect2(Vector2.ZERO, clock_box.size), false)
		for i in speed_buttons.size():
			var b: Button = speed_buttons[i]
			var c := b.position + b.size * 0.5
			if _speed_slot(clock.speed) == i:
				clock_box.draw_arc(c, 25.0, 0.0, TAU, 40, Color(1.0, 0.8, 0.35, 0.35), 5.0, true)
				clock_box.draw_arc(c, 23.5, 0.0, TAU, 40, Color("#f2c56b"), 2.0, true)
			elif b.is_hovered():
				clock_box.draw_arc(c, 23.5, 0.0, TAU, 40, Color(0.95, 0.85, 0.6, 0.55), 1.5, true))
	var tips := ["Pause (Space)", "Normal speed (1)", "Fast (2) – click again: very fast (3)"]
	var xs := [16, 72, 130]      # clock image scaled by 1.1: button centres 37 / 93 / 151, y 197
	for i in 3:
		var b := _frame_button("", "", "", 0, _speed_pressed.bind(i), tips[i])
		_at(clock_box, b, Vector2(xs[i], 176), Vector2(42, 42))
		b.mouse_entered.connect(clock_box.queue_redraw); b.mouse_exited.connect(clock_box.queue_redraw)
		speed_buttons.append(b)


## Money figure of the top bar: brass M, centred on the value and the bar below it.
func _money_stat(parent: Control, key: String, pos: Vector2) -> Dictionary:
	var c := _stat_area(parent, key, pos, Vector2(216, 46))
	_place_icon(c, "money_m", 42, Vector2(0, 7))      # glyph centre = middle of value + bar
	var val := T.label_bold("", 23); val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; _at(c, val, Vector2(44, 0), Vector2(120, 32))
	var bar := ProtoBar.new("gold", Vector2(120, 10)); _at(c, bar, Vector2(44, 35), Vector2(120, 10))
	var d := T.label_bold("", 17, T.GOOD); d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_at(c, d, Vector2(170, 0), Vector2(46, 32))
	return {"value": val, "bar": bar, "delta": d}


func _draw_ticks() -> void:
	var n := 40
	var step := date_ticks.size.x / n
	var done := int(floor(clock.date()["progress"] * n + 0.001))
	for i in n:
		date_ticks.draw_rect(Rect2(i * step, 0, step * 0.45, date_ticks.size.y), Color("#3a2f24") if i < done else Color("#b9ab90"))


func _speed_slot(s: int) -> int:
	return 0 if s == 0 else (1 if s == 1 else 2)


func _speed_pressed(i: int) -> void:
	match i:
		0: clock.set_speed(0)
		1: clock.set_speed(1)
		2: clock.set_speed(3 if clock.speed == 2 else 2)


# ======================= left bar =======================
const LEFT_W := 104.0        # visible width of the left bar (prototype: 90); side panels open right of it


func _left_bar() -> void:
	var bar := Panel.new(); add_child(bar)
	bar.position = Vector2(-6, TOP_H + 24); bar.size = Vector2(LEFT_W + 6, 40 + LEFT_BAR.size() * 84 - 12)
	bar.add_theme_stylebox_override("panel", PaperBox.new(0))
	for i in LEFT_BAR.size():
		var e: Array = LEFT_BAR[i]
		var b := _frame_button("side", "side_on", e[4], 36, open.bind(e[2], e[3]))
		_at(bar, b, Vector2(20, 20 + i * 84), Vector2(72, 72))
		b.mouse_entered.connect(_show_bubble.bind(b, i)); b.mouse_exited.connect(func(): bubble.visible = false)
		left_buttons[e[0]] = b


## Paper speech bubble right of the left bar (prototype "Tooltip Politbüro").
func _bubble() -> void:
	bubble = Control.new(); add_child(bubble); bubble.visible = false; bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var arrow := Control.new(); _at(bubble, arrow, Vector2(0, 0), Vector2(8, 60)); arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.draw.connect(func(): arrow.draw_colored_polygon(PackedVector2Array([Vector2(8, 22), Vector2(0, 30), Vector2(8, 38)]), Color("#a88f66")))
	var p := PanelContainer.new(); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := PaperBox.new(0); sb.glow = false; sb.content_margin_left = 14; sb.content_margin_right = 14
	sb.content_margin_top = 9; sb.content_margin_bottom = 9
	p.add_theme_stylebox_override("panel", sb); _at(bubble, p, Vector2(8, 0)); p.custom_minimum_size = Vector2(236, 60)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 2); p.add_child(v)
	bubble_title = T.head("", 16, T.BAND); v.add_child(bubble_title)
	bubble_text = T.label("", 14, T.INK_SOFT); v.add_child(bubble_text)


func _show_bubble(b: Control, i: int) -> void:
	bubble_title.text = LEFT_BAR[i][1].to_upper()
	bubble_text.text = _left_hint(LEFT_BAR[i][0])
	bubble.position = Vector2(LEFT_W, b.global_position.y - get_global_rect().position.y + 1)
	bubble.visible = true


func _left_hint(id: String) -> String:
	var cur := _cur()
	match id:
		"kombinate":
			var n := _works_short()
			return "%d works below capacity" % n if n > 0 else "Kombinate, works and expansion"
		"economy": return "National income %s bn M, growth %s %%" % [T.money(cur.get("NI", 0.0)), T.signed(float(cur.get("g", 0.0)) * 100.0)]
		"politburo":
			var d := _demands()
			if d > 0: return "%d faction%s demand%s a bill" % [d, "" if d == 1 else "s", "s" if d == 1 else ""]
			var act: Array = pol.bills_under_way()
			if act.size() > 0: return "%d bill%s under way – %s %s" % [act.size(), "" if act.size() == 1 else "s", pol.next_phase(act[0])[0], pol.date_text(int(pol.next_phase(act[0])[1]))]
			return "The chamber, bills and factions"
		"foreign": return "Cold War tension %.0f of 100" % float(cur.get("tension", 0.0))
		"defence": return "Military and border (tension %.0f)" % float(cur.get("tension", 0.0))
		"trade": return "Debt ratio %.2f – credit freeze at 1.50" % float(cur.get("DQ", 0.0))
		"population": return "%.2f m people, mood %.0f %%" % [float(cur.get("Pop", 0.0)), float(cur.get("Z", 0.0))]
	return ""


# ======================= build ring =======================
func _build_ring() -> void:
	var ring := BuildRing.new(); add_child(ring)
	ring.anchor_top = 1.0; ring.anchor_bottom = 1.0; ring.offset_top = -BuildRing.R; ring.offset_bottom = 0
	ring.offset_left = 0; ring.offset_right = BuildRing.R
	build_button = _frame_button("round116", "round116_on", "build", 72, toggle_build_menu,
		"Build: choose a building, then where it goes\n(new works, housing, railways, power stations, upgrades of works)")
	_at(ring, build_button, Vector2(20, 38), Vector2(128, 128))
	var lbl := T.head("BUILD", 16, T.BAND); lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_constant_override("outline_size", 0)
	_at(ring, lbl, Vector2(20, 170), Vector2(128, 22))


# ======================= hints =======================
func _hints() -> void:
	hint_row = Control.new(); add_child(hint_row); hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_row.anchor_left = 0.5; hint_row.anchor_right = 0.5; hint_row.anchor_top = 1.0; hint_row.anchor_bottom = 1.0
	hint_row.offset_left = -166; hint_row.offset_top = -76; hint_row.offset_right = 200; hint_row.offset_bottom = -20


func _hint_list() -> Array:
	var out := []
	var cur := _cur()
	for r in game.resource_view()["resources"]:
		var b: Dictionary = r["balance"]
		if float(b.get("shortage", 0.0)) > 1e-9:
			var nm: String = RESOURCE_NAMES.get(r["id"], r["name"])
			out.append(["hint_bad", "warning", "%s short" % nm, "%.1f %s missing last year (%.0f %% of demand)" % [b["shortage"], r["unit"], 100.0 * b["shortage"] / maxf(b["demand"], 1e-9)], open.bind("resources", "")])
	if pol.rival.showdown_pending():
		out.append(["hint_bad", "notif_politburo", "Plot against you", "%s moves for your retirement at the session on %s" % [pol.rival.st()["name"], pol.date_text(int(pol.rival.st()["showdown"]))], open.bind("politburo", "rival")])
	elif pol.rival.active() and not pol.rival.st()["heir"] and float(pol.rival.power_view()[1]) >= 70.0:
		out.append(["hint_warn", "notif_politburo", "Rival gaining power", "%s is getting close to moving against you" % pol.rival.st()["name"], open.bind("politburo", "rival")])
	if _demands() > 0:
		out.append(["hint_bad", "note_law", "Bill demanded", "%d Politbüro member(s) demand a bill" % _demands(), open.bind("politburo", "demands")])
	if float(cur.get("DQ", 0.0)) >= 1.5:
		out.append(["hint_bad", "money_m", "Credit freeze", "Western banks give no new credit (debt ratio %.2f)" % cur["DQ"], open.bind("trade", "")])
	var pe := _plan()
	if pe >= 1.0:
		out.append(["hint_good", "plan_disc", "Plan fulfilled", "Plan %.1f %% – national income on the plan path" % (pe * 100.0), open.bind("economy", "income")])
	elif pe < 0.97:
		out.append(["hint_bad", "plan_disc", "Plan behind", "Plan %.1f %% – national income below the plan path" % (pe * 100.0), open.bind("economy", "income")])
	var stalled := 0
	for pr in game.construction_view():
		if float(pr["years_left"]) < 0.0 or float(pr["overrun"]) > 0.005: stalled += 1
	if stalled > 0:
		out.append(["hint_warn", "build", "Projects stalled", "%d building project(s) run late or over budget – raise the construction fund" % stalled, open_build_menu.bind("underway")])
	if game.macro()["status"] != "OK":
		out.append(["hint_warn", "warning", "Status: %s" % game.macro()["status"], "The state is in trouble – see the Economy screen", open.bind("economy", "overview")])
	return out.slice(0, 5)


func _update_hints() -> void:
	var hs := _hint_list()
	var sig := ""
	for h in hs: sig += h[2] + h[3] + "|"
	if sig == hint_sig: return
	hint_sig = sig
	for c in hint_row.get_children(): c.queue_free()
	for i in hs.size():
		var h: Array = hs[i]
		var b := _frame_button(h[0], "", h[1], 28, h[4], "%s\n%s" % [h[2], h[3]])
		_at(hint_row, b, Vector2(i * 70, 0), Vector2(52, 52))


# ======================= notifications =======================
func _notifications() -> void:
	notif_box = VBoxContainer.new(); add_child(notif_box); right_bar = notif_box
	notif_box.add_theme_constant_override("separation", 10)
	notif_box.anchor_left = 1.0; notif_box.anchor_right = 1.0
	notif_box.offset_left = -220; notif_box.offset_right = -10; notif_box.offset_top = 262
	notif_box.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Paper card on the right. kind: bad, good, politburo, info. Click runs `action` (or dismisses).
func notify(title: String, text: String = "", kind: String = "info", action: Callable = Callable()) -> void:
	var k: Array = KINDS.get(kind, KINDS["info"])
	var card := Button.new(); card.custom_minimum_size = Vector2(210, 56); card.focus_mode = Control.FOCUS_NONE
	var sb := PaperBox.new(0); sb.glow = false
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]: card.add_theme_stylebox_override(st, sb)
	card.tooltip_text = title + ("\n" + text if text != "" else "") + "\n(click to %s)" % ("open" if action.is_valid() else "dismiss")
	var stripe := ColorRect.new(); stripe.color = k[0]; stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(card, stripe, Vector2.ZERO, Vector2(4, 56))
	var ic := _place_icon(card, k[1], 30, Vector2(12, 13))
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := T.label_bold(title, 14, T.ACCENT if kind in ["bad", "politburo"] else (Color("#3f6f22") if kind == "good" else T.INK))
	t.clip_text = true; t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(card, t, Vector2(52, 7), Vector2(152, 20))
	var d := T.label(text, 13, T.INK_SOFT)
	d.clip_text = true; d.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(card, d, Vector2(52, 28), Vector2(152, 20))
	card.pressed.connect(func():
		if action.is_valid(): action.call()
		card.queue_free())
	notif_box.add_child(card); notif_box.move_child(card, 0)
	while notif_box.get_child_count() > MAX_NOTIFICATIONS:
		var old := notif_box.get_child(notif_box.get_child_count() - 1)
		notif_box.remove_child(old); old.queue_free()


func _on_event(e: Dictionary) -> void:
	match e["type"]:
		"project_done": notify("Project finished", e["text"], "good", open.bind("industry", "kombinate"))
		"shortage": notify("Shortage", e["text"], "bad", open.bind("resources", ""))
		"depleted": notify("Deposit exhausted", e["text"], "bad", open.bind("resources", "deposits"))
		_: notify(str(e["type"]).capitalize(), e["text"], "bad")


func set_notifications_visible(on: bool) -> void:
	if right_bar != null: right_bar.visible = on


# ======================= map modes =======================
func _map_modes() -> void:
	var p := Panel.new(); add_child(p)
	p.anchor_left = 1.0; p.anchor_right = 1.0; p.anchor_top = 1.0; p.anchor_bottom = 1.0
	p.offset_left = -544; p.offset_right = 6; p.offset_top = -132; p.offset_bottom = 8
	p.add_theme_stylebox_override("panel", PaperBox.new(0))
	mode_title = T.label("", 16, T.ACCENT); _at(p, mode_title, Vector2(16, 12), Vector2(188, 22))
	mode_title.clip_text = true; mode_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	mode_title.mouse_filter = Control.MOUSE_FILTER_STOP
	mode_info = T.info(""); _at(p, mode_info, Vector2(206, 15), Vector2(16, 16))
	legend = Legend.new(); legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(p, legend, Vector2(226, 12), Vector2(308, 34))
	for i in MAP_BUTTONS.size():
		var m: Array = MAP_BUTTONS[i]
		var names := []
		for id in m[2]: names.append(MODE_TITLES.get(id, id))
		var tip: String = "Map: " + m[0] + ("\n" + " · ".join(names) + "\n(click again to switch)" if names.size() > 1 else "")
		var b := _frame_button("mode", "mode_on", m[1], 30, _mode_pressed.bind(i), tip)
		_at(p, b, Vector2(16 + i * 64, 54), Vector2(54, 54)); mode_buttons.append(b)


func _mode_pressed(i: int) -> void:
	var modes: Array = MAP_BUTTONS[i][2]
	var next: String = modes[0]
	if i == mode_button_index:
		next = modes[(modes.find(map_view.mode_id) + 1) % modes.size()]
	mode_button_index = i
	set_map_mode(next)


func set_map_mode(id: String) -> void:
	map_view.set_mode(id)
	for i in MAP_BUTTONS.size():
		if id in MAP_BUTTONS[i][2] and not (id in MAP_BUTTONS[mode_button_index][2]): mode_button_index = i
	refresh()


# ======================= windows =======================
func _info_host() -> void:
	info_host = Control.new(); add_child(info_host); info_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_host.anchor_left = 1.0; info_host.anchor_right = 1.0
	info_host.offset_left = -810; info_host.offset_right = -250; info_host.offset_top = 108; info_host.offset_bottom = 108


func _screen_host() -> void:
	dim = ColorRect.new(); dim.color = Color(0, 0, 0, 0.35); add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); dim.visible = false
	dim.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed: close_screen())
	screen_host = CenterContainer.new(); add_child(screen_host)
	screen_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); screen_host.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _show_info(w: Control) -> void:
	close_info()
	info_window = w
	info_host.add_child(w)
	w.closed.connect(close_info)


func close_info() -> void:
	if info_window != null:
		info_window.queue_free(); info_window = null


## Kombinat window (prototype "Fenster: Kombinat").
func open_kombinat(id: String) -> void:
	var w = KombinatWindow.new()
	w.setup(self, id)
	_show_info(w)


## Bezirk window (map click). tab: BezirkWindow.TAB_OVERVIEW / TAB_PROJECTS.
func show_bezirk(bezirk_id: String, tab: int = 0) -> void:
	if bezirk_id == "": return
	var w = BezirkWindow.new()
	w.setup(self, bezirk_id, tab)
	_show_info(w)


## Region → its first Bezirk (kept for callers that only know the region).
func show_region(region_id: String) -> void:
	show_bezirk(game.reg.region(region_id)["bezirke"][0])


func _on_bezirk_clicked(bezirk_id: String) -> void:
	if placing.is_empty(): show_bezirk(bezirk_id)
	elif not placing.get("per_works", false): _place({"bezirk": bezirk_id}, game.reg.bezirk(bezirk_id)["name"])
	else: notify("Click a works", "Upgrades go to one works – click a works marker on the map", "info")


# ======================= build panel & placement =======================
## Update machines (production methods per Kombinat), centred over the map.
func open_machines(kombinat_id: String = "") -> void:
	close_screen(); close_side(); close_info()
	if build_menu != null: close_build_menu()
	close_machines()
	var m = MachinesMenu.new()
	m.closed.connect(close_machines)
	add_child(m); move_child(m, screen_host.get_index())
	m.setup(self, kombinat_id)
	m.position = Vector2((size.x - m.size.x) * 0.5 + 40.0, 100.0)
	machines_menu = m


func close_machines() -> void:
	if machines_menu != null:
		machines_menu.queue_free(); machines_menu = null


## BUILD: opens the build panel with the construction map; again (or Esc) closes it.
func toggle_build_menu() -> void:
	if build_menu != null: close_build_menu()
	else: open_build_menu()


## key: a tab ("underway") or a building to place right away ("housing", "new_works:ELECTRONICS", "modernise" …).
func open_build_menu(key: String = "") -> void:
	close_screen(); close_side(); close_info(); close_machines()
	if build_menu == null:
		build_menu = BuildMenu.new()
		build_menu.closed.connect(close_build_menu)
		build_menu.picked.connect(_on_picked)
		add_child(build_menu); move_child(build_menu, info_host.get_index())
		build_menu.setup(self, key)
	elif key != "": build_menu.select(key)
	build_button.active = true
	if placing.is_empty() and map_view.mode_id not in BUILD_MODES: set_map_mode("construction")


func _on_picked(e: Dictionary) -> void:
	if e.is_empty(): end_placement()
	else: begin_placement(e)


## "Build here" in a Bezirk window: the build panel on the Bezirk projects.
func build_in(_bezirk_id: String) -> void:
	open_build_menu()
	if build_menu.group != "bezirk":
		build_menu.group = "bezirk"; build_menu.unpick(); build_menu.refresh()


func close_build_menu() -> void:
	end_placement()
	if build_menu != null:
		build_menu.queue_free(); build_menu = null
	build_button.active = false
	if map_view.mode_id in BUILD_MODES:
		mode_button_index = 0
		set_map_mode("plan")


## Placing a building: every Bezirk (or every works, for upgrades) is estimated, tinted by what it
## brings (darker green = more, grey = not possible) and labelled on the map; a click builds there.
func begin_placement(entry: Dictionary) -> void:
	placing = entry; placement_hover = ""
	if placement_bar == null:
		var p := Panel.new(); add_child(p); placement_bar = p
		p.add_theme_stylebox_override("panel", PaperBox.new(0))
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.anchor_left = 0.5; p.anchor_right = 0.5
		p.offset_left = -260; p.offset_right = 400; p.offset_top = 186; p.offset_bottom = 290
	_compute_placement()


func end_placement() -> void:
	if placing.is_empty(): return
	placing = {}; place_rows.clear()
	if placement_bar != null:
		placement_bar.queue_free(); placement_bar = null
	map_view.set_highlight({})
	map_view.set_works_pick({})
	if build_menu != null and build_menu.picked_key != "":
		build_menu.picked_key = ""; build_menu.refresh()


## Estimates every place once (after each command, not every week) and paints the map.
func _compute_placement() -> void:
	place_rows.clear()
	var by_works: bool = placing.get("per_works", false)
	var p: String = placing["project"]
	var rows: Array = game.build_targets(p) if by_works else game.build_sites(p, placing.get("kombinat", ""))
	var best := 0.0
	for r in rows:
		var cmd := {"project": p, "kombinat": placing.get("kombinat", "")}
		if by_works: cmd["factory"] = r["id"]
		else: cmd["bezirk"] = r["bezirk"]
		var est: Dictionary = game.build_estimate(cmd) if r["available"] else {}
		place_rows[r["id"] if by_works else r["bezirk"]] = {"row": r, "est": est}
		best = maxf(best, float(est.get("gain", 0.0)))
	var colors := {}; var labels := {}; var pick := {}
	for key in place_rows:
		var pr: Dictionary = place_rows[key]
		var ok: bool = pr["row"]["available"]
		var strength: float = clampf(float(pr["est"].get("gain", 0.0)) / best, 0.15, 1.0) if best > 0.01 else 0.7
		var col: Color = Color("#d4e8bd").lerp(Color("#2e7d1f"), strength) if ok else Color("#8c8273")
		var short: String = BuildMenu.yield_text(placing, pr["est"], true)[0] if ok else _short_reason(pr["row"]["reason"])
		if by_works:
			pick[key] = {"ok": ok, "color": col, "label": short, "gain": float(pr["est"].get("gain", -1.0))}
			var bz: String = pr["row"]["bezirk"]
			if ok or not colors.has(bz): colors[bz] = Color("#cfe3b8") if ok else Color("#8c8273")
		else:
			colors[key] = col; labels[key] = short
	var ranked := pick.keys().filter(func(k): return pick[k]["ok"])
	ranked.sort_custom(func(a, b): return pick[a]["gain"] > pick[b]["gain"])
	for k in ranked.slice(0, 5): pick[k]["top"] = true
	map_view.set_highlight(colors, labels)
	map_view.set_works_pick(pick)
	_update_placement()


static func _short_reason(reason: String) -> String:
	if reason.begins_with("Too many"): return "4 projects"
	if reason.begins_with("Already"): return "under way"
	if reason.begins_with("No deposit"): return "no deposit"
	return reason.to_lower()


## The banner: what is being placed, and for the place under the mouse its cost, what it brings, or why not.
func _update_placement() -> void:
	if placement_bar == null: return
	for c in placement_bar.get_children(): c.queue_free()
	_at(placement_bar, BuildMenu.entry_icon(placing, 56), Vector2(16, 22), Vector2(56, 56))
	var t := T.head("Place: " + placing["name"], 19, T.BAND); t.clip_text = true
	_at(placement_bar, t, Vector2(86, 10), Vector2(560, 26))
	var by_works: bool = placing.get("per_works", false)
	var hover: Dictionary = place_rows.get(placement_hover, {})
	if hover.is_empty():
		var n := 0
		for k in place_rows: if place_rows[k]["row"]["available"]: n += 1
		_at(placement_bar, T.label("%d places possible · darker green = brings more · Esc or click the card again to stop" % n, 14, T.MUTED), Vector2(86, 40), Vector2(560, 20))
		_at(placement_bar, T.label("Point at a %s to see its cost and what it brings." % ("works" if by_works else "Bezirk"), 14, T.INK_SOFT), Vector2(86, 64), Vector2(560, 20))
		return
	var r: Dictionary = hover["row"]
	var est: Dictionary = hover["est"]
	var name_line: String = "%s · %s" % [r["name"], r["bezirk_name"]] if by_works else r["name"]
	if not r["available"]:
		_at(placement_bar, T.label_bold(name_line, 15), Vector2(86, 40), Vector2(560, 20))
		_at(placement_bar, T.label("Not possible: " + r["reason"], 14, T.BAD), Vector2(86, 64), Vector2(560, 20))
		return
	var cost: float = est.get("cost", 0.0)
	var years: int = int(r.get("years", placing["years"]))
	var price := "free – machines from the stockpile" if cost <= 0.0 else "%.2f bn M over %d year%s (%.2f a year from the fund)" % [cost, years, "" if years == 1 else "s", cost / maxf(years, 1)]
	_at(placement_bar, T.label_bold("%s – %s" % [name_line, price], 15), Vector2(86, 40), Vector2(560, 20))
	var y: Array = BuildMenu.yield_text(placing, est)
	var yl := T.label_bold("Brings " + y[0] + " · click to build", 14, [T.BAD, T.MUTED, T.GOOD][y[1] + 1])
	_at(placement_bar, yl, Vector2(86, 64), Vector2(560, 20))


func _on_bezirk_hovered(bezirk_id: String) -> void:
	if placing.is_empty() or placing.get("per_works", false): return
	placement_hover = bezirk_id
	_update_placement()


func _on_works_hovered(works_id: String) -> void:
	if placing.is_empty(): return
	placement_hover = works_id
	_update_placement()


func _on_works_clicked(works_id: String) -> void:
	if placing.is_empty() or not placing.get("per_works", false): return
	_place({"factory": works_id}, game.work_def(works_id).get("name", works_id))


## Builds the picked building there; placing goes on, so several can be placed one after another.
func _place(target: Dictionary, where: String) -> void:
	var cmd := {"type": "build", "project": placing["project"]}
	cmd.merge(target)
	if placing.has("kombinat"): cmd["kombinat"] = placing["kombinat"]
	var r: Dictionary = game.execute(cmd)
	if not r["ok"]:
		notify("Not possible", str(r.get("error", "")), "bad"); return
	notify("%s started" % placing["name"], where, "good")
	refresh()


func open(id: String, page: String = "") -> void:
	bubble.visible = false
	close_machines()
	if build_menu != null: close_build_menu()
	for s in SCREENS:
		if s[0] == id and s[4] == "side":
			open_side(id, s, page)
			return
	close_screen()
	for s in SCREENS:
		if s[0] != id: continue
		var scr
		if s[2] != "":
			scr = load(s[2]).new()
		else:
			scr = PanelScreen.new(); scr.panel_script = load(s[3])
		scr.title = s[1]
		scr.setup(game, pol)
		scr.closed.connect(close_screen)
		screen_host.add_child(scr); open_screen = scr; dim.visible = true
		open_id = id; open_page = page
		if page != "": scr.show_page(page)
		else: open_page = scr.current
	_update_active()


## Side panels slide in next to the left bar; the map stays usable. Same button again closes.
func open_side(id: String, s: Array, page: String = "") -> void:
	close_screen(); close_machines()
	if build_menu != null: close_build_menu()
	var same: bool = side_id == id and (page == "" or side_panel.current == page)
	close_side()
	if same:
		_update_active(); return
	var scr = load(s[2]).new()
	scr.setup(game, pol)
	scr.closed.connect(close_side)
	add_child(scr); move_child(scr, info_host.get_index())
	side_panel = scr; side_id = id
	if page != "": scr.show_tab(page)
	_update_active()


func close_side() -> void:
	if side_panel != null:
		side_panel.slide_out(); side_panel = null
	side_id = ""
	_update_active()


func close_screen() -> void:
	var was_settings: bool = open_screen != null and open_screen.get_meta("settings", false)
	if open_screen != null:
		open_screen.queue_free(); open_screen = null
	open_id = ""; open_page = ""
	dim.visible = false
	if was_settings and menu_resume > 0:
		clock.set_speed(int(app.Settings.get_value("resume_speed")))
		menu_resume = 0
	_update_active()


## Menu & settings: centred, pauses the game, resumes on close.
func open_settings() -> void:
	if open_screen != null and open_screen.get_meta("settings", false):
		close_screen(); return
	close_screen(); close_side()
	menu_resume = clock.speed
	clock.set_speed(0)
	var scr = load("res://ui/game/screens/settings_screen.gd").new()
	scr.app = app
	scr.setup(game, pol)
	scr.set_meta("settings", true)
	scr.closed.connect(close_screen)
	screen_host.add_child(scr); open_screen = scr; dim.visible = true


func _update_active() -> void:
	for e in LEFT_BAR:
		var on := false
		if e[2] == side_id and side_panel != null: on = true
		if e[2] == open_id and open_screen != null:
			var pg: String = open_screen.current if "current" in open_screen else ""
			on = e[3] == pg or (e[3] == "" and not _page_claimed(e[2], pg))
		left_buttons[e[0]].active = on


## True if another left-bar button owns this page (e.g. foreign/military belongs to Defence).
func _page_claimed(screen: String, page: String) -> bool:
	for e in LEFT_BAR:
		if e[2] == screen and e[3] != "" and e[3] == page: return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	var menu_open: bool = open_screen != null and open_screen.get_meta("settings", false)
	if event is InputEventKey and event.pressed and not event.echo and not menu_open:
		match event.keycode:
			KEY_SPACE: clock.toggle_pause(); get_viewport().set_input_as_handled(); return
			KEY_1: clock.set_speed(1); return
			KEY_2: clock.set_speed(2); return
			KEY_3: clock.set_speed(3); return
	if event.is_action_pressed("ui_cancel"):
		if not placing.is_empty(): end_placement()
		elif open_screen != null: close_screen()
		elif machines_menu != null: close_machines()
		elif info_window != null: close_info()
		elif build_menu != null: close_build_menu()
		elif side_panel != null: close_side()
		else: open_settings()


# ======================= data helpers =======================
## Latest weekly estimate on top of last year's values.
func _cur() -> Dictionary:
	var cur: Dictionary = game.macro().duplicate()
	var w: Array = game.weekly()
	if w.size() > 0: cur.merge(w[-1], true)
	return cur


## Plan fulfilment of the running year: weekly national income against the plan path at the
## same point of the year (the weekly sample moves from last year's value toward the projection).
func _plan() -> float:
	var ni := float(_cur().get("NI", 0.0))
	var t := float(game.year() - 1970) + float(clock.date()["progress"])
	var target := 109.47 * pow(1.0 + float(game.reg.params["plan_g"]), t)
	return ni / target if target > 0.0 else 1.0


func _demands() -> int:
	var n := 0
	for f in pol.st()["factions"]:
		if not pol.st()["factions"][f]["demand"].is_empty(): n += 1
	return n


func _works_short() -> int:
	var n := 0
	for k in game.kombinate():
		for s in k["sites"]:
			if s["shortfall"] > 0.001: n += 1
	return n


func date_long() -> String:
	var d: Dictionary = clock.date()
	return "%d %s %d" % [d["day"], MONTHS[d["month"] - 1], d["year"]]


# ======================= refresh =======================
func _update_clock() -> void:
	date_label.text = date_long()
	date_ticks.queue_redraw()
	clock_box.queue_redraw()


## weekly: called by the weekly sample – open windows under the mouse wait until the mouse
## leaves them, so their tooltips stay readable while time runs (commands refresh at once).
func refresh(weekly: bool = false) -> void:
	var cur := _cur()
	var m: Dictionary = game.macro()
	# state budget: this year's balance (estimate); gold = surplus, red = deficit (scale: 10 % of revenue)
	var bal := float(cur.get("Bal", 0.0)); var rev := maxf(float(cur.get("Rev", 60.0)), 1.0)
	budget["value"].text = "%s bn" % (T.money(bal) if bal >= 0.0 else "−" + T.money(-bal))
	budget["bar"].kind = "gold" if bal >= 0.0 else "red"
	budget["bar"].value = absf(bal) / (0.1 * rev)
	var dbal := bal - float(m.get("Bal", 0.0))
	budget["delta"].text = T.signed(dbal)
	budget["delta"].add_theme_color_override("font_color", T.GOOD if dbal >= 0.0 else T.BAD)
	stat_boxes["Bal"].tooltip_text = "State budget: balance this year (estimate) %s bn M\nLast year: %s bn M\nGold bar = surplus, red bar = deficit (full bar = 10 %% of revenue)" % [T.signed(bal), T.signed(float(m.get("Bal", 0.0)))]
	# Western debt: red bar = share of the credit-freeze limit (debt ratio 1.5)
	var d := float(cur.get("D", 0.0)); var dq := float(cur.get("DQ", 0.0))
	debt["value"].text = "%s bn" % T.money(d)
	debt["bar"].kind = "red"; debt["bar"].value = dq / 1.5
	var dd := d - float(m.get("D", 0.0))
	debt["delta"].text = T.signed(dd)
	debt["delta"].add_theme_color_override("font_color", T.BAD if dd > 0.0005 else T.GOOD)
	stat_boxes["D"].tooltip_text = "Western debt %s bn VM (%s this year)\nRed bar = debt ratio %.2f of the credit freeze at 1.50" % [T.money(d), T.signed(dd), dq]
	mood_label.text = "%.0f %%" % float(cur.get("Z", 0.0))
	stat_boxes["Z"].tooltip_text = "Mood of the population %.0f / 100 (loyalty %.0f)\nUnrest risk below 35" % [float(cur.get("Z", 0.0)), float(cur.get("Loy", 0.0))]
	stat_boxes["date"].tooltip_text = "Progress of the current year – the economy is settled on 31 December\nStatus: %s" % m["status"]
	ni_label.text = "%s bn" % T.money(float(cur.get("NI", 0.0)))
	var g := float(cur.get("g", 0.0)) * 100.0
	ni_delta.text = "%s %%" % T.signed(g)
	ni_delta.add_theme_color_override("font_color", T.GOOD if g >= 0.0 else T.BAD)
	stat_boxes["NI"].tooltip_text = "National income %s bn M, growth %s %% (estimate for this year)" % [T.money(float(cur.get("NI", 0.0))), T.signed(g)]
	plan_label.text = "%.1f %%" % (_plan() * 100.0)
	plan_label.add_theme_color_override("font_color", T.INK if _plan() >= 1.0 else T.BAD)
	stat_boxes["PE"].tooltip_text = "Plan fulfilment: national income against the plan path (+%.1f %% a year)" % (float(game.reg.params["plan_g"]) * 100.0)
	moscow_label.text = "%.0f" % float(cur.get("MB", 0.0))
	stat_boxes["MB"].tooltip_text = "Relations with Moscow (0–100)"
	pb_label.text = "%.0f" % float(cur.get("PB", 0.0))
	stat_boxes["PB"].tooltip_text = "Your backing in the Politbüro (political capital, 0–100)"
	_update_clock()
	# badges
	var dem := _demands()
	var plot := 1 if pol.rival.showdown_pending() else 0
	left_buttons["politburo"].badge = str(dem + plot) if dem + plot > 0 else ""
	var short := _works_short()
	left_buttons["kombinate"].badge = str(short) if short > 0 else ""
	left_buttons["defence"].badge = "1" if float(cur.get("tension", 0.0)) >= 70.0 else ""
	left_buttons["trade"].badge = "1" if dq >= 1.5 else ""
	_update_hints()
	# map modes
	for i in mode_buttons.size(): mode_buttons[i].active = map_view.mode_id in MAP_BUTTONS[i][2]
	map_view.refresh()
	var md: Dictionary = map_view.mode_data
	mode_title.text = "Map: " + MODE_TITLES.get(map_view.mode_id, md.get("name", ""))
	mode_title.tooltip_text = mode_title.text
	mode_info.tooltip_text = mode_title.text + "\n" + T.Help.MAP_MODES.get(map_view.mode_id, "")
	legend.set_legend(md["legend"])
	_update_active()
	if not placing.is_empty() and not weekly: _compute_placement()
	for w in [open_screen, side_panel, info_window, build_menu, machines_menu]:
		if w == null or not w.visible: continue
		if weekly and _under_mouse(w): w.set_meta("stale", true)
		else: w.set_meta("stale", false); w.refresh()


func _process(_delta: float) -> void:
	for w in [open_screen, side_panel, info_window, build_menu, machines_menu]:
		if w != null and w.get_meta("stale", false) and not _under_mouse(w):
			w.set_meta("stale", false); w.refresh()


func _under_mouse(w: Control) -> bool:
	return is_instance_valid(w) and w.is_visible_in_tree() and w.get_global_rect().has_point(w.get_global_mouse_position())
