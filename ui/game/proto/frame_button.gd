extends Button
## Button drawn from a rendered prototype frame (art/ui/frames, 2x, 8 px padding) plus an icon.
## Used for the left bar, the build ring, the lenses, the hints and the map modes.

const BOLD_FONT := preload("res://art/fonts/PTSans-Bold.ttf")
const PAD := 8.0

var frame: Texture2D
var frame_on: Texture2D
var glyph: Texture2D
var glyph_on: Texture2D
var glyph_size := 30.0
var glyph_scale := 1.0      # game-icons PNGs include their outline: drawn 544/512 larger
var active := false:
	set(v): active = v; queue_redraw()
var badge := "":
	set(v): badge = v; queue_redraw()


func _init() -> void:
	flat = true; focus_mode = Control.FOCUS_NONE
	var empty := StyleBoxEmpty.new()
	for s in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(s, empty)
	mouse_entered.connect(queue_redraw); mouse_exited.connect(queue_redraw)
	button_down.connect(queue_redraw); button_up.connect(queue_redraw)


static func tex(name: String) -> Texture2D:
	return load("res://art/ui/frames/%s.png" % name)


func _draw() -> void:
	var down := Vector2(0, 1) if is_pressed() or (button_pressed and toggle_mode) else Vector2.ZERO
	var f: Texture2D = frame_on if active and frame_on != null else frame
	var hover := is_hovered() and not disabled
	var mod := Color(1.07, 1.05, 1.0) if hover else Color.WHITE
	if f != null:
		draw_texture_rect(f, Rect2(Vector2(-PAD, -PAD) + down, size + Vector2(PAD, PAD) * 2.0), false, mod)
	var g: Texture2D = glyph_on if active and glyph_on != null else glyph
	if g != null:
		var s := glyph_size * glyph_scale
		var gs := Vector2(s, s * g.get_height() / float(g.get_width()))
		draw_texture_rect(g, Rect2((size - gs) * 0.5 + down, gs), false)
	if badge != "":
		var font: Font = BOLD_FONT
		var tw := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var bw := maxf(20.0, tw + 10.0)
		var br := Rect2(size.x + 7.0 - bw, -7.0, bw, 20.0)
		draw_rect(br, Color("#8c1a15")); draw_rect(br, Color("#3a0c09"), false, 1.0)
		draw_string(font, Vector2(br.position.x + (bw - tw) * 0.5, br.position.y + 14.5), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
