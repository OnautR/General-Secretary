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
	for d in 120: main.clock._advance_day()
	main.popup.queue.clear(); main.popup.visible = false
	var pr: Dictionary = main.game.state["projects"][0]
	var p: float = main.game.project_progress(pr)
	check(p > 0.1 and p < 0.5, "project progress after 120 days: %.2f" % p)
	# Bezirk window: every tab builds; Build starts a project, Works opens the Western machinery offers
	hud.show_region("SAX"); await process_frame
	check(hud.info_window != null and hud.info_window.bz == "LEI", "region → its first Bezirk (Leipzig)")
	hud.show_bezirk("DRE"); await process_frame
	var bw = hud.info_window
	var BW = load("res://ui/game/bezirk_window.gd")
	check(bw != null and bw.bz == "DRE" and bw.tab == BW.TAB_OVERVIEW, "Bezirk window Dresden opens on Overview")
	for tb in 4:
		bw.tab = tb; bw.sel_works = ""; bw.refresh(); await process_frame
		check(bw.get_child_count() > 3, "Bezirk window tab %s" % bw.tab_names[tb])
	var n0: int = main.game.state["projects"].size()
	bw.run({"type": "build", "project": "housing", "bezirk": "DRE"}, "started", "Dresden"); await process_frame
	check(main.game.state["projects"].size() == n0 + 1, "housing estate started from the Build tab")
	bw.show_machinery("ROBOTRON"); await process_frame
	check(bw.tab == BW.TAB_WORKS and bw.sel_works == "ROBOTRON" and bw.get_child_count() > 5, "Western machinery offers for Robotron")
	for fin in ["credit", "cash", "compensation"]:
		bw.financing = fin; bw.refresh(); await process_frame
		check(bw.get_child_count() > 5, "offers with %s financing" % fin)
	bw.financing = "credit"
	bw._order("computer", "Mainframe & process computers"); await process_frame
	check(main.game.machinery_view()["orders"].size() == 1, "ordered from the Bezirk window")
	bw.tab = BW.TAB_PROJECTS; bw.refresh(); await process_frame
	check(bw.get_child_count() > 5, "Projects tab lists the estate and the order")
	# build menu: BUILD opens it on the construction map; choose a building, then where
	hud.close_info()
	hud.toggle_build_menu(); await process_frame
	var bm = hud.build_menu
	check(bm != null and hud.build_button.active and hud.map_view.mode_id == "construction", "BUILD: build menu with the construction map")
	for g in bm.GROUPS:
		bm.group = g[0]; bm.refresh(); await process_frame
		check(bm.list_scroll.get_child(0).get_child_count() > 2 and bm.where_scroll.get_child(0).get_child_count() > 10, "build menu group %s: catalogue and where-list" % g[1])
	bm.select("supply"); await process_frame
	check(bm.group == "bezirk" and bm.selected()["key"] == "supply", "select a building by its key")
	var n1: int = main.game.state["projects"].size()
	bm._build(bm.selected(), {"bezirk": "ROS"}, "Rostock"); await process_frame
	check(main.game.state["projects"].size() == n1 + 1, "Build in a Bezirk row starts the Kaufhalle in Rostock")
	var ros := {}
	for r in main.game.build_sites("supply"): if r["bezirk"] == "ROS": ros = r
	check(not ros["available"], "Rostock is now listed as busy")
	bm.select("modernise"); await process_frame
	var tg: Dictionary = main.game.build_targets("modernise")[0]
	bm._build(bm.selected(), {"factory": tg["id"]}, tg["name"]); await process_frame
	check(main.game.state["projects"].size() == n1 + 2, "Build in a works row starts the modernisation of %s" % tg["name"])
	hud._on_bezirk_clicked("KMS"); await process_frame
	check(hud.info_window == null and bm.sel_bezirk == "KMS", "a map click while the menu is open picks the Bezirk in the list")
	# placement: "Choose on map" hides the menu, tints the Bezirke, a click builds
	bm.select("new_works:ELECTRONICS"); await process_frame
	hud.begin_placement(bm.selected()); await process_frame
	check(not bm.visible and hud.placement_bar != null and hud.map_view.highlight.size() == main.game.reg.bezirke.size(), "Choose on map: Bezirke tinted, banner shown")
	hud._on_bezirk_hovered("ERF"); await process_frame
	hud._on_bezirk_clicked("ERF"); await process_frame
	var founded := false
	for prj in main.game.state["projects"]: founded = founded or (prj["type"] == "new_works" and prj["bezirk"] == "ERF")
	check(founded and hud.placing.is_empty() and bm.visible and hud.map_view.highlight.is_empty(), "a click builds the new works in Erfurt and returns to the menu")
	hud.begin_placement(bm.selected()); await process_frame
	hud.end_placement(); await process_frame
	check(hud.placing.is_empty() and bm.visible, "Cancel / Esc leaves placement")
	hud.toggle_build_menu(); await process_frame
	check(hud.build_menu == null and not hud.build_button.active and hud.map_view.mode_id == "plan", "BUILD again: menu closed, back to the plan map")
	hud._on_bezirk_clicked("KMS"); await process_frame
	check(hud.info_window != null and hud.info_window.tab == BW.TAB_OVERVIEW, "without the menu a click opens the Bezirk window")
	hud.close_info()
	hud.open_build_menu("housing"); await process_frame
	hud.open("economy", "construction"); await process_frame
	check(hud.build_menu == null, "opening a screen closes the build menu")
	hud.close_screen()
	# Economy screen: every page builds
	hud.open("economy"); await process_frame
	var eco = hud.open_screen
	for pg in ["overview", "budget", "valuta", "machinery", "construction", "income", "living", "plan"]:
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
	hud.open("race"); await process_frame
	for pg in ["scoreboard", "table", "charts", "olympics", "trophies"]:
		hud.open_screen.show_page(pg); await process_frame
		check(hud.open_screen.content.get_child_count() > 0, "Race page %s" % pg)
	hud.open("politburo", "chamber"); await process_frame
	scr = hud.open_screen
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
