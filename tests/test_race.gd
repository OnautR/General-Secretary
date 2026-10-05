extends SceneTree
## The race with the West: data, our values, ranks and the duel, the Summer Games (funding, sports medicine,
## the 1984 boycott), prestige (zero at baseline, rewards beating history), trophies, events, view, save/load.
## Run:  godot --headless --path . -s tests/test_race.gd

const Game := preload("res://core/game.gd")
const Events := preload("res://core/events.gd")
const Race := preload("res://core/systems/race_system.gd")

var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1


func _years(g, n: int) -> void:
	for i in n: g.advance_year()


func _event(g, id: String) -> Dictionary:
	for e in Events.new(g).defs:
		if e["id"] == id: return e
	return {}


func _initialize() -> void:
	# --- data ---
	var g = Game.new()
	var rc: Dictionary = g.reg.race
	check(rc["countries"].size() == 13 and rc["categories"].size() == 5, "13 countries in 5 categories")
	var complete := true
	for cat in rc["categories"]:
		if cat["id"] == "medals": continue
		for co in rc["countries"]:
			if co["id"] != "GDR" and not cat["series"].has(co["id"]): complete = false
	check(complete, "every other country has data in every category")
	check(g.reg.setting("sport").size() > 0, "sports funding is a budget setting")

	# --- baseline: prestige zero, values match the generated baseline ---
	_years(g, 19)
	var maxp := 0.0
	var stale := 0.0
	for y in range(1971, 1990):
		maxp = maxf(maxp, absf(Race.prestige(g.state, y)))
		for k in ["living", "cars", "tech", "growth"]:
			stale = maxf(stale, absf(float(g.state["race"]["gdr"][str(y)][k]) - float(rc["gdr_baseline"][str(y)][k])))
	check(maxp < 0.05, "the default game earns no prestige (max %.3f) – the calibration stays intact" % maxp)
	check(stale < 0.01, "race_baseline.json matches the current economy (re-run tools/generate_race_baseline.gd if not)")
	check(g.state["race"]["games"].size() == 5, "all five Summer Games were held (decided at year end without a UI)")
	check(g.state["race"]["games"]["1976"]["GDR"] == [40, 25, 25], "at historical funding our medals are historical (Montreal 40·25·25)")
	check(g.state["race"]["games"]["1984"]["GDR"] == [0, 0, 0], "we follow Moscow's boycott of Los Angeles by default")

	# --- ranks, overall, duel ---
	var y0 := 1979
	var rk: Dictionary = Race.ranks(g.state, g.reg, "living", y0)
	var sorted: Array = rk.values(); sorted.sort()
	check(sorted == range(1, 14), "a category ranks all thirteen countries 1–13")
	check(int(rk["USA"]) == 1 and int(rk["GDR"]) < int(rk["SUN"]), "the USA lead in living standard, we are ahead of the Soviet Union")
	var ov: Array = Race.overall(g.state, g.reg, y0)
	check(ov.size() == 13 and int(ov[0]["points"]) >= int(ov[-1]["points"]), "the overall table is sorted by points")
	var du: Dictionary = Race.duel(g.state, g.reg, y0)
	check(du["medals"] and not du["living"], "duel 1979: we lead the Federal Republic in medals, not in living standard")

	# --- trophies at baseline ---
	var tr: Dictionary = g.state["race"]["trophies"]
	check(tr.has("east_showcase") and tr.has("beat_usa_golds") and int(tr["beat_usa_golds"]) == 1976, "trophies: showcase of the East, ahead of America in 1976")
	check(not tr.has("la_1984") and not tr.has("medal_table_top"), "… but not the ones history did not give us")
	var news: Array = g.race_news()
	check(news.size() > 0 and g.race_news().is_empty(), "games and trophies are reported once")

	# --- sports funding wins medals and prestige ---
	var s = Game.new()
	s.execute({"type": "set_budget", "key": "sport", "value": 0.010})
	_years(s, 6)
	var m76: Array = s.state["race"]["games"]["1976"]["GDR"]
	check(int(m76[0]) > 40, "more sports funding, more golds in Montreal (%d)" % int(m76[0]))
	check(Race.prestige(s.state, 1976) > 3.0, "… and prestige (%+.1f)" % Race.prestige(s.state, 1976))
	var b77: Dictionary = {}
	var t := {"year": 1977, "buffs": {}}
	for ch in s.reg.channels: t["buffs"][ch] = 0.0
	Race.apply_buffs(s.state, s.reg, t)
	b77 = t["buffs"]
	check(float(b77["SAT"]) > 0.0 and float(b77["VK"]) > 0.0, "prestige raises next year's satisfaction and negotiating power")
	var c = Game.new()
	c.execute({"type": "set_budget", "key": "sport", "value": 0.002})
	_years(c, 6)
	check(int(c.state["race"]["games"]["1976"]["GDR"][0]) < 40 and Race.prestige(c.state, 1976) < 0.0, "cutting sport costs medals and prestige")

	# --- the Games on their day ---
	var d = Game.new()
	d.state["year"] = 1975
	var gd: int = int(Race.games_def(d.reg, 1976)["day_of_year"])
	check(d.race_day(gd - 1).is_empty(), "no result before the Games")
	var res: Array = d.race_day(gd)
	check(res.size() == 1 and res[0]["city"] == "Montreal" and int(res[0]["gold_rank"]) == 2, "Montreal: second in the medal table")
	check(d.race_day(gd + 1).is_empty(), "each Games is decided once")

	# --- sports medicine and the boycott through events ---
	var e = Game.new()
	var ev := Events.new(e)
	e.state["year"] = 1973
	ev.choose(_event(e, "state_plan_1425"), 1)
	check(int(e.state["race"]["doping"]) == 2 and Race.sport_target(e.state, e.reg) > 1.05, "an expanded programme raises the medal target")
	ev.choose(_event(e, "sparwasser_1974"), 0)
	check("sparwasser" in e.state["race"]["moments"] and e.state["race"]["trophies"].has("sparwasser"), "Sparwasser: a moment and a trophy")
	check(float(e.state["race"]["pulse"]) >= 6.0, "… and a prestige pulse")
	var l = Game.new()
	l.state["year"] = 1983
	Events.new(l).choose(_event(l, "boycott_1984"), 1)
	check(bool(l.state["race"]["attend"]["1984"]) and float(l.state["coldwar"]["pressure"]) > 0.0, "going to Los Angeles defies Moscow")
	var la: Dictionary = Race.resolve_games(l.state, l.reg, 1984)
	check(int(la["gdr"][0]) > 30 and float(l.state["race"]["olympic"]) > 10.0, "… wins a pile of golds (%d) and prestige" % int(la["gdr"][0]))
	check(l.state["race"]["trophies"].has("la_1984"), "… and the trophy")

	# --- doping scandals are deterministic ---
	var sc1 = Game.new(); var sc2 = Game.new()
	for x in [sc1, sc2]:
		x.state["race"]["doping"] = 2; x.state["year"] = 1979
		for gy in [1980, 1984, 1988]: Race.resolve_games(x.state, x.reg, gy)
	check(sc1.state["race"]["scandals"] == sc2.state["race"]["scandals"], "scandals follow the seed (%s)" % str(sc1.state["race"]["scandals"]))

	# --- view ---
	var v: Dictionary = g.race_view()
	check(v["categories"].size() == 5 and v["categories"][0]["history"]["GDR"].size() == 20, "view: history 1970–1989 for every country")
	check(v["trophies"].size() == rc["trophies"].size() and v["games"].size() == 5, "view: trophies and Games")

	# --- save / load ---
	var a = Game.new()
	a.execute({"type": "set_budget", "key": "sport", "value": 0.008})
	_years(a, 7)
	var b = Game.new()
	b.load_game(a.save_game())
	_years(a, 5); _years(b, 5)
	var same: bool = a.state["race"]["games"] == b.state["race"]["games"] and a.state["race"]["trophies"] == b.state["race"]["trophies"]
	for y in a.state["race"]["prestige"]:
		if absf(Race.prestige(a.state, int(y)) - Race.prestige(b.state, int(y))) > 1e-6: same = false
	check(same, "save, load and continue → identical race (Games, trophies, prestige)")

	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit()
