extends SceneTree
## Competing with the West: prestige, Olympics, boycotts, doping, World Cup, space, chip race.
## Run:  godot --headless --path . -s tests/test_rivalry.gd

const Game := preload("res://core/game.gd")
var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1

func play(g, years: int) -> void:
	for i in years: g.advance_year()

func texts(g, type: String) -> String:
	var out := ""
	for e in g.state["events"]:
		if e["type"] == type: out += e["text"] + " "
	return out

func _init() -> void:
	# historical settings = no effect: prestige follows its curve, the economy is untouched
	var a = Game.new(); var b = Game.new("res://data", {"calibration_mode": true})
	play(a, 19); play(b, 19)
	check(absf(a.macro()["NI"] - b.macro()["NI"]) < 1e-6 and absf(a.macro()["Z"] - b.macro()["Z"]) < 1e-6,
		"historical path: identical economy and mood (NI %.2f)" % a.macro()["NI"])
	var v: Dictionary = a.rivalry_view()
	check(absf(v["offset"]) < 1e-9, "historical path: prestige offset stays 0")
	check(v["games"][0]["gdr"]["total"] == 66 and v["games"][2]["gdr"]["total"] == 126 and v["games"][4]["gdr"]["gold"] == 37,
		"historical medals: Munich 66, Moscow 126, Seoul 37 gold")
	check(not v["games"][3]["attend"] and v["games"][3]["gdr"]["total"] == 0, "1984: the GDR follows the bloc boycott by default")
	check(v["space_year"] == 1978 and v["worldcup"] == "win", "Jähn flies in 1978, Sparwasser scores in 1974")
	check(v["milestones"][4]["done"] == 1988, "megabit chip in 1988 (%d)" % v["milestones"][4]["done"])
	check(texts(a, "olympics").contains("boycotts the Games"), "1980: the Federal Republic boycotts Moscow")
	check(float(v["ni_vs_frg"]) > 0.3 and float(v["ni_vs_frg"]) < 0.8, "national income per head %.0f %% of the FRG" % (float(v["ni_vs_frg"]) * 100.0))
	check(a.history()[-1].has("prestige") and a.weekly().size() == 0, "prestige is in the yearly snapshot")

	# sport funding: athletes need years, more money → more medals and prestige, but it costs
	var hi = Game.new(); var lo = Game.new(); var ref = Game.new()
	check(hi.execute({"type": "set_rivalry", "key": "sport", "level": 3})["ok"], "set elite sport to level 3")
	lo.execute({"type": "set_rivalry", "key": "sport", "level": 0})
	check(not hi.execute({"type": "set_rivalry", "key": "rockets", "level": 1})["ok"], "unknown programme rejected")
	var h1: Dictionary = hi.advance_year(); var r1: Dictionary = ref.advance_year(); lo.advance_year()
	check(h1["exp_lines"]["administration"] > r1["exp_lines"]["administration"], "elite sport costs money (%.2f vs %.2f bn M)" % [h1["exp_lines"]["administration"], r1["exp_lines"]["administration"]])
	check(hi.rivalry_view()["strength"] > 1.0 and hi.rivalry_view()["strength"] < 1.15, "strength grows with a lag (%.2f)" % hi.rivalry_view()["strength"])
	hi.advance_year(); ref.advance_year(); lo.advance_year()
	var gh: Dictionary = hi.rivalry_view()["games"][0]["gdr"]; var gl: Dictionary = lo.rivalry_view()["games"][0]["gdr"]
	check(gh["total"] > 66 and gl["total"] < 66, "Munich: %d medals with elite sport, %d with mass sport only" % [gh["total"], gl["total"]])
	check(hi.rivalry_view()["prestige"] > ref.rivalry_view()["prestige"] and lo.rivalry_view()["prestige"] < ref.rivalry_view()["prestige"],
		"prestige %.0f / %.0f / %.0f" % [lo.rivalry_view()["prestige"], ref.rivalry_view()["prestige"], hi.rivalry_view()["prestige"]])
	play(lo, 2)
	check(lo.rivalry_view()["worldcup"] == "loss" and texts(lo, "world_cup").contains("win the only meeting"), "weak team loses the 1974 World Cup match")
	play(hi, 4); play(ref, 4)
	check(hi.macro()["VK"] > ref.macro()["VK"], "prestige raises negotiating power (VK %.1f vs %.1f)" % [hi.macro()["VK"], ref.macro()["VK"]])

	# doping: clean costs medals; escalated doping may be exposed (seeded, deterministic)
	var cl = Game.new(); cl.execute({"type": "set_rivalry", "key": "doping", "level": 0}); play(cl, 2)
	check(cl.rivalry_view()["games"][0]["gdr"]["gold"] < 20, "clean team: fewer golds (%d)" % cl.rivalry_view()["games"][0]["gdr"]["gold"])
	var hit := -1
	for seed in 20:
		var d = Game.new(); d.state["rivalry"]["seed"] = seed
		d.execute({"type": "set_rivalry", "key": "doping", "level": 2}); play(d, 2)
		if texts(d, "olympics").contains("Doping scandal"):
			hit = seed
			check(d.rivalry_view()["offset"] < 0.0, "doping scandal costs prestige (offset %.1f)" % d.rivalry_view()["offset"])
			break
	check(hit >= 0, "escalated doping is exposed for some seeds (first: %d)" % hit)
	var d1 = Game.new(); var d2 = Game.new()
	for d in [d1, d2]: d.state["rivalry"]["seed"] = maxi(hit, 0); d.execute({"type": "set_rivalry", "key": "doping", "level": 2}); play(d, 2)
	check(d1.rivalry_view()["offset"] == d2.rivalry_view()["offset"], "same seed, same scandal (deterministic)")

	# 1984: defy Moscow and go to Los Angeles
	var la = Game.new(); var bo = Game.new()
	check(la.execute({"type": "olympic_attendance", "year": 1984, "attend": true})["ok"], "decide to attend Los Angeles")
	check(not la.execute({"type": "olympic_attendance", "year": 1983, "attend": true})["ok"], "no Games in 1983")
	play(la, 14); play(bo, 14)
	var g84: Dictionary = la.rivalry_view()["games"][3]
	check(g84["attend"] and g84["gdr"]["total"] > 59, "Los Angeles: GDR %d medals vs FRG 59" % g84["gdr"]["total"])
	check(la.rivalry_view()["prestige"] > bo.rivalry_view()["prestige"] + 3.0, "attending lifts prestige (%.0f vs %.0f)" % [la.rivalry_view()["prestige"], bo.rivalry_view()["prestige"]])
	check(not la.execute({"type": "olympic_attendance", "year": 1984, "attend": false})["ok"], "past Games can't be changed")

	# space: Moscow picks the cosmonaut by trust
	var sp = Game.new(); play(sp, 7); sp.state["macro"]["MB"] = 20.0; sp.advance_year()
	check(sp.rivalry_view()["space_year"] == 0 and texts(sp, "space").contains("more reliable ally"), "low Moscow relations: no German cosmonaut in 1978")
	check(sp.rivalry_view()["offset"] < 0.0, "…and prestige suffers")

	# chip race: a crash programme is earlier, dearer – but never before the West
	var cr = Game.new(); var cz = Game.new()
	cr.execute({"type": "set_rivalry", "key": "chips", "level": 3}); cz.execute({"type": "set_rivalry", "key": "chips", "level": 0})
	var c1: Dictionary = cr.advance_year(); var z1: Dictionary = cz.advance_year()
	check(c1["exp_lines"]["administration"] > z1["exp_lines"]["administration"], "crash programme costs money from 1971")
	play(cr, 18); play(cz, 18)
	var mc: Array = cr.rivalry_view()["milestones"]
	check(mc[4]["done"] > 0 and mc[4]["done"] < 1988 and mc[4]["done"] >= int(mc[4]["west_year"]) + 1, "megabit early (%d), but after the West" % mc[4]["done"])
	var mz: Array = cz.rivalry_view()["milestones"]
	check(mz[4]["done"] == 0 and cz.rivalry_view()["offset"] < 0.0, "licences only: no megabit, prestige lost")

	# events: the decisions run through commands
	var ev = Game.new()
	var Events := preload("res://core/events.gd")
	var es = Events.new(ev)
	for e in es.defs:
		if e["id"] == "boycott_1984": es.choose(e, 1)
		if e["id"] == "state_plan_1974": es.choose(e, 1)
	check(ev.rivalry_view()["games"][3]["attend"] and ev.rivalry_view()["doping"] == 2, "event choices set attendance and doping")
	check(Events.effect_text({"olympics": {"1984": true}}).contains("takes part"), "effect text explains the choice")

	# save / load keeps the rivalry state
	var s = Game.new(); s.execute({"type": "set_rivalry", "key": "chips", "level": 2}); play(s, 9)
	var s2 = Game.new(); s2.load_game(s.save_game())
	check(s2.rivalry_view()["chips"] == 2 and typeof(s2.state["rivalry"]["chips"]) == TYPE_INT, "save/load keeps levels as ints")
	s.advance_year(); s2.advance_year()
	check(absf(s.rivalry_view()["prestige"] - s2.rivalry_view()["prestige"]) < 1e-9, "loaded game continues identically")

	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit()
