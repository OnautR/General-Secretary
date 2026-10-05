extends SceneTree
## Renders the game scene and saves a screenshot (needs a display, e.g. xvfb-run).
## Usage: godot --path . --resolution 1920x1080 -s tools/screenshot.gd -- out.png [what] [arg] [days]
##   what: screen id (politburo, economy, industry …), "menu", "kombinat <id>", "region <id>", "bezirk <id> [tab]",
##         "build [key] [days] [bezirk]" (build menu on a building: housing, new_works:ELECTRONICS, modernise …;
##         with a Bezirk, as if it was clicked on the map), "place <key>" (placing it on the map),
##         "western <works>" (Western machinery offers),
##         "pbdemo [member]" (Politbüro chamber with a bill), "pbpage <page>", "pbdraft <law> [days] [level]", "pbpassing <law> [days] [stage] [level]", "pbyears <years> [days] [law] [level]",
##         "lawevent <law> [days] [event id]", "proclaim <law> [days] [-] [level]", "event [id]",
##         "hover <stat|x,y> [days] [screen] [page]" (tooltip / hover card after the tooltip delay)
##         "rival <archetype|none> [days] [watched|chamber]" (Politbüro rival page, or the chamber with his markers),
##         "rivalevent <event id> [days] [archetype]" (a rival event popup)
##         "race <page> [days] [years] [focus]" (race with the West after N simulated years; focus = category on Charts),
##         "racegames <year>" (the Olympic results popup of that year's Games)
##         "plan <years> [promise:level,…]" (Five-Year Plan page after N years; with promises they are proclaimed first)
##   days: let the clock run this many days first (fast speed)

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://screenshot.png"
	var main = load("res://ui/game/game_main.tscn").instantiate()
	root.add_child(main)
	for i in 8: await process_frame
	var hud = main.get_node("HUD/Root")
	if args.size() > 1 and args[1] == "demo":      # prototype scene: Kombinat with a project under way
		main.game.execute({"type": "build", "project": "expand", "factory": "ROBOTRON"})
		main.game.execute({"type": "build", "project": "housing", "bezirk": "DRE"})
		main.game.execute({"type": "order_machinery", "package": "micro", "factory": "ROBOTRON", "financing": "credit"})
	if args.size() > 3 and int(args[3]) > 0:
		main.get_node("HUD").get_children()[-1].visible = false
		for d in int(args[3]): main.clock._advance_day()
		main.popup.queue.clear(); main.popup.visible = false
	var what: String = args[1] if args.size() > 1 else ""
	var arg: String = args[2] if args.size() > 2 else ""
	match what:
		"": pass
		"menu": hud.open_settings()
		"kombinat", "demo": hud.open_kombinat(arg)
		"region": hud.show_region(arg)
		"bezirk": hud.show_bezirk(arg, int(args[4]) if args.size() > 4 else 0)
		"build":
			hud.open_build_menu(arg)
			if args.size() > 4: hud.build_menu.focus_bezirk(args[4])
		"place":
			hud.open_build_menu(arg); hud.begin_placement(hud.build_menu.selected())
			hud.placement_hover = args[4] if args.size() > 4 else "DRE"; hud._update_placement()
		"western":
			var wd: Dictionary = main.game.work_def(arg)
			hud.show_bezirk(wd["bezirk"], 2); hud.info_window.show_machinery(arg)
		"mode": hud.set_map_mode(arg)
		"bubble": hud._show_bubble(hud.left_buttons["politburo"], 2)
		"pbdemo":                                   # chamber with a bill under consultation
			var pol = main.pol
			var b: Dictionary = pol.draft("AUT", false, 1, "necessity")["bill"]
			pol.deal(b, "SEC"); b["won"]["ECON_5"] = "favour"; pol.st()["members"]["IDEO_4"]["file"] = true
			hud.open("politburo", "chamber")
			hud.open_screen.sel_member = arg if arg != "" else "ECON_3"; hud.open_screen.refresh()
		"pbpage": hud.open("politburo", arg)
		"plan":                                     # Five-Year Plan page after N years: plan <years> [growth:1,housing:2,…] [more years]
			for i in int(arg): main.game.advance_year()
			if args.size() > 4 and args[4] != "":
				var tg := {}
				for kv in args[4].split(","): tg[kv.get_slice(":", 0)] = int(kv.get_slice(":", 1))
				main.game.execute({"type": "proclaim_plan", "targets": tg})
				for i in (int(args[5]) if args.size() > 5 else 0): main.game.advance_year()
			main.game.race_news(); main.game.plan_news(); main.popup.queue.clear(); main.popup.visible = false
			hud.open("economy", "plan")
		"race", "racegames":                       # race with the West after N years
			var yrs: int = int(args[4]) if what == "race" and args.size() > 4 else 0
			if what == "racegames":
				while main.game.year() < int(arg) - 1: main.game.advance_year()
				main.game.race_news(); main.popup.queue.clear(); main.popup.visible = false
				main.game.state["clock_day"] = 300
				main.game.race_day(300); main._race_news()
			else:
				for i in yrs: main.game.advance_year()
				main.game.race_news(); main.popup.queue.clear(); main.popup.visible = false
				hud.open("race", arg)
				if args.size() > 5: hud.open_screen.focus = args[5]; hud.open_screen.refresh()
		"rival", "rivalevent":                      # a rival of the given archetype, a year into his plotting
			var rv = main.pol.rival
			var ar: String = arg if what == "rival" else (args[4] if args.size() > 4 else "guardian")
			if ar != "none":
				main.game.state["year"] = maxi(int(main.game.state["year"]), 1975)
				rv._emerge(rv.arch(ar), rv._candidate(rv.arch(ar)), 20.0)
				rv.st()["power"] = 64.0
				for id in ["ECON_5", "MOS_3", "IDEO_4", "SEC_4"]:
					if id != rv.rival_id(): rv.st()["supporters"].append(id)
				rv.st()["known"] = rv.st()["supporters"].slice(0, 2)
				rv._move("a hunting party in the Schorfheide"); rv._move("%s joins the conspiracy" % main.pol.member_name(rv.st()["known"][0]))
				if args.size() > 4 and args[4] == "watched": rv.st()["watch_until"] = main.pol.now() + 200; rv.st()["known"] = rv.st()["supporters"].duplicate()
			main.pol.take_bill_events(); main.pol.take_news()
			if what == "rivalevent":
				rv._push(rv._event(arg))
				for e in main.pol.take_bill_events(): main.popup.push(e, main.clock.date_text())
			elif args.size() > 4 and args[4] == "chamber":
				main.pol.draft("AUT", false, 1, "necessity")
				hud.open("politburo", "chamber")
			else:
				hud.open("politburo", "rival")
		"pbyears":                                  # Laws page after N years of the default game: pbyears <years> [days] [law] [level]
			for i in int(arg): main.game.advance_year()
			hud.open("politburo", "laws")
			var sc = hud.open_screen
			if args.size() > 4 and args[4] != "":
				var law: String = args[4]
				var dd: Dictionary = main.game.reg.policy(law) if main.game.reg.module(law).is_empty() else main.game.reg.module(law)
				sc.sel_area = law if main.pol.is_core(law) else dd.get("core", "")
				sc.sel_topic = [law, not main.game.reg.module(law).is_empty()]
				sc.sel_level = int(args[5]) if args.size() > 5 else 1
			sc.show_page("laws")
		"pbdraft":                                  # Laws page: pbdraft [core law or reform] [days] [level]; no law = the board
			hud.open("politburo", "laws")
			var scr = hud.open_screen
			if arg != "":
				var core: bool = not main.game.reg.principle(arg).is_empty()
				var d: Dictionary = main.game.reg.policy(arg) if main.game.reg.module(arg).is_empty() else main.game.reg.module(arg)
				scr.sel_area = arg if core else d.get("core", "")
				scr.sel_topic = [arg, not main.game.reg.module(arg).is_empty()]
				scr.sel_level = int(args[4]) if args.size() > 4 else 1
			scr.show_page("laws")
		"pbpassing", "lawevent", "proclaim":         # a bill under way: <what> <law> [days] [stage|event id] [level]
			var pol = main.pol
			var is_mod: bool = not main.game.reg.module(arg).is_empty()
			var lvl: int = int(args[5]) if args.size() > 5 else 1
			var bl: Dictionary = pol.draft(arg, is_mod, lvl, "necessity")["bill"]
			var stg: String = args[4] if args.size() > 4 and what == "pbpassing" else "zk"
			bl["result"] = {"pb_yes": 14, "pb_total": 21, "unanimous": false, "zk_yes": 104, "zk_total": 150}
			bl["stage"] = stg; bl["zk_date"] = pol.now() + 30; bl["vk_date"] = pol.now() + 51; bl["momentum"] = 1.5
			if what == "pbpassing":
				var d: Dictionary = main.game.reg.policy(arg) if is_mod == false else main.game.reg.module(arg)
				var scr0 = null
				hud.open("politburo", "laws"); scr0 = hud.open_screen
				scr0.sel_area = arg if pol.is_core(arg) else d.get("core", ""); scr0.show_page("laws")
			elif what == "lawevent":
				var e: Dictionary = {}
				for x in pol.bill_events["events"]: if x["id"] == (args[4] if args.size() > 4 else "bill_protests"): e = x.duplicate(true)
				e["text"] = e["text"].replace("{law}", pol.bill_name(bl)); e["bill_id"] = int(bl["id"])
				main.popup.push(e, main.clock.date_text())
			else:
				bl["stage"] = "enacted"; main._proclaim(bl)
		"event":                                    # first event, or the one with id `arg`
			var ev: Dictionary = main.events.defs[0]
			for d in main.events.defs: if d["id"] == arg: ev = d
			main.popup.push(ev, main.clock.date_text())
		"hover":                                    # hover card of a top-bar figure (Bal D date Z NI PE MB PB) or at "x,y"
			var pos := Vector2.ZERO
			if hud.stat_boxes.has(arg): pos = hud.stat_boxes[arg].get_global_rect().get_center()
			else: pos = Vector2(float(arg.get_slice(",", 0)), float(arg.get_slice(",", 1)))
			if args.size() > 4: hud.open(args[4], args[5] if args.size() > 5 else "")
			for i in 4: await process_frame
			var ev := InputEventMouseMotion.new(); ev.position = pos; ev.global_position = pos
			root.warp_mouse(pos); root.push_input(ev)
			await create_timer(1.5).timeout
		_: hud.open(what, arg)
	for i in 30: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
