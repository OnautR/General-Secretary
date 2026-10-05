extends SceneTree
## HUD after the UI prototype: every button, window and tab opens; map buttons cycle;
## Kombinat window starts an expansion and shows its progress; Bezirk window tabs, build menu & placement,
## Western machinery orders, Economy pages and Industry tabs build; notifications stay capped.
## Run:  godot --headless --path . -s tests/test_hud.gd

const T := preload("res://ui/game/game_theme.gd")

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
	var t: Dictionary = w._target(w._k(), "expand")
	w._upgrade(t, "expand"); await process_frame
	var busy := false
	for pr in main.game.state["projects"]: busy = busy or pr["target"] == t["id"]
	check(busy, "Expand starts a project at %s (paid from the construction fund)" % t.get("name", "?"))
	for c in w.find_children("*", "Button", true, false): if c.text == "Modernise": c.pressed.emit()
	await process_frame
	check(hud.machines_menu != null and hud.machines_menu.sel == "ELECTRONICS", "Kombinat window: Modernise opens Update machines for it")
	hud.close_machines()
	for d in 120: main.clock._advance_day()
	main.popup.queue.clear(); main.popup.visible = false
	var pr: Dictionary = main.game.state["projects"][0]
	var p: float = main.game.project_progress(pr)
	check(p > 0.1 and p < 0.5, "project progress after 120 days: %.2f" % p)
	# Bezirk window: Overview and Projects; "Build here" opens the build menu with the Bezirk picked
	hud.show_region("SAX"); await process_frame
	check(hud.info_window != null and hud.info_window.bz == "LEI", "region → its first Bezirk (Leipzig)")
	hud.show_bezirk("DRE"); await process_frame
	var bw = hud.info_window
	var BW = load("res://ui/game/bezirk_window.gd")
	check(bw != null and bw.bz == "DRE" and bw.tab == BW.TAB_OVERVIEW and bw.tab_names.size() == 2, "Bezirk window Dresden: Overview and Projects")
	for tb in 2:
		bw.tab = tb; bw.refresh(); await process_frame
		check(bw.get_child_count() > 3, "Bezirk window tab %s" % bw.tab_names[tb])
	hud.build_in("DRE"); await process_frame
	check(hud.build_menu != null and hud.build_menu.group == "bezirk" and hud.info_window == null, "Build here: the build panel on Bezirk projects")
	hud.close_build_menu(); await process_frame
	# build panel: BUILD opens it; picking a building places it on the map, a click builds there
	hud.close_info()
	hud.toggle_build_menu(); await process_frame
	var bm = hud.build_menu
	check(bm != null and hud.build_button.active and hud.map_view.mode_id == "construction", "BUILD: build panel with the construction map")
	for g in bm.TABS:
		bm.group = g[0]; bm.refresh(); await process_frame
		check(bm.list_scroll.get_child(0).get_child_count() >= 1, "build panel tab %s" % g[1])
	bm.select("supply"); await process_frame
	check(bm.group == "bezirk" and bm.picked_key == "supply" and hud.placing.get("key", "") == "supply", "picking a card starts placing it")
	check(hud.map_view.highlight.size() == main.game.reg.bezirke.size() and hud.map_view.highlight_labels.size() > 10 and hud.placement_bar != null,
		"the map shows every Bezirk with what it brings")
	hud._on_bezirk_hovered("ROS"); await process_frame
	var n1: int = main.game.state["projects"].size()
	hud._on_bezirk_clicked("ROS"); await process_frame
	check(main.game.state["projects"].size() == n1 + 1 and not hud.placing.is_empty(), "a click builds the Kaufhalle in Rostock; placing goes on")
	hud._on_bezirk_clicked("ROS"); await process_frame
	check(main.game.state["projects"].size() == n1 + 1, "the same Bezirk again is refused")
	check(not hud.place_rows["ROS"]["row"]["available"], "Rostock is now shown as busy")
	bm.select("expand"); await process_frame
	check(hud.map_view.works_pick.size() > 10 and hud.map_view.highlight.size() > 0, "upgrades: works are pickable on the map")
	var wid: String = ""
	for k in hud.map_view.works_pick: if hud.map_view.works_pick[k]["ok"] and wid == "": wid = k
	check(hud.map_view.works_at(hud.map_view.works_pick[wid]["pos"] + Vector2(5, 5)) == wid, "a click near a works marker finds it")
	hud._on_works_hovered(wid); await process_frame
	hud._on_works_clicked(wid); await process_frame
	check(main.game.state["projects"].size() == n1 + 2, "a click on a works expands it")
	var est: Dictionary = main.game.build_estimate({"project": "expand", "factory": wid})
	check(est.get("cost", 0.0) > 0.0 and est.get("gain", 0.0) > 0.0, "estimate: expanding costs %.2f and brings %.2f bn M a year" % [est.get("cost", 0.0), est.get("gain", 0.0)])
	bm.select("underway"); await process_frame
	check(bm.group == "underway" and hud.placing.is_empty() and hud.map_view.works_pick.is_empty(), "Under way tab: placing stops")
	var last: Dictionary = main.game.state["projects"][-1]
	bm._queue({"type": "prioritise_project", "id": int(last["id"])}, "first", ""); await process_frame
	check(int(main.game.state["projects"][0]["id"]) == int(last["id"]), "First moves a project to the front of the queue")
	bm.select("housing"); await process_frame
	hud.end_placement(); await process_frame
	check(hud.placing.is_empty() and bm.picked_key == "" and hud.map_view.highlight.is_empty(), "Esc stops placing")
	hud._on_bezirk_clicked("KMS"); await process_frame
	check(hud.info_window != null and hud.info_window.tab == BW.TAB_OVERVIEW, "not placing: a click opens the Bezirk window next to the panel")
	hud.close_info()
	hud.toggle_build_menu(); await process_frame
	check(hud.build_menu == null and not hud.build_button.active and hud.map_view.mode_id == "plan", "BUILD again: panel closed, back to the plan map")
	# Update machines: production methods per Kombinat
	hud.open_machines("TEXTILES"); await process_frame
	var mm = hud.machines_menu
	check(mm != null and mm.sel == "TEXTILES" and mm.get_child_count() > 10, "Update machines opens on the textile combine")
	mm.financing = "credit"
	mm._switch("TEXTILES", "west", "Western machines"); await process_frame
	check(main.game.state["methods"]["TEXTILES"] == "west" and main.game.machinery_view()["orders"].size() >= 2, "switching to Western machines orders a package for every works")
	mm.sel = "CARS"; mm.refresh(); await process_frame
	mm._switch("CARS", "old", "Old domestic machines"); await process_frame
	var rt := 0
	for prj in main.game.state["projects"]: if prj["type"] == "retool": rt += 1
	check(rt >= 2, "switching CARS to old machines queues retooling projects")
	var esc := InputEventAction.new(); esc.action = "ui_cancel"; esc.pressed = true
	hud._unhandled_input(esc); await process_frame
	check(hud.machines_menu == null, "Esc closes Update machines")
	hud.open_build_menu("expand"); await process_frame
	bm = hud.build_menu
	bm.select("expand"); await process_frame
	var mcard = bm.list_scroll.get_child(0).get_child(bm.list_scroll.get_child(0).get_child_count() - 1)
	mcard.emit_signal("pressed"); await process_frame
	check(hud.machines_menu != null and hud.build_menu == null, "Upgrades → Update machines opens the menu")
	hud.close_machines()
	hud.open_build_menu("housing"); await process_frame
	hud.open("economy", "construction"); await process_frame
	check(hud.build_menu == null and hud.placing.is_empty(), "opening a screen closes the build panel")
	hud.close_screen()
	# Economy screen: every page builds
	hud.open("economy"); await process_frame
	var eco = hud.open_screen
	for pg in ["overview", "budget", "valuta", "machinery", "construction", "income", "living"]:
		eco.show_page(pg); await process_frame
		check(eco.content.get_child_count() > 0, "Economy page %s" % pg)
	var social0: float = main.game.state["budget"]["social"]
	eco.show_page("budget"); await process_frame
	main.game.execute({"type": "set_budget", "key": "social", "value": social0 + 0.01}); eco.refresh(); await process_frame
	check(float(main.game.state["budget"]["social"]) > social0, "budget setting changed while the page is open")
	hud.close_screen()
	# Industry side panel: every tab builds
	hud.open("industry"); await process_frame
	for tb in ["kombinate", "regions", "stock"]:
		hud.side_panel.show_tab(tb); await process_frame
		check(hud.side_panel.content.get_child_count() > 0, "Industry tab %s" % tb)
	hud.close_side()
	for m in 3: hud._mode_pressed(7); await process_frame
	check(hud.map_view.mode_id in ["construction", "wear", "western"], "Construction map button cycles its modes (%s)" % hud.map_view.mode_id)
	hud.set_map_mode("plan")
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
	for pg in ["laws", "cadres", "rival", "demands", "history", "chamber"]:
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
	# hover cards of the top bar: every figure builds its card; a click opens the linked screen
	for key in hud.stat_boxes:
		var box = hud.stat_boxes[key]
		var card = box._make_custom_tooltip(box.tooltip_text)
		check(card is Control and card.get_child_count() > 2 and box.tooltip_text != "", "hover card %s builds" % key)
		if card != null: card.free()
		if hud.STAT_LINKS.has(key):
			var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = true
			box.gui_input.emit(ev); await process_frame
			var link: Array = hud.STAT_LINKS[key]
			var ok: bool = hud.open_id == link[0] and hud.open_screen.current == link[1]
			check(ok, "click on %s opens %s → %s" % [key, link[0], link[1]])
			hud.close_screen()
	var tile: Control = T.tile("Debt ratio", "1.0")
	check(tile.tooltip_text.contains("credit freeze"), "tiles explain known captions")
	tile.free()
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
