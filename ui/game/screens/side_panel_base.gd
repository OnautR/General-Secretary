extends PanelContainer
## Side panel: slides in from the left next to the button bar and leaves the map
## visible and usable. Sections are tabs along the top (unlike the modal Politbüro
## screen with its left submenu). Subclasses call add_tab() in build().

signal closed

const T := preload("res://ui/game/game_theme.gd")
const WIDTH := 640.0
const LEFT := 114.0        # right edge of the HUD's left bar (hud.LEFT_W) + 10 px gap
const SLIDE_TIME := 0.18

var game
var pol
var title := "Panel"
var icon_name := "industry"
var subtitle := ""
var tabs := []             # [{id, title, fn}]
var current := ""
var tab_row: HBoxContainer
var header_box: VBoxContainer   # fixed area under the tabs (summary tiles)
var content: VBoxContainer
var tab_buttons := {}
var msg := ""
var msg_ok := true


func setup(g, politics) -> void:
	game = g; pol = politics
	anchor_top = 0.0; anchor_bottom = 1.0; anchor_left = 0.0; anchor_right = 0.0
	offset_top = 90; offset_bottom = -212   # between top bar and build ring
	offset_left = -WIDTH; offset_right = 0.0
	var outer := VBoxContainer.new(); outer.add_theme_constant_override("separation", 12); add_child(outer)
	var head := HBoxContainer.new(); outer.add_child(head)
	tab_row = HBoxContainer.new(); tab_row.add_theme_constant_override("separation", 4); outer.add_child(tab_row)
	header_box = VBoxContainer.new(); outer.add_child(header_box)
	outer.add_child(HSeparator.new())
	var scroll := ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; outer.add_child(scroll)
	content = VBoxContainer.new(); content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10); scroll.add_child(content)
	build()
	var band := T.title_band(title, icon_name, subtitle); band.size_flags_horizontal = Control.SIZE_EXPAND_FILL; head.add_child(band)
	band.get_child(0).add_child(T.close_button(func(): closed.emit()))
	if tabs.size() > 0: show_tab(tabs[0]["id"])
	slide_in()


func slide_in() -> void:
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_parallel()
	tw.tween_property(self, "offset_left", LEFT, SLIDE_TIME)
	tw.tween_property(self, "offset_right", LEFT + WIDTH, SLIDE_TIME)


## Slides out, then frees itself.
func slide_out() -> void:
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN).set_parallel()
	tw.tween_property(self, "offset_left", -WIDTH, SLIDE_TIME)
	tw.tween_property(self, "offset_right", 0.0, SLIDE_TIME)
	tw.chain().tween_callback(queue_free)


## Override: add tabs with add_tab().
func build() -> void:
	pass


## Override: fixed summary under the tabs (tiles). Called on every refresh.
func build_header(_box: VBoxContainer) -> void:
	pass


## `tip` defaults to help.gd's PAGES entry under this panel's icon_name (set it before add_tab).
func add_tab(id: String, tab_title: String, fn: Callable, tip: String = "") -> void:
	tabs.append({"id": id, "title": tab_title, "fn": fn})
	var b := T.button(tab_title, show_tab.bind(id)); b.toggle_mode = true
	b.tooltip_text = tip if tip != "" else T.Help.page(icon_name, id)
	b.custom_minimum_size.y = 34
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; tab_row.add_child(b); tab_buttons[id] = b


func show_tab(id: String) -> void:
	current = id
	for k in tab_buttons:
		tab_buttons[k].set_pressed_no_signal(k == id)
		tab_buttons[k].add_theme_font_override("font", T.font("bold" if k == id else "body"))
	refresh()


func refresh() -> void:
	for c in header_box.get_children(): c.queue_free()
	build_header(header_box)
	for c in content.get_children(): c.queue_free()
	if msg != "":
		content.add_child(T.label(msg, 13, T.GOOD if msg_ok else T.BAD)); msg = ""
	for tb in tabs:
		if tb["id"] == current: tb["fn"].call(content)


## Runs a game command and shows its result at the top of the panel.
func run(cmd: Dictionary, ok_text: String = "Done.") -> void:
	var r: Dictionary = game.execute(cmd)
	msg_ok = r["ok"]; msg = ok_text if r["ok"] else str(r.get("error", "Failed."))
	if not r["ok"]: refresh()


func section(parent: Control, text: String, tip: String = "") -> void:
	parent.add_child(T.section_head(text, tip))


func tiles(parent: Control, items: Array) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6); parent.add_child(h)
	for it in items:
		h.add_child(T.tile(it[0], it[1], it[2] if it.size() > 2 else T.INK, it[3] if it.size() > 3 else 110, it[4] if it.size() > 4 else "", it[5] if it.size() > 5 else ""))
