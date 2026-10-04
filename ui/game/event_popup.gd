extends Control
## Event pop-up in the middle of the screen: red title band with date, picture area (for art),
## text and one big button per option with its effects. Events queue up; the game clock is
## paused while a pop-up is open (see game_main.gd).

signal chosen(event: Dictionary, option: int)
signal all_closed()

const T := preload("res://ui/game/game_theme.gd")
const Events := preload("res://core/events.gd")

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
	if e.has("newspaper"):
		_newspaper(e, item[1])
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


## Press review: the same day in Neues Deutschland and in BILD, side by side (fields: papers {nd, bild}, text).
func _newspaper(e: Dictionary, date: String) -> void:
	panel.custom_minimum_size = Vector2(760, 0)
	var outer := VBoxContainer.new(); outer.add_theme_constant_override("separation", 0); panel.add_child(outer)
	outer.add_child(T.title_band(e["title"], "foreign", date))
	var pad := MarginContainer.new(); outer.add_child(pad)
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 20)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 14); pad.add_child(v)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 16); v.add_child(row)
	# Neues Deutschland: grey newsprint, sober serif, the party's red masthead
	var nd := PanelContainer.new(); nd.custom_minimum_size = Vector2(352, 230)
	nd.add_theme_stylebox_override("panel", T.field(Color("#ece6d6"), Color("#9c9480"), 0, 14)); row.add_child(nd)
	var ndv := VBoxContainer.new(); ndv.add_theme_constant_override("separation", 6); nd.add_child(_margin(ndv, 12))
	var mast := _serif("Neues Deutschland", 30, true, Color("#a3201a")); mast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; ndv.add_child(mast)
	var sub := _serif("ORGAN DES ZENTRALKOMITEES DER SOZIALISTISCHEN EINHEITSPARTEI DEUTSCHLANDS", 9); sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ndv.add_child(sub)
	var r1 := ColorRect.new(); r1.color = INK_PRINT; r1.custom_minimum_size.y = 2; ndv.add_child(r1)
	ndv.add_child(_serif(e["papers"]["nd"], 22, true))
	# BILD: white paper, the red block, shouting capitals
	var bd := PanelContainer.new(); bd.custom_minimum_size = Vector2(352, 230)
	bd.add_theme_stylebox_override("panel", T.field(Color("#fbfaf6"), Color("#b5b0a4"), 0, 14)); row.add_child(bd)
	var bdv := VBoxContainer.new(); bdv.add_theme_constant_override("separation", 8); bd.add_child(_margin(bdv, 12))
	var logo := Label.new(); logo.text = "BILD"; logo.add_theme_font_override("font", T.font("head")); logo.add_theme_font_size_override("font_size", 34)
	logo.add_theme_color_override("font_color", Color.WHITE); logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo.add_theme_stylebox_override("normal", T.field(Color("#d8121b"), Color("#d8121b"), 0, 2)); logo.custom_minimum_size = Vector2(110, 0)
	var lr := HBoxContainer.new(); lr.add_child(logo); bdv.add_child(lr)
	var bh := Label.new(); bh.text = str(e["papers"]["bild"]).to_upper(); bh.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bh.add_theme_font_override("font", T.font("head")); bh.add_theme_font_size_override("font_size", 26); bh.add_theme_color_override("font_color", Color("#111111"))
	bdv.add_child(bh)
	var txt := T.rich(e["text"], 14); txt.custom_minimum_size.x = 720; v.add_child(txt)
	var b := T.action_button(e["options"][0]["text"], _choose.bind(e, 0), true, 0, 44)
	var h := HBoxContainer.new(); h.alignment = BoxContainer.ALIGNMENT_END; v.add_child(h); h.add_child(b)


func _margin(c: Control, px: int) -> MarginContainer:
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]: m.add_theme_constant_override("margin_" + side, px)
	m.add_child(c)
	return m


func _gap(hgt: float) -> Control:
	var c := Control.new(); c.custom_minimum_size.y = hgt
	return c
