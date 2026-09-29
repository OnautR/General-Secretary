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
	# camera: zoom-out stops inside the Europe map; at the start zoom the centre cannot drift off the GDR
	var cam = main.get_node("World/Camera")
	var start: Vector2 = cam.position
	for i in 60: cam._zoom_at(1.0 / 1.12)
	var half: Vector2 = cam.get_viewport_rect().size * 0.5 / cam.zoom.x
	var view := Rect2(cam.position - half, half * 2.0)
	check(is_equal_approx(cam.zoom.x, cam.zoom_min()) and hud.map_view.europe_rect.grow(0.5).encloses(view),
		"zoom stops at %.3f with the view inside the map" % cam.zoom.x)
	cam.zoom = Vector2.ONE * cam.START_ZOOM; cam.position = start + Vector2(2000, 1500); cam._after_move()
	check(cam.position.distance_to(start) < 1.0, "no drift at start zoom: %s" % (cam.position - start))
	# Politbüro: the coat of arms opens the chamber; every page builds; seats, bill and lobbying work
	hud.close_screen(); hud.close_info()
	var arms: Control = null
	for ch in hud.get_children():
		if ch is Control and ch.tooltip_text.begins_with("Politbüro"): arms = ch
	var click := InputEventMouseButton.new(); click.pressed = true; click.button_index = MOUSE_BUTTON_LEFT; click.position = arms.size * 0.5
	arms.gui_input.emit(click); await process_frame
	check(hud.open_id == "politburo" and hud.open_screen.current == "chamber", "coat of arms opens the Politbüro chamber")
	var scr = hud.open_screen
	for pg in ["new", "cadres", "demands", "laws", "chamber"]:
		scr.show_page(pg); await process_frame
		check(scr.content.get_child_count() > 0, "Politbüro page %s" % pg)
	var bill: Dictionary = main.pol.draft("MAT", false, 1, "necessity")["bill"]
	scr.sel_bill = int(bill["id"]); scr.sel_member = "ECON_3"; scr.refresh(); await process_frame
	var n_try: int = bill["tried"].size()
	scr._act(main.pol.lobby(bill, "ECON_3", "persuade")); await process_frame
	check(bill["tried"].size() == n_try + 1, "lobbying from the member card")
	main.game.state["clock_day"] = int(bill["session"]) % 365
	main._on_day({}); await process_frame
	check(bill["stage"] != "consultation", "session day votes on the bill (%s)" % bill["stage"])
	main.game.state["clock_day"] = 0
	hud.close_screen()
	hud._speed_pressed(2); check(main.clock.speed == 2, "clock: fast")
	hud._speed_pressed(2); check(main.clock.speed == 3, "clock: fast again = very fast")
	hud._speed_pressed(0); check(main.clock.speed == 0, "clock: pause")
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
