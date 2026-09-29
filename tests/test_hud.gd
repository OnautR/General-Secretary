extends SceneTree
## HUD after the UI prototype: every button, window and tab opens; map buttons cycle;
## Kombinat window starts an expansion and shows its progress; notifications stay capped.
## Run:  godot --headless --path . -s tests/test_hud.gd

var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1

func _initialize() -> void:
	var main = load("res://ui/game/game_main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var hud = main.get_node("HUD/Root")
	main.popup.queue.clear(); main.popup.visible = false
	check(hud.date_label.text == "1 January 1971", "date in prototype format: %s" % hud.date_label.text)
	check(hud.map_view.mode_id == "plan", "default map mode is plan fulfilment")
	for e in hud.LEFT_BAR:
		hud.open(e[2], e[3]); await process_frame
		check(hud.left_buttons[e[0]].active, "left bar %s opens and is marked" % e[0])
		hud.close_screen(); hud.close_side(); await process_frame
	for i in hud.lens_buttons.size():
		hud.lens_buttons[i].pressed.emit(); await process_frame
		check(hud.open_screen != null or hud.side_panel != null, "lens %d opens a window" % i)
		hud.close_screen(); hud.close_side()
	hud._mode_pressed(1)
	check(hud.map_view.mode_id == "output", "Industry button: output")
	hud._mode_pressed(1)
	check(hud.map_view.mode_id == "industry", "Industry again: leading industry")
	hud._mode_pressed(3)
	check(hud.map_view.mode_id == "energy" and hud.mode_title.text == "Map: Energy & fuels", "Energy button: %s" % hud.mode_title.text)
	hud.open_kombinat("ELECTRONICS"); await process_frame
	var w = hud.info_window
	for t in 4:
		w.tab = t; w.refresh(); await process_frame
		check(w.get_child_count() > 5, "Kombinat window tab %s" % w.tab_names[t])
	w.tab = 0; w.refresh()
	main.game.state["stock"]["MACH"]["DOM"] = 10.0; main.game.state["stock"]["RAW"] = 10.0   # enough for one expansion
	var t: Dictionary = w._target(w._k(), "expand")
	w._upgrade(t, "expand"); await process_frame
	var busy := false
	for pr in main.game.state["projects"]: busy = busy or pr["target"] == t["id"]
	check(busy, "Expand starts a project at %s" % t.get("name", "?"))
	for d in 120: main.clock._advance_day()
	main.popup.queue.clear(); main.popup.visible = false
	var pr: Dictionary = main.game.state["projects"][0]
	var p: float = preload("res://core/systems/industry_system.gd").project_progress(main.game.state, pr)
	check(p > 0.1 and p < 0.5, "project progress after 120 days: %.2f" % p)
	hud.show_region("SAX"); await process_frame
	check(hud.info_window != null and hud.info_window.rid == "SAX", "region window")
	for i in 10: hud.notify("Test %d" % i, "text", "bad")
	await process_frame
	check(hud.notif_box.get_child_count() <= hud.MAX_NOTIFICATIONS, "notifications capped at %d" % hud.MAX_NOTIFICATIONS)
	var pe: float = hud._plan()
	check(pe > 0.9 and pe < 1.1, "plan fulfilment estimate %.3f" % pe)
	hud._speed_pressed(2); check(main.clock.speed == 2, "clock: fast")
	hud._speed_pressed(2); check(main.clock.speed == 3, "clock: fast again = very fast")
	hud._speed_pressed(0); check(main.clock.speed == 0, "clock: pause")
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
