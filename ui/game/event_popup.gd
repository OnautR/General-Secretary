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
	if e.has("ceremony"):                         # a law proclaimed: coat of arms and a red seal instead of a picture
		art.add_theme_stylebox_override("panel", T.field(Color("#efe3c4"), T.GOLD, 10, 10))
		var c := CenterContainer.new(); art.add_child(c)
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 26); c.add_child(h)
		var arms := TextureRect.new(); arms.texture = T.ui_tex("wappen"); arms.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		arms.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; arms.custom_minimum_size = Vector2(150, 150); h.add_child(arms)
		var seal := T.label("IN FORCE", 30, T.BAD); seal.add_theme_font_override("font", T.font("head"))
		seal.add_theme_stylebox_override("normal", T.field(Color(T.BAD, 0.06), T.BAD, 16, 6)); seal.rotation_degrees = -8
		seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(seal)
	else:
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
