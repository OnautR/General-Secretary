extends Panel
## Info window of the prototype ("Fenster"): 560 px paper panel, dark red title band,
## tab row with a « back button, content drawn with absolute positions like the prototype.
## Subclasses implement build_content(y) and set `tab_names`.

signal closed

const T := preload("res://ui/game/game_theme.gd")
const PaperBox := preload("res://ui/game/proto/paper_box.gd")
const ProtoBar := preload("res://ui/game/proto/proto_bar.gd")
const W := 560.0

var hud
var game
var title := ""
var tab_names: Array = []
var tab := 0
var back: Callable = Callable()
var body: Control


func _init() -> void:
	add_theme_stylebox_override("panel", PaperBox.new(0))
	mouse_filter = Control.MOUSE_FILTER_STOP


func base_setup(h, window_title: String, back_cb: Callable = Callable()) -> void:
	hud = h; game = h.game; title = window_title; back = back_cb
	size = Vector2(W, 568); custom_minimum_size = size
	refresh()


func refresh() -> void:
	for c in get_children(): c.queue_free()
	var band := T.title_band(title)
	band.get_child(0).add_child(T.close_button(func(): closed.emit()))
	at(self, band, Vector2(8, 8), Vector2(544, 44))
	var y := 64.0
	if tab_names.size() > 0 or back.is_valid():
		var bk := Button.new(); bk.text = "«"; bk.disabled = not back.is_valid(); bk.focus_mode = Control.FOCUS_NONE
		bk.add_theme_stylebox_override("normal", T.field(T.PAPER, T.PAPER_LINE, 0, 0))
		bk.add_theme_stylebox_override("hover", T.field(Color("#f6ecd9"), T.GOLD, 0, 0))
		bk.add_theme_stylebox_override("disabled", T.field(T.PAPER, T.PAPER_LINE, 0, 0))
		bk.add_theme_font_override("font", T.font("bold")); bk.add_theme_font_size_override("font_size", 22)
		bk.add_theme_color_override("font_color", T.MUTED); bk.add_theme_color_override("font_disabled_color", Color("#b9ab90"))
		bk.tooltip_text = "Back"
		bk.pressed.connect(func(): if back.is_valid(): back.call())
		at(self, bk, Vector2(16, 64), Vector2(56, 44))
		for i in tab_names.size():
			var b := Button.new(); b.text = tab_names[i]; b.focus_mode = Control.FOCUS_NONE
			var on := i == tab
			b.add_theme_stylebox_override("normal", T.field(T.GOLD_FILL if on else T.PAPER_DARK, T.GOLD if on else T.PAPER_LINE, 6, 0))
			b.add_theme_stylebox_override("hover", T.field(T.GOLD_FILL if on else Color("#fbf1dc"), T.GOLD, 6, 0))
			b.add_theme_font_override("font", T.font("bold" if on else "body")); b.add_theme_font_size_override("font_size", 15)
			b.add_theme_color_override("font_color", T.INK if on else T.FADED); b.add_theme_color_override("font_hover_color", T.INK)
			b.pressed.connect(func(): tab = i; refresh())
			at(self, b, Vector2(78 + i * 116, 64), Vector2(112, 34))
		y = 125.0
	var h := build_content(y)
	size.y = maxf(h, 200.0); custom_minimum_size.y = size.y


## Override: add the content below y, return the window height.
func build_content(y: float) -> float:
	return y


# ---------------- building blocks (prototype measures) ----------------
func at(parent: Control, c: Control, pos: Vector2, sz: Vector2 = Vector2.ZERO) -> Control:
	parent.add_child(c); c.position = pos
	if sz != Vector2.ZERO: c.custom_minimum_size = sz; c.size = sz
	return c


func icon(name: String, s: float, pos: Vector2) -> TextureRect:
	var plain := name.begins_with("side_") or name in ["confirm", "plan_disc", "plattenbau_tile", "money_m", "warning", "national_income"]
	var k := 1.0 if plain else 544.0 / 512.0
	var t := T.ui_icon(name, s * k)
	return at(self, t, pos - Vector2.ONE * (s * k - s) * 0.5, Vector2(s * k, s * k))


func field(text: String, pos: Vector2, sz: Vector2, gold: bool = false, color: Color = T.INK, bold: bool = false, align := HORIZONTAL_ALIGNMENT_RIGHT, fs: int = 14) -> Label:
	var l := T.label(text, fs, color)
	l.add_theme_stylebox_override("normal", T.field(T.GOLD_FILL if gold else T.PAPER_DARK, T.GOLD if gold else T.PAPER_LINE, 10, 0))
	if bold: l.add_theme_font_override("font", T.font("bold"))
	l.horizontal_alignment = align; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; l.clip_text = true
	return at(self, l, pos, sz)


func caption(text: String, pos: Vector2, w: float = 194.0, align := HORIZONTAL_ALIGNMENT_RIGHT) -> Label:
	var l := T.label(text, 16, T.ACCENT); l.horizontal_alignment = align; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return at(self, l, pos, Vector2(w, 36))


## One key-figure row (36 px, every other row tinted): red caption right-aligned, icon, value.
func key_row(y: float, i: int, text: String, icon_name: String) -> float:
	if i % 2 == 0:
		var bg := ColorRect.new(); bg.color = Color(201 / 255.0, 184 / 255.0, 147 / 255.0, 0.22); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		at(self, bg, Vector2(8, y), Vector2(544, 36))
	caption(text, Vector2(8, y))
	icon(icon_name, 26, Vector2(212, y + 5))
	return 248.0      # x where the value starts


func rule(y: float) -> void:
	var r := ColorRect.new(); r.color = T.RULE; r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	at(self, r, Vector2(8, y), Vector2(544, 1))


func text(t: String, pos: Vector2, fs: int = 13, color: Color = T.MUTED, w: float = 520.0) -> Label:
	var l := T.label(t, fs, color); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return at(self, l, pos, Vector2(w, 0))


## Striped construction progress bar of the prototype.
func progress(y: float, value: float, x: float = 20.0, w: float = 520.0) -> void:
	var c := Control.new(); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	at(self, c, Vector2(x, y), Vector2(w, 24))
	var font: Font = T.font("bold")
	c.draw.connect(func():
		c.draw_rect(Rect2(Vector2.ZERO, c.size), T.PAPER_DARK)
		var fw := (c.size.x - 2.0) * clampf(value, 0.0, 1.0)
		var x0 := -24.0
		while x0 < fw:
			var poly := PackedVector2Array([Vector2(x0, 23), Vector2(x0 + 5, 23), Vector2(x0 + 5 + 22, 1), Vector2(x0 + 22, 1)])
			var clip := Geometry2D.intersect_polygons(poly, PackedVector2Array([Vector2(1, 1), Vector2(1 + fw, 1), Vector2(1 + fw, 23), Vector2(1, 23)]))
			for q in clip: c.draw_colored_polygon(q, T.GOLD)
			x0 += 12.0
		c.draw_rect(Rect2(Vector2.ZERO, c.size), T.PAPER_LINE, false, 1.0)
		var s := "%.0f %%" % (value * 100.0)
		var tw := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		c.draw_string(font, Vector2((c.size.x - tw) * 0.5, 17), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, T.INK))


## ✓ button (confirm & close) of the prototype.
func confirm_button(pos: Vector2) -> Button:
	var b := Button.new(); b.focus_mode = Control.FOCUS_NONE; b.tooltip_text = "Done – close"
	b.add_theme_stylebox_override("normal", T.field(T.PAPER, T.PAPER_LINE, 0, 0))
	b.add_theme_stylebox_override("hover", T.field(Color("#f6ecd9"), T.GOLD, 0, 0))
	b.add_theme_stylebox_override("pressed", T.field(T.GOLD_FILL, T.GOLD, 0, 0))
	b.pressed.connect(func(): closed.emit())
	at(self, b, pos, Vector2(52, 52))
	var t := T.ui_icon("confirm", 42); at(b, t, Vector2(5, 5), Vector2(42, 42))
	return b


func run(cmd: Dictionary, ok_title: String, ok_text: String) -> void:
	var r: Dictionary = game.execute(cmd)
	if r["ok"]: hud.notify(ok_title, ok_text, "good")
	else: hud.notify("Not possible", str(r.get("error", "Failed.")), "bad")
	hud.refresh()
	refresh()
