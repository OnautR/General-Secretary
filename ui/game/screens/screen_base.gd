extends PanelContainer
## Window frame for every full screen: title, close button, optional submenu (left),
## content area (right). Subclasses call add_page() in build() and draw pages in
## their page functions. Art: restyle "PanelContainer"/"Button" in the theme,
## or give the frame its own StyleBox via add_theme_stylebox_override.

signal closed

const T := preload("res://ui/game/game_theme.gd")

var game
var pol
var title := "Screen"
var subtitle := ""
var icon_name := "politburo"
var pages := []            # [{id, title, fn}]
var current := ""
var nav: VBoxContainer
var content: VBoxContainer
var nav_buttons := {}


func setup(g, politics) -> void:
	game = g; pol = politics
	custom_minimum_size = Vector2(1180, 720)
	var outer := VBoxContainer.new(); outer.add_theme_constant_override("separation", 14); add_child(outer)
	var head := HBoxContainer.new(); outer.add_child(head)
	var body := HBoxContainer.new(); body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18); outer.add_child(body)
	nav = VBoxContainer.new(); nav.custom_minimum_size.x = 200; nav.add_theme_constant_override("separation", 6); body.add_child(nav)
	var scroll := ScrollContainer.new(); scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; body.add_child(scroll)
	content = VBoxContainer.new(); content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12); scroll.add_child(content)
	build()
	var band := T.title_band(title, icon_name, subtitle); band.size_flags_horizontal = Control.SIZE_EXPAND_FILL; head.add_child(band)
	band.get_child(0).add_child(T.close_button(func(): closed.emit()))
	nav.visible = pages.size() > 1
	if pages.size() > 0:
		show_page(pages[0]["id"])


## Override: register pages with add_page().
func build() -> void:
	pass


## `tip` defaults to help.gd's PAGES entry under this screen's icon_name (set it before add_page).
func add_page(id: String, page_title: String, fn: Callable, tip: String = "") -> void:
	pages.append({"id": id, "title": page_title, "fn": fn})
	var b := T.button(page_title, show_page.bind(id)); b.toggle_mode = true
	b.tooltip_text = tip if tip != "" else T.Help.page(icon_name, id)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.custom_minimum_size.y = 38
	nav.add_child(b); nav_buttons[id] = b


func show_page(id: String) -> void:
	current = id
	for k in nav_buttons:
		nav_buttons[k].set_pressed_no_signal(k == id)
		nav_buttons[k].add_theme_font_override("font", T.font("bold" if k == id else "body"))
	refresh()


func refresh() -> void:
	for c in content.get_children(): c.queue_free()
	for pg in pages:
		if pg["id"] == current:
			pg["fn"].call(content)


func section(parent: Control, text: String, tip: String = "") -> void:
	parent.add_child(T.section_head(text, tip))
