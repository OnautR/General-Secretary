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
	var outer := VBoxContainer.new(); outer.add_theme_constant_override("separation", 0); panel.add_child(outer)
	outer.add_child(T.title_band(e["title"], e.get("icon", "politburo"), item[1]))
	var pad := MarginContainer.new(); outer.add_child(pad)
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 20)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 14); pad.add_child(v)
	var art := PanelContainer.new(); art.custom_minimum_size = Vector2(620, 180)
	art.add_theme_stylebox_override("panel", T.field(Color("#e6d9bd"), T.PAPER_LINE, 10, 10)); v.add_child(art)
	if e.has("ceremony"):
		_proclamation(v, art, e)
		return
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


## A law proclaimed: the Volkskammer booklet next to a Gesetzblatt page, a tilted seal, and the button.
## Fields of e: law_title, law_text, law_note, votes, date (set by game_main._proclaim).
func _proclamation(v: VBoxContainer, art: PanelContainer, e: Dictionary) -> void:
	art.queue_free()
	var page := PanelContainer.new()
	page.add_theme_stylebox_override("panel", T.field(Color("#f1e8d2"), Color("#c9b98f"), 22, 20))
	v.add_child(page)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 26); page.add_child(row)
	var book := TextureRect.new(); book.texture = T.ui_tex("volkskammer")
	book.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; book.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	book.custom_minimum_size = Vector2(232, 331); book.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(book)
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 8); col.custom_minimum_size.x = 340; row.add_child(col)
	col.add_child(_serif("GESETZBLATT", 26))
	col.add_child(_serif("DER DEUTSCHEN DEMOKRATISCHEN REPUBLIK", 13))
	col.add_child(_serif(str(e.get("date", "")), 13, false, Color("#6b5b45")))
	var rule := ColorRect.new(); rule.color = INK_PRINT; rule.custom_minimum_size = Vector2(0, 2); col.add_child(rule)
	col.add_child(_serif(str(e.get("law_title", "")), 21, true))
	col.add_child(_serif(str(e.get("law_text", "")), 14))
	if str(e.get("law_note", "")) != "": col.add_child(_serif(str(e["law_note"]), 13, false, Color("#6b5b45")))
	var sp := Control.new(); sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; col.add_child(sp)
	col.add_child(_serif(str(e.get("votes", "")), 12, false, Color("#6b5b45")))
	# the seal sits in a plain Control so it can be tilted (containers would reset the rotation)
	var holder := Control.new(); holder.custom_minimum_size = Vector2(0, 74); col.add_child(holder)
	var seal := T.label("IN KRAFT", 30, T.BAD); seal.add_theme_font_override("font", T.font("head"))
	seal.add_theme_stylebox_override("normal", T.field(Color(T.BAD, 0.05), T.BAD, 18, 4))
	seal.position = Vector2(150, 10); seal.rotation_degrees = -9; seal.modulate = Color(1, 1, 1, 0.9)
	holder.add_child(seal)
	for i in e["options"].size():
		var b := T.action_button(e["options"][i]["text"], _choose.bind(e, i), true, 0, 46)
		var h := HBoxContainer.new(); h.alignment = BoxContainer.ALIGNMENT_CENTER; v.add_child(h); h.add_child(b)
