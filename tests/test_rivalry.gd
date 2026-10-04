extends SceneTree
## Competing with the West: moments reach their audiences, West German TV, recognition, Olympics, boycotts,
## doping, World Cup, space, chip race, mood reports and the Federal Republic window.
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

func snap(g, year: int) -> Dictionary:
	for h in g.history():
		if int(h["year"]) == year: return h
	return {}

func _init() -> void:
	# switched off: identical to calibration; switched on: the historical moments happen
	var off = Game.new("res://data", {"rivalry": false}); var cal = Game.new("res://data", {"calibration_mode": true})
	check(not cal.rivalry_on and not off.rivalry_on, "calibration mode and the rivalry option switch the layer off")
	var a = Game.new(); play(a, 19); play(off, 19)
	var v: Dictionary = a.rivalry_view()
	check(v["games"][0]["gdr"]["total"] == 66 and v["games"][2]["gdr"]["total"] == 126 and v["games"][4]["gdr"]["gold"] == 37,
		"historical medals: Munich 66, Moscow 126, Seoul 37 gold")
	check(not v["games"][3]["attend"] and v["games"][3]["gdr"]["total"] == 0, "1984: the GDR follows the bloc boycott by default")
	check(v["space_year"] == 1978 and v["worldcup"] == "win", "Jähn flies in 1978, Sparwasser scores in 1974")
	check(v["milestones"][4]["done"] == 1988, "megabit chip in 1988 (%d)" % v["milestones"][4]["done"])
	var rc: Dictionary = a.state["rivalry"]["recognised"]
	check(rc.get("basic_treaty", 0) == 1972 and rc.get("un_seat", 0) == 1973 and rc.get("helsinki", 0) == 1975, "Basic Treaty 1972, UN seat 1973, Helsinki 1975")
	check(absf(float(a.state["rivalry"]["states"]) - 132.0) < 0.5, "recognised by %.0f states in 1989" % a.state["rivalry"]["states"])
	check(not a.state["rivalry"].has("prestige"), "no prestige meter")
	var z_on := 0.0; var z_off := 0.0
	for y in range(1972, 1986): z_on += float(snap(a, y)["Z"]); z_off += float(snap(off, y)["Z"])
	check(z_on > z_off and z_on - z_off < 14.0 * 3.0, "the triumphs lift the mood 1972–85 a little (avg %+.2f)" % ((z_on - z_off) / 14.0))

	# Sparwasser: the mood of 1974 follows the match
	var weak = Game.new(); weak.execute({"type": "set_rivalry", "key": "sport", "level": 0}); play(weak, 4)
	var strong = Game.new(); play(strong, 4)
	check(weak.rivalry_view()["worldcup"] == "loss" and texts(weak, "world_cup").contains("win the only meeting"), "weak team loses the 1974 match")
	var d74: float = float(snap(strong, 1974)["Z"]) - float(snap(weak, 1974)["Z"])
	check(d74 > 2.0, "Sparwasser's goal lifts the mood of 1974 (%+.1f against the defeat)" % d74)

	# West German TV: the visible gap scales the pull on expectations; a triumph damps it for a year
	var t = Game.new(); play(t, 2)
	check(float(t.state["rivalry"]["circus"]) > 0.0 and float(t.state["rivalry"]["tv_factor"]) < 1.0, "after Munich: TV pull damped (×%.2f)" % t.state["rivalry"]["tv_factor"])
	var w = Game.new(); play(w, 3)
	w.state["rivalry"]["tv_factor"] = 1.5
	var w2 = Game.new(); play(w2, 3)
	w.advance_year(); w2.advance_year()
	check(w.macro()["E"] > w2.macro()["E"], "a wider gap on TV raises expectations (%.1f vs %.1f)" % [w.macro()["E"], w2.macro()["E"]])
	check(a.state["rivalry"]["c_ratio"] < 0.5 and a.state["rivalry"]["tv_factor"] > 1.0, "1989: consumption %.0f %% of the FRG, TV pull ×%.2f" % [a.state["rivalry"]["c_ratio"] * 100.0, a.state["rivalry"]["tv_factor"]])

	# recognition: hostile isolation keeps the West's doors shut
	var iso = Game.new(); iso.execute({"type": "set_principle", "category": "C_GER", "option": "ISOL"})
	var ref = Game.new(); play(iso, 3); play(ref, 3)
	check(not iso.state["rivalry"]["recognised"].has("basic_treaty") and texts(iso, "recognition").contains("cannot agree"), "isolation: no Basic Treaty")
	check(float(iso.state["rivalry"]["states"]) < float(ref.state["rivalry"]["states"]) - 5.0, "isolation: fewer states recognise the GDR (%.0f vs %.0f)" % [iso.state["rivalry"]["states"], ref.state["rivalry"]["states"]])
	check(not iso.state["rivalry"]["recognised"].has("un_seat"), "…and no UN seat in 1973")
	var ap = Game.new(); var bp = Game.new()
	ap.state = iso.state.duplicate(true); bp.state = ref.state.duplicate(true)
	ap.advance_year(); bp.advance_year()
	check(ap.macro()["VK"] < bp.macro()["VK"], "missing recognition costs negotiating power (%.1f vs %.1f)" % [ap.macro()["VK"], bp.macro()["VK"]])

	# sport funding: athletes need years, more money → more medals, but it costs
	var hi = Game.new(); var r1 = Game.new()
	check(hi.execute({"type": "set_rivalry", "key": "sport", "level": 3})["ok"], "set elite sport to level 3")
	check(not hi.execute({"type": "set_rivalry", "key": "rockets", "level": 1})["ok"], "unknown programme rejected")
	var h1: Dictionary = hi.advance_year(); var f1: Dictionary = r1.advance_year()
	check(h1["exp_lines"]["administration"] > f1["exp_lines"]["administration"], "elite sport costs money (%.2f vs %.2f bn M)" % [h1["exp_lines"]["administration"], f1["exp_lines"]["administration"]])
	check(hi.rivalry_view()["strength"] > 1.0 and hi.rivalry_view()["strength"] < 1.15, "strength grows with a lag (%.2f)" % hi.rivalry_view()["strength"])
	hi.advance_year()
	check(hi.rivalry_view()["games"][0]["gdr"]["total"] > 66, "Munich: %d medals with elite sport" % hi.rivalry_view()["games"][0]["gdr"]["total"])

	# doping: clean costs medals; escalated doping may be exposed (seeded, deterministic)
	var cl = Game.new(); cl.execute({"type": "set_rivalry", "key": "doping", "level": 0}); play(cl, 2)
	check(cl.rivalry_view()["games"][0]["gdr"]["gold"] < 20, "clean team: fewer golds (%d)" % cl.rivalry_view()["games"][0]["gdr"]["gold"])
	var hit := -1
	for seed in 20:
		var d = Game.new(); d.state["rivalry"]["seed"] = seed
		d.execute({"type": "set_rivalry", "key": "doping", "level": 2}); play(d, 2)
		if texts(d, "olympics").contains("Doping scandal"):
			hit = seed
			check(d.state["rivalry"]["report"]["voices"][0]["id"] == "scandal", "scandal: the Stasi reports it first")
			break
	check(hit >= 0, "escalated doping is exposed for some seeds (first: %d)" % hit)
	var d1 = Game.new(); var d2 = Game.new()
	for d in [d1, d2]: d.state["rivalry"]["seed"] = maxi(hit, 0); d.execute({"type": "set_rivalry", "key": "doping", "level": 2}); play(d, 2)
	check(d1.macro()["VK"] == d2.macro()["VK"] and d1.save_game() == d2.save_game(), "same seed, same scandal (deterministic)")

	# 1984: defy Moscow and go to Los Angeles
	var la = Game.new()
	check(la.execute({"type": "olympic_attendance", "year": 1984, "attend": true})["ok"], "decide to attend Los Angeles")
	check(not la.execute({"type": "olympic_attendance", "year": 1983, "attend": true})["ok"], "no Games in 1983")
	play(la, 14)
	var g84: Dictionary = la.rivalry_view()["games"][3]
	check(g84["attend"] and g84["gdr"]["total"] > 59, "Los Angeles: GDR %d medals vs FRG 59" % g84["gdr"]["total"])
	check(not la.execute({"type": "olympic_attendance", "year": 1984, "attend": false})["ok"], "past Games can't be changed")

	# space: Moscow picks the cosmonaut by trust
	var sp = Game.new(); play(sp, 7); sp.state["macro"]["MB"] = 20.0; sp.advance_year()
	check(sp.rivalry_view()["space_year"] == 0 and texts(sp, "space").contains("more reliable ally"), "low Moscow relations: no German cosmonaut in 1978")

	# chip race: a crash programme is earlier and dearer – but never before the West
	var cr = Game.new(); var cz = Game.new()
	cr.execute({"type": "set_rivalry", "key": "chips", "level": 3}); cz.execute({"type": "set_rivalry", "key": "chips", "level": 0})
	var c1: Dictionary = cr.advance_year(); var z1: Dictionary = cz.advance_year()
	check(c1["exp_lines"]["administration"] > z1["exp_lines"]["administration"], "crash programme costs money from 1971")
	play(cr, 18); play(cz, 18)
	var mc: Array = cr.rivalry_view()["milestones"]
	check(mc[4]["done"] > 0 and mc[4]["done"] < 1988 and mc[4]["done"] >= int(mc[4]["west_year"]) + 1, "megabit early (%d), but after the West" % mc[4]["done"])
	check(cz.rivalry_view()["milestones"][4]["done"] == 0, "licences only: no megabit")

	# moments as front pages, the year as a Stasi mood report
	var papers := 0
	for e in a.state["events"]:
		if e.has("papers"): papers += 1
	check(papers >= 7, "%d front pages (Munich, UN seat, Sparwasser, Montreal, Jähn, Moscow, LA, Seoul, megabit)" % papers)
	var reports := 0; var bad_fmt := false; var prev := []; var repeat := false
	for e in a.state["events"]:
		if e["type"] == "mood_report":
			reports += 1
			if e["text"].contains("{"): bad_fmt = true
	check(reports == 19 and not bad_fmt, "a mood report every year, placeholders filled (%d)" % reports)
	var r = Game.new()
	for i in 19:
		r.advance_year()
		var ids: Array = r.state["rivalry"]["report"]["voices"].map(func(x): return x["id"])
		for id in ids:
			if id in prev and not id in ["scandal", "defection", "sparwasser", "jaehn", "un_seat", "routine"]: repeat = true
		prev = ids
	check(not repeat, "low-priority voices are not repeated in consecutive years")

	# the Federal Republic window
	var f = Game.new()
	check(f.frg_view()["government"]["chancellor"] == "Willy Brandt" and f.frg_view()["representatives"].is_empty(), "1971: Brandt, no permanent representatives")
	play(f, 12)
	var fv: Dictionary = f.frg_view()
	check(fv["government"]["chancellor"] == "Helmut Kohl" and fv["representatives"]["frg"] == "Hans Otto Bräutigam", "1983: Kohl, Bräutigam in East Berlin")
	check(fv["pop_frg"] > 60.0 and fv["c_vs_frg"] > 0.3 and fv["report"]["voices"].size() >= 1, "comparison and the latest report are in the view")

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
	var same := absf(s.macro()["NI"] - s2.macro()["NI"]) < 1e-6 and absf(s.macro()["Z"] - s2.macro()["Z"]) < 1e-6
	same = same and s.state["rivalry"]["report"] == s2.state["rivalry"]["report"] and s.state["rivalry"]["chips_done"] == s2.state["rivalry"]["chips_done"]
	check(same, "loaded game continues identically")

	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit()
