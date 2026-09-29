extends RefCounted
## Small helpers so the test bench panels stay short.

const GOOD := "2e7d32"
const BAD := "c62828"
const MUTED := "757575"


static func label(t: String, size: int = 14, color: Color = Color.BLACK) -> Label:
	var l := Label.new(); l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func button(t: String, cb: Callable) -> Button:
	var b := Button.new(); b.text = t; b.pressed.connect(cb)
	return b


static func rich(min_width: int = 600, size: int = 12) -> RichTextLabel:
	var r := RichTextLabel.new(); r.bbcode_enabled = true; r.fit_content = true
	r.scroll_active = false; r.custom_minimum_size.x = min_width
	r.add_theme_color_override("default_color", Color(0.2, 0.2, 0.2))
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	return r


static func set_color(l: Label, c: Color) -> void:
	l.add_theme_color_override("font_color", c)


static func arrows(n: int, up: bool, good: bool) -> String:
	return "[color=#%s]%s[/color]" % [GOOD if good else BAD, ("▲" if up else "▼").repeat(clampi(n, 1, 3))]


static func scroll(child: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(child)
	return s
