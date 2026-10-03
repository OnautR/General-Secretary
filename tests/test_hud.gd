extends SceneTree
## HUD after the UI prototype: every button, window and tab opens; map buttons cycle;
## Kombinat window starts an expansion and shows its progress; Bezirk window tabs, build mode,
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
	# build mode: BUILD switches to the construction map, a Bezirk click opens the Build tab
	hud.close_info()
	hud.toggle_build_mode(); await process_frame
	check(hud.build_mode and hud.map_view.mode_id == "construction", "BUILD: build mode with the construction map")
	hud._on_bezirk_clicked("KMS"); await process_frame
	check(hud.info_window != null and hud.info_window.bz == "KMS" and hud.info_window.tab == BW.TAB_BUILD, "a click on a Bezirk opens its Build tab")
	hud.close_info()
	hud.toggle_build_mode(); await process_frame
	check(not hud.build_mode and hud.map_view.mode_id == "plan", "BUILD again: back to the plan map")
	hud._on_bezirk_clicked("KMS"); await process_frame
	check(hud.info_window.tab == BW.TAB_OVERVIEW, "outside build mode a click opens the Overview")
	hud.close_info()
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
	# Trade panel: zooms out to Europe with the routes, every tab builds, a chosen partner is used, close flies back
	var camera = main.get_node("World/Camera")
	var z0: float = camera.zoom.x
	hud.open("trade"); await create_timer(0.8).timeout
	check(hud.map_view.routes.active and camera.free_view and is_equal_approx(camera.zoom.x, camera.zoom_min()), "Trade zooms out to Europe and shows the routes (zoom %.2f → %.2f)" % [z0, camera.zoom.x])
	var tp = hud.side_panel
	for tb in ["goods", "resources", "partners"]:
		tp.show_tab(tb); await process_frame
		check(tp.content.get_child_count() > 2, "Trade tab %s" % tb)
	tp.pick["oil:buy"] = "POL"; tp.show_tab("resources"); await process_frame
	var d0: float = main.game.state["accounts"]["rgw_balance"]
	tp.run({"type": "buy", "market": "EAST", "good": "oil", "amount": 1.0, "country": "POL"}); await process_frame
	var logged := false
	for tpp in main.game.trade_partners(): logged = logged or (tpp["id"] == "POL" and float(tpp["now"]["bought"]) > 0.0)
	check(logged and main.game.state["accounts"]["rgw_balance"] < d0, "buying from a chosen partner (Poland) books the trade")
	# merged view: each resource shows its monthly balance; the suggestion button sets the contracts
	main.game.execute({"type": "set_contract", "good": "oil", "side": "buy", "lots": 5})
	tp.show_tab("resources"); await process_frame
	var fix: Button = null
	for b in tp.content.find_children("*", "Button", true, false):
		if b.text == "Use it" and fix == null: fix = b
	check(fix != null, "Trade → Resources shows the monthly balance with a suggestion (surplus oil)")
	if fix != null:
		fix.pressed.emit(); await process_frame
		check(int(main.game.trade_contracts().get("oil:buy", {}).get("lots", 0)) < 5, "the suggestion cuts the needless oil imports (%d lots left)" % int(main.game.trade_contracts().get("oil:buy", {}).get("lots", 0)))
	hud.close_side(); await create_timer(0.8).timeout
	check(not hud.map_view.routes.active and not camera.free_view and is_equal_approx(camera.zoom.x, z0), "closing Trade flies back (zoom %.2f)" % camera.zoom.x)
	var tile: Control = T.tile("Debt ratio", "1.0")
	check(tile.tooltip_text.contains("credit freeze"), "tiles explain known captions")
	tile.free()
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
