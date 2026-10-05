extends Control
## Event pop-up in the middle of the screen: red title band with date, picture area (for art),
## text and one big button per option with its effects. Events queue up; the game clock is
## paused while a pop-up is open (see game_main.gd).

signal chosen(event: Dictionary, option: int)
signal all_closed()

const T := preload("res://ui/game/game_theme.gd")
const Events := preload("res://core/events.gd")
const RaceW := preload("res://ui/game/proto/race_widgets.gd")

var queue := []
var panel: PanelContainer
var _paper: StyleBox          # the normal paper frame (a proclamation swaps in the booklet cover)


func setup() -> void:
	theme = T.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.5); add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new(); add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel = PanelContainer.new(); panel.custom_minimum_size = Vector2(660, 0); center.add_child(panel)
	var sb := T.paper_box(0)
	_paper = sb
	panel.add_theme_stylebox_override("panel", sb)


func push(e: Dictionary, date: String) -> void:
	queue.append([e, date])
	if not visible: _show_next()


func _show_next() -> void:
	for c in panel.get_children(): c.queue_free()
	if queue.is_empty():
		visible = false; all_closed.emit(); return
	var item: Array = queue.pop_front()
	var e: Dictionary = item[0]
	visible = true
	panel.custom_minimum_size = Vector2(660, 0)
	panel.add_theme_stylebox_override("panel", _paper)
	if e.has("ceremony"):
		_proclamation(e)
		return
	if e.has("olympics"):
		_olympics(e, item[1])
		return
	var outer := VBoxContainer.new(); outer.add_theme_constant_override("separation", 0); panel.add_child(outer)
	outer.add_child(T.title_band(e["title"], e.get("icon", "politburo"), item[1]))
	var pad := MarginContainer.new(); outer.add_child(pad)
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 20)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 14); pad.add_child(v)
	var art := PanelContainer.new(); art.custom_minimum_size = Vector2(620, 180)
	art.add_theme_stylebox_override("panel", T.field(Color("#e6d9bd"), T.PAPER_LINE, 10, 10)); v.add_child(art)
	var art_label := T.label("[ illustration: %s ]" % e["id"], 12, T.MUTED); art.add_child(art_label)
	var txt := T.rich(e["text"], 16); txt.custom_minimum_size.x = 620; v.add_child(txt)
	for i in e["options"].size():
		var o: Dictionary = e["options"][i]
		var b := Button.new(); b.custom_minimum_size = Vector2(620, 76)
		b.pressed.connect(_choose.bind(e, i)); v.add_child(b)
		var inner := VBoxContainer.new(); inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_theme_constant_override("separation", 2)
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); inner.offset_left = 16; inner.offset_top = 10; b.add_child(inner)
		var l := T.label(o["text"], 17); l.add_theme_font_override("font", T.font("bold")); l.mouse_filter = Control.MOUSE_FILTER_IGNORE; inner.add_child(l)
		var fx := T.rich(Events.effect_text(o["effects"]), 13); fx.mouse_filter = Control.MOUSE_FILTER_IGNORE; inner.add_child(fx)


func _choose(e: Dictionary, i: int) -> void:
	chosen.emit(e, i)
	_show_next()


const INK_PRINT := Color("#2b2620")


func _serif(text: String, size: int, bold := false, col: Color = INK_PRINT) -> Label:
	var l := T.label(text, size, col); l.add_theme_font_override("font", T.font("serif_bold" if bold else "serif"))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## A law proclaimed: the popup becomes the cover of a Volkskammer booklet (art/ui/proclamation_cover.png,
## retouched from the photo art/ui/volkskammer.jpg). The text sits where the booklet's title was printed.
## Fields of e: law_title, law_text, law_note, votes, date (set by game_main._proclaim).
func _proclamation(e: Dictionary) -> void:
	const W := 560.0
	var k := W / 630.0                                  # cover pixels → screen
	panel.custom_minimum_size = Vector2(W, 928.0 * k)
	var cover := StyleBoxTexture.new(); cover.texture = T.ui_tex("proclamation_cover")
	panel.add_theme_stylebox_override("panel", cover)
	var m := MarginContainer.new(); panel.add_child(m)
	m.add_theme_constant_override("margin_left", int(238.0 * k)); m.add_theme_constant_override("margin_top", int(318.0 * k))
	m.add_theme_constant_override("margin_right", int(36.0 * k)); m.add_theme_constant_override("margin_bottom", int(44.0 * k))
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 4); m.add_child(col)
	for line in ["GESETZBLATT", "DER DEUTSCHEN", "DEMOKRATISCHEN", "REPUBLIK"]:
		var l := _serif(line, 21); l.autowrap_mode = TextServer.AUTOWRAP_OFF
		var fv := FontVariation.new(); fv.base_font = T.font("serif"); fv.spacing_glyph = 2   # the booklet's wide capitals
		l.add_theme_font_override("font", fv)
		l.add_theme_constant_override("line_spacing", 0); col.add_child(l)
	col.add_child(_gap(10))
	col.add_child(_serif(str(e.get("date", "")).to_upper(), 12, false, Color("#6b5b45")))
	col.add_child(_gap(18))
	col.add_child(_serif(str(e.get("law_title", "")), 20, true))
	col.add_child(_serif(str(e.get("law_text", "")), 14))
	if str(e.get("law_note", "")) != "": col.add_child(_serif(str(e["law_note"]), 13, false, Color("#6b5b45")))
	col.add_child(_gap(6))
	col.add_child(_serif(str(e.get("votes", "")), 12, false, Color("#6b5b45")))
	var sp := Control.new(); sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; col.add_child(sp)
	# the seal sits in a plain Control so it can be tilted (containers would reset the rotation)
	var holder := Control.new(); holder.custom_minimum_size = Vector2(0, 80); col.add_child(holder)
	var seal := T.label("IN KRAFT", 30, T.BAD); seal.add_theme_font_override("font", T.font("head"))
	seal.add_theme_stylebox_override("normal", T.field(Color(T.BAD, 0.04), T.BAD, 18, 4))
	seal.position = Vector2(-120, 8); seal.rotation_degrees = -9; seal.modulate = Color(1, 1, 1, 0.85)
	holder.add_child(seal)
	for i in e["options"].size():
		var b := T.action_button(e["options"][i]["text"], _choose.bind(e, i), true, 0, 44)
		var h := HBoxContainer.new(); h.alignment = BoxContainer.ALIGNMENT_END; col.add_child(h); h.add_child(b)


## Olympic results: a stamp with our place, three big medals counting up, the top five with flags.
## Fields of e (set by game_main._games_popup): title, stamp, rank, gdr [g, s, b], rows [[short, flag, [g, s, b], ours]], note.
func _olympics(e: Dictionary, date: String) -> void:
	var outer := VBoxContainer.new(); outer.add_theme_constant_override("separation", 0); panel.add_child(outer)
	outer.add_child(T.title_band(e["title"], "trophy", date))
	var pad := MarginContainer.new(); outer.add_child(pad)
	for side in ["left", "right", "top", "bottom"]: pad.add_theme_constant_override("margin_" + side, 20)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 12); pad.add_child(v)
	var rank: int = int(e["rank"])
	var sh := HBoxContainer.new(); sh.alignment = BoxContainer.ALIGNMENT_CENTER; sh.add_theme_constant_override("separation", 14); v.add_child(sh)
	if rank > 0: sh.add_child(RaceW.medal(rank, 64, "#%d" % rank))
	var st := T.head(e["stamp"], 30, RaceW.GDR_COL if rank > 0 else T.MUTED); sh.add_child(st)
	var mh := HBoxContainer.new(); mh.alignment = BoxContainer.ALIGNMENT_CENTER; mh.add_theme_constant_override("separation", 34); v.add_child(mh)
	var names := ["GOLD", "SILVER", "BRONZE"]
	for k in 3:
		var col := VBoxContainer.new(); col.alignment = BoxContainer.ALIGNMENT_CENTER; mh.add_child(col)
		var md := RaceW.medal(k + 1, 96, " "); col.add_child(md)
		var n := RaceW.count_up("%d", float(e["gdr"][k]), 30, T.INK); n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		md.add_child(n); n.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var cap := T.label_bold(names[k], 12, T.MUTED); cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; col.add_child(cap)
	var tb := VBoxContainer.new(); tb.add_theme_constant_override("separation", 3); v.add_child(tb)
	for i in e["rows"].size():
		var r: Array = e["rows"][i]
		var pc := PanelContainer.new(); tb.add_child(pc)
		var sb := StyleBoxFlat.new(); sb.bg_color = Color(RaceW.GDR_COL, 0.13) if r[3] else Color(0, 0, 0, 0); sb.set_content_margin_all(3)
		pc.add_theme_stylebox_override("panel", sb)
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); pc.add_child(h)
		var nl := T.label_bold("%d" % (i + 1), 15, T.MUTED); nl.custom_minimum_size.x = 22; h.add_child(nl)
		var fl := RaceW.flag(r[1], 30, 19); fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(fl)
		var nm := T.label_bold(r[0], 16, RaceW.GDR_COL if r[3] else T.INK); nm.custom_minimum_size.x = 150; h.add_child(nm)
		for k in 3: h.add_child(RaceW.medal(k + 1, 28, str(r[2][k])))
	if str(e.get("note", "")) != "": v.add_child(T.rich(e["note"], 14))
	var hb := HBoxContainer.new(); hb.alignment = BoxContainer.ALIGNMENT_CENTER; hb.add_theme_constant_override("separation", 14); v.add_child(hb)
	for i in e["options"].size():
		hb.add_child(T.action_button(e["options"][i]["text"], _choose.bind(e, i), i == 0, 0, 44))


func _gap(hgt: float) -> Control:
	var c := Control.new(); c.custom_minimum_size.y = hgt
	return c
