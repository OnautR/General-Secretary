extends "res://ui/game/screens/screen_base.gd"
## Settings & game menu (modal, pauses the game).
##   Game · Save & Load · Interface · Display · Audio · Gameplay

const Settings := preload("res://ui/game/settings.gd")

var app      # game_main.gd – saving, loading, new game
var msg := ""


func build() -> void:
	title = "Menu & settings"; icon_name = "modernisation"; subtitle = "The game is paused while this menu is open"
	add_page("game", "Game", _game)
	add_page("saves", "Save & Load", _saves)
	add_page("interface", "Interface", _interface)
	add_page("display", "Display", _display)
	add_page("audio", "Audio", _audio)
	add_page("gameplay", "Gameplay", _gameplay)


func _note(c: Control) -> void:
	if msg != "":
		c.add_child(T.label(msg, 14, T.GOOD)); msg = ""


func _big(text: String, cb: Callable, icon: String = "") -> Button:
	var b := T.button(text.to_upper(), cb, 360, icon)
	b.custom_minimum_size.y = 52; b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", T.font("head")); b.add_theme_font_size_override("font_size", 17)
	b.add_theme_constant_override("icon_max_width", 28)
	return b


func _game(c: Control) -> void:
	_note(c)
	c.add_child(T.rich("[b]%s[/b] · status %s" % [app.clock.date_text(), game.macro()["status"]], 16))
	c.add_child(_big("Resume", func(): closed.emit(), "growth"))
	c.add_child(_big("Quick save", func(): app.save_slot(1); msg = "Saved in slot 1."; refresh(), "budget"))
	c.add_child(_big("Quick load", func(): _load(1), "laws"))
	c.add_child(_big("New game", func(): app.new_game(); closed.emit(), "politburo"))
	c.add_child(_big("Quit to desktop", func(): get_tree().quit(), "border"))


func _saves(c: Control) -> void:
	_note(c)
	for slot in [1, 2, 3, 0]:
		var info: Dictionary = app.slot_info(slot)
		var card := T.card(T.ACCENT if not info.is_empty() else T.PAPER_LINE); c.add_child(card)
		var h := HBoxContainer.new(); card.add_child(h)
		var v := VBoxContainer.new(); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; v.add_theme_constant_override("separation", 0); h.add_child(v)
		v.add_child(T.head("Autosave" if slot == 0 else "Slot %d" % slot, 17, T.INK))
		v.add_child(T.label("empty" if info.is_empty() else "%s · %s · saved %s" % [info["date"], info["status"], info["saved_at"]], 13, T.MUTED))
		if slot != 0:
			h.add_child(T.button("Save", func(): app.save_slot(slot); msg = "Saved in slot %d." % slot; refresh(), 110))
		var lb := T.button("Load", func(): _load(slot), 110); lb.disabled = info.is_empty(); h.add_child(lb)


func _load(slot: int) -> void:
	if app.load_slot(slot):
		closed.emit()
	else:
		msg = "Nothing saved in this slot."; refresh()


func _interface(c: Control) -> void:
	section(c, "Interface scale")
	var h := HBoxContainer.new(); c.add_child(h)
	for s in [0.8, 0.9, 1.0, 1.1, 1.25]:
		var b := T.button("%d%%" % roundi(s * 100.0), func(): _apply_setting("ui_scale", s), 80)
		b.toggle_mode = true; b.set_pressed_no_signal(is_equal_approx(float(Settings.get_value("ui_scale")), s)); h.add_child(b)
	section(c, "Screen")
	_toggle(c, "show_notifications", "Show notifications panel", "The list of events and reports on the right.")
	_toggle(c, "map_labels", "Region names on the map", "Names and map-mode values of the regions.")


func _display(c: Control) -> void:
	section(c, "Window")
	_toggle(c, "fullscreen", "Fullscreen", "")
	_toggle(c, "vsync", "Vertical sync", "Limits the frame rate to the screen refresh rate.")


func _audio(c: Control) -> void:
	c.add_child(T.label("The game has no sound yet – these settings are stored and used once audio is added.", 13, T.MUTED))
	for k in [["master_volume", "Master volume"], ["music_volume", "Music"], ["effects_volume", "Effects"]]:
		section(c, k[1])
		var h := HBoxContainer.new(); c.add_child(h)
		var sl := HSlider.new(); sl.min_value = 0.0; sl.max_value = 1.0; sl.step = 0.05; sl.custom_minimum_size.x = 420
		sl.value = float(Settings.get_value(k[0])); h.add_child(sl)
		var val := T.num("%d%%" % roundi(sl.value * 100.0), 17); h.add_child(val)
		sl.value_changed.connect(func(v): val.text = "%d%%" % roundi(v * 100.0); Settings.set_value(k[0], v); Settings.apply(get_tree()))


func _gameplay(c: Control) -> void:
	_toggle(c, "pause_on_events", "Pause when an event appears", "Events always wait for your decision; this also stops the clock.")
	_toggle(c, "autosave", "Autosave every new year", "Written to the autosave slot on 1 January.")
	section(c, "Speed after closing menus and events")
	var h := HBoxContainer.new(); c.add_child(h)
	for i in [1, 2, 3]:
		var b := T.button(["", "▶ Normal", "▶▶ Fast", "▶▶▶ Very fast"][i], func(): _apply_setting("resume_speed", i), 150)
		b.toggle_mode = true; b.set_pressed_no_signal(int(Settings.get_value("resume_speed")) == i); h.add_child(b)
	c.add_child(T.label("Applies when the game was running before; a paused game stays paused.", 12, T.MUTED))


func _toggle(c: Control, key: String, text: String, hint: String) -> void:
	var h := HBoxContainer.new(); c.add_child(h)
	var cb := CheckButton.new(); cb.button_pressed = bool(Settings.get_value(key))
	cb.toggled.connect(func(on): _apply_setting(key, on)); h.add_child(cb)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 0); h.add_child(v)
	var l := T.label(text, 16); l.add_theme_font_override("font", T.font("bold")); v.add_child(l)
	if hint != "": v.add_child(T.label(hint, 12, T.MUTED))


func _apply_setting(key: String, v) -> void:
	Settings.set_value(key, v)
	app.apply_settings()
	refresh()
