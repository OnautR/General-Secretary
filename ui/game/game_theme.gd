extends RefCounted
## The look of the player UI: colours, fonts, icons and small building blocks.
## Style: Soviet-era poster / planning-office look – charcoal bars, paper panels, red title bands
## with a gold rim, Oswald headings in capitals, PT Sans body text, badge icons (game-icons.net).
## Artists: swap fonts/colours here or replace build() with a .tres theme; screens only use these helpers.

const PaperBox := preload("res://ui/game/proto/paper_box.gd")
const FieldBox := preload("res://ui/game/proto/field_box.gd")
const InfoDot := preload("res://ui/game/proto/info_dot.gd")
const Help := preload("res://ui/game/help.gd")

# Colour tokens of the UI prototype ("DDR Strategiespiel – UI Papier").
const PAPER := Color("#efe4cf")        # paper panels
const PAPER_DARK := Color("#f6ecd9")   # fields, secondary buttons, inactive tabs
const PAPER_LINE := Color("#cdbb99")   # field borders
const RULE := Color("#b49a70")         # thin section rules
const RIM := Color("#a88f66")          # paper panel rim
const INK := Color("#2b241c")
const INK_SOFT := Color("#3a2f24")
const MUTED := Color("#5a4f40")
const FADED := Color("#7b725f")        # inactive tab text
const ACCENT := Color("#b3261e")       # red captions / labels
const BAND := Color("#983a33")         # title bands
const ACCENT_DARK := Color("#6e2521")
const GOLD := Color("#e3a13a")         # active field border
const GOLD_FILL := Color("#fde3aa")    # active field / primary button
const CHARCOAL := Color("#2a241d")
const CHARCOAL_2 := Color("#3a342e")
const CREAM := Color("#fbf4e6")        # text on title bands
const GOOD := Color("#2f7d1f")         # gains always green
const BAD := Color("#b3261e")          # losses always red
const OK_SOFT := Color("#5a7a3a")      # "covered"
const WARN := Color("#b26a00")
const GOOD_COLORS := {"MACH": Color("#1c4f93"), "RAW": Color("#5d4033"), "CONS": Color("#c75a00"), "ARMS": Color("#4a5a2a"), "other": Color("#8d8577")}
const GOOD_NAMES := {"MACH": "Machines", "RAW": "Raw materials & energy", "CONS": "Consumer goods", "ARMS": "Arms", "other": "Other economy"}
const GOOD_ICONS := {"MACH": "good_MACH", "RAW": "good_RAW", "CONS": "good_CONS", "ARMS": "good_ARMS"}
const RESOURCE_ICONS := {"lignite": "lignite", "hard_coal": "hard_coal", "iron_ore": "iron_ore", "oil": "oil", "gas": "gas", "copper": "copper", "potash": "potash",
	"cotton": "cotton", "coffee": "coffee", "timber": "timber", "alumina": "alumina", "uranium": "uranium"}

static var _fonts := {}
static var _icons := {}


# ---------------- fonts ----------------
static func font(kind: String) -> Font:
	if _fonts.has(kind): return _fonts[kind]
	var f: Font
	match kind:
		"head":
			var v := FontVariation.new(); v.base_font = load("res://art/fonts/Oswald.ttf")
			v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
			f = v
		"bold": f = load("res://art/fonts/PTSans-Bold.ttf")
		"num": f = load("res://art/fonts/PTSansNarrow-Bold.ttf")
		_: f = load("res://art/fonts/PTSans-Regular.ttf")
	_fonts[kind] = f
	return f


# ---------------- theme ----------------
static func build() -> Theme:
	var th := Theme.new()
	th.default_font = font("body")
	th.default_font_size = 15
	th.set_stylebox("panel", "PanelContainer", paper_box())
	th.set_stylebox("panel", "Panel", paper_box())
	var btn := {"normal": field(PAPER_DARK, PAPER_LINE), "hover": field(Color("#fbf1dc"), GOLD), "pressed": field(GOLD_FILL, GOLD),
		"hover_pressed": field(GOLD_FILL, GOLD), "focus": StyleBoxEmpty.new(), "disabled": field(Color("#efe6d3"), Color("#ddd0b4"))}
	for state in btn:
		var sb: StyleBox = btn[state]
		if sb is StyleBoxEmpty: th.set_stylebox(state, "Button", sb); continue
		sb.content_margin_left = 12; sb.content_margin_right = 12; sb.content_margin_top = 6; sb.content_margin_bottom = 6
		th.set_stylebox(state, "Button", sb)
	th.set_font("font", "Button", font("body"))
	th.set_font_size("font_size", "Button", 15)
	th.set_color("font_color", "Button", MUTED)
	th.set_color("font_hover_color", "Button", INK)
	th.set_color("font_pressed_color", "Button", INK)
	th.set_color("font_hover_pressed_color", "Button", INK)
	th.set_color("font_focus_color", "Button", MUTED)
	th.set_color("font_disabled_color", "Button", Color("#b9ab90"))
	th.set_constant("h_separation", "Button", 8)
	th.set_color("font_color", "Label", INK)
	th.set_color("default_color", "RichTextLabel", INK)
	th.set_font("bold_font", "RichTextLabel", font("bold"))
	th.set_stylebox("background", "ProgressBar", trough())
	th.set_stylebox("fill", "ProgressBar", gloss(BAD))
	th.set_color("font_color", "ProgressBar", Color.TRANSPARENT)
	th.set_constant("separation", "VBoxContainer", 8)
	th.set_constant("separation", "HBoxContainer", 8)
	th.set_stylebox("separator", "HSeparator", _line(RULE))
	var tip := paper_box(); tip.set_content_margin_all(10); tip.content_margin_left = 14; tip.content_margin_right = 14
	th.set_stylebox("panel", "TooltipPanel", tip)
	th.set_color("font_color", "TooltipLabel", INK_SOFT)
	th.set_font_size("font_size", "TooltipLabel", 14)
	th.set_stylebox("normal", "LineEdit", field(PAPER_DARK, PAPER_LINE))
	th.set_stylebox("panel", "PopupMenu", paper_box())
	th.set_color("font_color", "PopupMenu", INK)
	for part in ["grabber", "grabber_highlight", "grabber_pressed"]:
		th.set_stylebox(part, "VScrollBar", _box(Color("#b49a70"), Color("#b49a70"), 0, 0, 3))
	th.set_stylebox("scroll", "VScrollBar", _box(Color(0, 0, 0, 0.06), Color(0, 0, 0, 0), 0, 0, 3))
	return th


## Field / tab / button box of the prototype (flat, 1.2 px border, top highlight).
static func field(bg: Color = PAPER_DARK, border: Color = PAPER_LINE, mx: float = 10.0, my: float = 3.0) -> StyleBox:
	return FieldBox.new(bg, border, mx, my)


## Sunken dark trough of the prototype bars.
static func trough() -> StyleBoxFlat:
	var s := _box(CHARCOAL, Color("#14100b"), 1, 0, 0)
	return s


## Glossy three-stop fill for ProgressBars (light top, colour, dark bottom).
static func gloss(c: Color) -> StyleBoxTexture:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([c.lightened(0.35), c, c.darkened(0.35)])
	var gt := GradientTexture2D.new(); gt.gradient = g; gt.width = 4; gt.height = 32
	gt.fill_from = Vector2(0, 0); gt.fill_to = Vector2(0, 1)
	var s := StyleBoxTexture.new(); s.texture = gt
	s.expand_margin_top = -1; s.expand_margin_bottom = -1; s.expand_margin_left = -1
	return s


static func _box(bg: Color, border: Color, bw: int, margin: int, radius: int = 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg; s.border_color = border; s.set_border_width_all(bw)
	s.set_content_margin_all(margin); s.set_corner_radius_all(radius)
	return s


static func _line(c: Color) -> StyleBoxLine:
	var s := StyleBoxLine.new(); s.color = c; s.thickness = 1; s.grow_begin = 0; s.grow_end = 0
	return s


## Paper panel (prototype): texture, ragged edge, hard shadow, rim.
static func paper_box(margin: float = 14.0) -> StyleBox:
	return PaperBox.new(margin)


## Kept for old callers: bars are paper now.
static func dark_box(margin: int = 10) -> StyleBox:
	return paper_box(margin)


# ---------------- icons ----------------
static func icon_texture(name: String) -> Texture2D:
	if not _icons.has(name):
		var path := "res://art/icons/%s.svg" % name
		_icons[name] = load(path) if ResourceLoader.exists(path) else null
	return _icons[name]


static func icon(name: String, size: int = 28) -> TextureRect:
	var t := TextureRect.new()
	t.texture = icon_texture(name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(size, size)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## Prototype picture (art/ui/<name>.png) or symbol (art/ui/icons/<name>.png).
## Symbols with an outline (game-icons) are drawn 544/512 larger, as in the prototype.
static func ui_tex(name: String) -> Texture2D:
	for p in ["res://art/ui/%s.png" % name, "res://art/ui/icons/%s.png" % name]:
		if ResourceLoader.exists(p): return load(p)
	return null


static func ui_icon(name: String, size: float = 28.0) -> TextureRect:
	var t := TextureRect.new(); t.texture = ui_tex(name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(size, size); t.size = Vector2(size, size)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## German-style number formatting is not used: the UI is English (1,234.5).
static func money(v: float, decimals: int = 1) -> String:
	return ("%." + str(decimals) + "f") % v


static func signed(v: float, decimals: int = 1) -> String:
	var t := ("%." + str(decimals) + "f") % absf(v)
	return ("+" if v >= 0.0 else "−") + t


## Quantity in a readable unit, never in fractions of a tonne: Mt → kt → t, bn m³ → mio m³, bn M → mio M.
static func qty(v: float, unit: String) -> String:
	var steps: Array = {"Mt": [["Mt", 1.0], ["kt", 1e3], ["t", 1e6]], "kt": [["kt", 1.0], ["t", 1e3]], "t": [["t", 1.0]],
		"bn m³": [["bn m³", 1.0], ["mio m³", 1e3]], "bn M": [["bn M", 1.0], ["mio M", 1e3]]}.get(unit, [[unit, 1.0]])
	var pick: Array = steps[-1]
	for st in steps:
		if absf(v) * float(st[1]) >= 1.0 - 1e-9: pick = st; break
	var x := v * float(pick[1])
	return (thousands(x) if pick[0] == "t" else nice(x)) + " " + pick[0]


## Money (bn) in million or billion: "138 mio XTR", "1.38 bn VM".
static func cash(v_bn: float, currency: String = "") -> String:
	var s := ("%s bn" % ("%.2f" % v_bn)) if absf(v_bn) >= 1.0 else "%s mio" % nice(v_bn * 1000.0)
	return s + ("" if currency == "" else " " + currency)


## Unit price (bn currency per unit of the good) per natural amount: per tonne, per 1,000 m³ of gas,
## or per 100 Mark of goods (the Devisenertragskennziffer: "31 VM per 100 M").
static func unit_price(p_bn: float, unit: String, currency: String) -> String:
	match unit:
		"Mt": return "%s %s/t" % [nice(p_bn * 1e3), currency]
		"kt": return "%s %s/t" % [nice(p_bn * 1e6), currency]
		"t": return "%s %s/t" % [nice(p_bn * 1e9), currency]
		"bn m³": return "%s %s/1,000 m³" % [nice(p_bn * 1e3), currency]
		"bn M": return "%s %s per 100 M" % [nice(p_bn * 100.0), currency]
	return "%s %s" % [nice(p_bn), currency]


## Pleasant number: whole above 10 (with thousands separators), one decimal below.
static func nice(x: float) -> String:
	if absf(x) >= 10.0: return thousands(x)
	if absf(x) < 0.05: return "0"
	return "%.1f" % x


static func thousands(v: float) -> String:
	var n := int(round(v)); var s := str(absi(n)); var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out; s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# ---------------- text ----------------
static func label(text: String, size: int = 15, color: Color = INK) -> Label:
	var l := Label.new(); l.text = text
	l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", color)
	return l


## Heading: Oswald, capitals.
static func head(text: String, size: int = 20, color: Color = ACCENT) -> Label:
	var l := label(text.to_upper(), size, color)
	l.add_theme_font_override("font", font("head"))
	return l


## Numbers: narrow bold.
static func num(text: String, size: int = 18, color: Color = INK) -> Label:
	var l := label(text, size, color)
	l.add_theme_font_override("font", font("num"))
	return l


static func rich(text: String = "", size: int = 15) -> RichTextLabel:
	var r := RichTextLabel.new(); r.bbcode_enabled = true; r.fit_content = true; r.scroll_active = false
	r.add_theme_font_size_override("normal_font_size", size); r.add_theme_font_size_override("bold_font_size", size)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r.text = text
	return r


# ---------------- controls ----------------
static func button(text: String, cb: Callable, min_w: int = 0, icon_name: String = "") -> Button:
	var b := Button.new(); b.text = text; b.pressed.connect(cb)
	if min_w > 0: b.custom_minimum_size.x = min_w
	if icon_name != "":
		b.icon = icon_texture(icon_name); b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 22)
	return b


static func bar(value: float, max_value: float = 100.0, color: Color = ACCENT, width: int = 140) -> ProgressBar:
	var p := ProgressBar.new(); p.max_value = max_value; p.value = value; p.show_percentage = false
	p.custom_minimum_size = Vector2(width, 12)
	p.add_theme_stylebox_override("fill", gloss(color))
	return p


## Primary (gold) or secondary (paper) action button of the prototype.
static func action_button(text: String, cb: Callable, primary: bool = false, w: int = 0, h: int = 44) -> Button:
	var b := button(text, cb, w)
	b.custom_minimum_size.y = h
	b.add_theme_font_size_override("font_size", 16)
	if primary:
		b.add_theme_font_override("font", font("bold"))
		b.add_theme_stylebox_override("normal", field(GOLD_FILL, GOLD))
		b.add_theme_stylebox_override("hover", field(Color("#ffeabf"), Color("#c9831c")))
		b.add_theme_color_override("font_color", INK)
	return b


static func hex(c: Color) -> String:
	return c.to_html(false)


## Statistic tile: optional icon, caption above, big number below. Hovering explains the figure:
## `tip`, or the caption's entry in help.gd (a small "i" after the caption marks it).
static func tile(caption: String, value: String, color: Color = INK, width: int = 120, icon_name: String = "", tip: String = "") -> PanelContainer:
	var p := PanelContainer.new(); p.custom_minimum_size.x = width
	p.add_theme_stylebox_override("panel", field(PAPER_DARK, PAPER_LINE, 10, 6))
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); p.add_child(h)
	if icon_name != "": h.add_child(icon(icon_name, 34))
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 0); h.add_child(v)
	if tip == "": tip = Help.term(caption)
	var ch := HBoxContainer.new(); ch.add_theme_constant_override("separation", 4); v.add_child(ch)
	ch.add_child(label(caption, 13, ACCENT))
	if tip != "":
		p.tooltip_text = caption + "\n" + tip
		var dot := info("", 13.0); dot.mouse_filter = Control.MOUSE_FILTER_IGNORE; ch.add_child(dot)
	v.add_child(label_bold(value, 20, color))
	return p


## The little "i": hover shows `tip` (after the tooltip delay).
static func info(tip: String, d: float = 16.0) -> Control:
	return InfoDot.new(tip, d)


## Makes a label (or any control) show `tip` on hover.
static func with_tip(c: Control, text: String) -> Control:
	c.tooltip_text = text
	if c.mouse_filter == Control.MOUSE_FILTER_IGNORE or c is Label: c.mouse_filter = Control.MOUSE_FILTER_STOP
	return c


static func label_bold(text: String, size: int = 15, color: Color = INK) -> Label:
	var l := label(text, size, color); l.add_theme_font_override("font", font("bold"))
	return l


## Card with a coloured stripe on the left (e.g. by good).
static func card(stripe: Color = ACCENT) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _box(PAPER_DARK, stripe, 0, 12, 0)
	sb.border_width_left = 4
	sb.shadow_color = Color(PAPER_LINE, 1.0); sb.shadow_size = 1
	p.add_theme_stylebox_override("panel", sb)
	return p


## Title band of every window (prototype): dark red, lighter top / darker bottom edge,
## Oswald capitals centred. Child 0 is an HBox: [spacer, title, subtitle, (close button added by caller)].
static func title_band(text: String, _icon_name: String = "", subtitle: String = "") -> PanelContainer:
	var p := PanelContainer.new(); p.custom_minimum_size.y = 44
	var sb := _box(BAND, BAND, 0, 0, 0)
	sb.border_width_top = 2; sb.border_width_bottom = 2
	sb.content_margin_left = 12; sb.content_margin_right = 6
	p.add_theme_stylebox_override("panel", sb)
	p.draw.connect(func():
		p.draw_rect(Rect2(0, 0, p.size.x, 2), Color("#b3524a"))
		p.draw_rect(Rect2(0, p.size.y - 2, p.size.x, 2), ACCENT_DARK))
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); p.add_child(h)
	var t := head(text, 22, CREAM); t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t.add_theme_constant_override("outline_size", 0)
	h.add_child(t)
	if subtitle != "": 
		var st := label(subtitle, 13, Color("#f0d9c8")); st.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; h.add_child(st)
	return p


## Section caption (prototype: red PT Sans) with a thin rule above.
## With `tip`, a small "i" after the caption explains the section.
static func section_head(text: String, tip_text: String = "") -> VBoxContainer:
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 6)
	var line := ColorRect.new(); line.color = RULE; line.custom_minimum_size = Vector2(0, 1); v.add_child(line)
	if tip_text == "":
		v.add_child(label(text, 16, ACCENT))
		return v
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6); v.add_child(h)
	h.add_child(label(text, 16, ACCENT))
	h.add_child(info(tip_text))
	return v


## Close button for title bands: cream ✕ without a box.
static func close_button(cb: Callable) -> Button:
	var b := Button.new(); b.text = "✕"; b.flat = true; b.pressed.connect(cb); b.custom_minimum_size = Vector2(36, 36)
	b.focus_mode = Control.FOCUS_NONE; b.tooltip_text = "Close (Esc)"
	for s in ["normal", "hover", "pressed", "focus", "hover_pressed"]: b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	for c in ["font_color", "font_focus_color"]: b.add_theme_color_override(c, CREAM)
	b.add_theme_color_override("font_hover_color", Color.WHITE); b.add_theme_color_override("font_pressed_color", Color("#f0d9c8"))
	b.add_theme_font_override("font", font("bold")); b.add_theme_font_size_override("font_size", 20)
	return b


## Kept for old callers: plain prototype button.
static func dark_button(b: Button, _font_kind: String = "head", _size: int = 15) -> Button:
	return b
