extends SceneTree
## The rival in the Politbüro: who rises depends on the player's decisions, his power grows with
## failures and grudges, conspirators vote against your bills, counter-moves, the showdown, save/load.
## Run:  godot --headless --path . -s tests/test_rival.gd

const Game := preload("res://core/game.gd")
const Politics := preload("res://core/politics.gd")
const Events := preload("res://core/events.gd")

var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1


func _new() -> Array:
	var g = Game.new()
	var pol = Politics.new(g)
	pol.bill_events["params"]["chance_per_week"] = 0.0
	return [g, pol]


## Plays whole years day by day (Politbüro hook every day), settling each year.
func _play_years(g, pol, n: int) -> void:
	for i in n:
		for d in 365:
			g.state["clock_day"] = d
			pol.on_day()
		pol.take_bill_events()
		g.advance_year(); pol.new_year()
		g.state["clock_day"] = 0


## Jumps to a year without simulating it (for set-ups).
func _to_year(g, y: int) -> void:
	g.state["year"] = y - 1
	g.state["clock_day"] = 0


## Lets a rival of the given set-up rise now and returns its archetype.
func _rise(g, pol) -> String:
	_to_year(g, 1975)
	g.state["clock_day"] = 30 - ((g.year() + 1) * 365) % 30
	pol.rival.on_day()
	return str(pol.rival.st()["arch"]) if pol.rival.active() else ""


func _active_rival(power: float = 30.0) -> Array:
	var gp := _new()
	var g = gp[0]; var pol = gp[1]
	_rise(g, pol)
	pol.rival.st()["power"] = power
	pol.take_bill_events()
	return gp


func _initialize() -> void:
	# --- nobody rises at once; by 1975 someone always does ---
	var gp := _new(); var g = gp[0]; var pol = gp[1]
	_play_years(g, pol, 1)
	check(not pol.rival.active(), "no rival in the first years")
	while not pol.rival.active() and g.year() < 1975:
		g.state["clock_day"] = int(g.state["clock_day"]) + 1
		pol.on_day()
		if int(g.state["clock_day"]) >= 364:
			g.advance_year(); pol.new_year(); g.state["clock_day"] = 0
	pol.take_bill_events()
	check(pol.rival.active(), "by 1975 a rival has risen (%s, %d)" % [pol.rival.st().get("name", ""), g.year() + 1])
	var rid: String = pol.rival.rival_id()
	check(rid != "" and not bool(pol.member_def(rid)["real"]), "the rival is never a real person")
	check(pol.member_name(rid) == pol.rival.st()["name"], "he has a name of his own (%s, %s)" % [pol.member_name(rid), pol.rival.st()["office"]])
	check(pol.rival.st()["moves"].size() > 0, "his rise is recorded")

	# --- who rises depends on what you did ---
	var arches := {}
	var a := _new()
	a[0].state["macro"]["MB"] = 35.0; a[0].state["macro"]["DQ"] = 0.8
	var r1: String = _rise(a[0], a[1]); arches[r1] = true
	check(r1 == "moscows_man", "cool Moscow relations and Western credit raise Moscow's man (%s)" % r1)
	check(a[1].member_def(a[1].rival.rival_id())["faction"] == "MOS", "… from the Moscow loyalists")
	var b := _new()
	b[0].state["macro"]["PE"] = 0.8; b[0].state["macro"]["g"] = 0.01
	b[1].rival.grudge("ECON", 20.0)
	var r2: String = _rise(b[0], b[1]); arches[r2] = true
	check(r2 == "modernizer", "a failing plan and broken promises to the economists raise the Modernizer (%s)" % r2)
	var c := _new()
	c[0].state["policies"]["intensity"]["TRAV"] = 1.0; c[0].state["policies"]["intensity"]["AUT"] = 1.0
	c[0].state["policies"]["intensity"]["PRI"] = 1.0
	c[1].rival.grudge("SEC", 15.0)
	var r3: String = _rise(c[0], c[1]); arches[r3] = true
	check(r3 == "guardian", "reforms and an angry security apparatus raise the Guardian (%s)" % r3)
	var d := _new()
	d[0].state["macro"]["Z"] = 40.0; d[0].state["macro"]["LL"] = 100.0; d[0].state["macro"]["E"] = 130.0
	d[1].rival.grudge("IDEO", 10.0)
	var r4: String = _rise(d[0], d[1]); arches[r4] = true
	check(r4 in ["tribune", "guardian"], "grumbling and broken promises raise an ideologue (%s)" % r4)
	check(arches.size() >= 3, "different games produce different rivals (%d archetypes)" % arches.size())

	# --- power grows with your failures ---
	var ok := _active_rival()
	var g1 = ok[0]; var p1 = ok[1]
	g1.state["macro"]["PB"] = 75.0; g1.state["macro"]["MB"] = 75.0; g1.state["macro"]["PE"] = 1.05; g1.state["macro"]["g"] = 0.05
	g1.state["macro"]["Z"] = 55.0; g1.state["macro"]["DQ"] = 0.1; g1.state["macro"]["LL"] = 120.0; g1.state["macro"]["E"] = 110.0
	g1.state["macro"]["Loy"] = 55.0; g1.state["macro"]["status"] = "OK"
	var good: float = p1.rival.monthly_delta()
	g1.state["macro"]["PB"] = 30.0; g1.state["macro"]["MB"] = 40.0; g1.state["macro"]["PE"] = 0.8; g1.state["macro"]["g"] = 0.01
	g1.state["macro"]["Z"] = 40.0; g1.state["macro"]["DQ"] = 0.9; g1.state["macro"]["LL"] = 100.0; g1.state["macro"]["E"] = 120.0
	g1.state["macro"]["Loy"] = 40.0; g1.state["macro"]["status"] = "Warning"
	var bad: float = p1.rival.monthly_delta()
	check(good <= 0.0 and bad > 2.0, "a strong leader holds him down (%+.1f/month), a failing one feeds him (%+.1f/month)" % [good, bad])
	var pw0: float = p1.rival.power()
	p1.rival.grudge("", 5.0)
	check(p1.rival.power() > pw0, "a defeated bill makes him stronger")
	var bl: Dictionary = p1.draft("AUT", false, 1, "none")["bill"]
	p1.vote(bl)
	check(p1.rival.power() > pw0 + 5.0 or bl["stage"] != "rejected", "the Politbüro defeating your bill feeds him")

	# --- conspirators vote against your bills ---
	var cv := _active_rival()
	var g2 = cv[0]; var p2 = cv[1]
	var bill: Dictionary = p2.draft("REP", false, 1, "none")["bill"]
	var target := "ECON_2"
	var s0: float = p2.score(target, bill)
	p2.rival.st()["supporters"].append(target)
	check(is_equal_approx(p2.score(target, bill), s0 + float(p2.rival.p["supporter_vote"])), "a conspirator is cooler on your bills")
	var why := ""
	for r in p2.reasons(target, bill): why += str(r[0]) + ";"
	check(why.contains("(?)"), "an unknown conspirator only shows as a hint")
	var rv: Array = p2.reasons(p2.rival.rival_id(), bill)
	check(rv[-1][0] == "Your rival", "the rival himself votes against you")
	check(p2.can_retire(p2.rival.rival_id()) != "", "the rival cannot simply be retired")

	# --- Stasi watch: exact picture ---
	var pv: Array = p2.rival.power_view()
	check(not pv[2] and pv[0] <= p2.rival.power() and pv[1] >= p2.rival.power(), "without a watch you only see a range (%.0f–%.0f)" % [pv[0], pv[1]])
	p2.st()["stasi"] = 3.0
	var wr: Dictionary = p2.rival.act("watch")
	check(wr["ok"] and p2.rival.watched(), "the Stasi watches him")
	check(target in p2.rival.st()["known"] and p2.rival.power_view()[2], "… and shows his conspirators and his exact power")
	check(p2.rival.can("watch") != "", "one watch at a time")
	why = ""
	for r in p2.reasons(target, bill): why += str(r[0]) + ";"
	check(why.contains("Conspires with"), "a known conspirator is named")
	g2.state["macro"]["PB"] = 50.0
	var wins := 0
	for i in 6:
		p2.rival.st()["tried"] = {}
		if not target in p2.rival.st()["supporters"]:
			p2.rival.st()["supporters"].append(target); p2.rival.st()["known"].append(target)
		var wb: Dictionary = p2.rival.act("win_back", target)
		if wb["ok"] and wb["success"]: wins += 1
	check(wins > 0 and wins < 6, "winning back a conspirator can work, but not always (%d of 6)" % wins)

	# --- recruitment ---
	var rc := _active_rival(80.0)
	var g3 = rc[0]; var p3 = rc[1]
	for id in p3.st()["members"]: p3.st()["members"][id]["loyalty"] = 25.0
	for i in 24:
		g3.state["clock_day"] = (i + 1) * 30 - ((g3.year() + 1) * 365) % 30
		p3.rival._recruit_one()
	check(p3.rival.st()["supporters"].size() >= 10, "with a disloyal Politbüro he gathers conspirators (%d)" % p3.rival.st()["supporters"].size())
	check(not "HONECKER" in p3.rival.st()["supporters"], "never you")

	# --- the showdown: lost ---
	p3.rival._add_power(100.0)
	check(p3.rival.showdown_pending(), "at full power he moves against you")
	var evs: Array = p3.take_bill_events()
	check(evs.size() == 1 and evs[0]["id"] == "showdown_warning" and evs[0].has("rival"), "a warning popup gives you one move")
	var ev := Events.new(g3)
	var faced := -1
	for i in evs[0]["options"].size():
		if evs[0]["options"][i]["text"].begins_with("Face"): faced = i
	p3.rival.resolve(evs[0], faced, ev)
	g3.state["clock_day"] = int(p3.rival.st()["showdown"]) - (g3.year() + 1) * 365
	p3.on_day()
	check(p3.rival.ousted() and g3.macro()["status"] == "Ousted", "a disloyal Politbüro retires you \"for health reasons\"")
	g3.advance_year()
	check(g3.macro()["status"] == "Ousted", "… and it stays that way")

	# --- the showdown: won ---
	var sw := _active_rival(99.0)
	var g4 = sw[0]; var p4 = sw[1]
	var old_id: String = p4.rival.rival_id()
	var old_name: String = p4.rival.st()["name"]
	p4.rival.st()["supporters"] = ["ECON_5"]
	p4.rival._add_power(5.0)
	p4.take_bill_events()
	var pb0: float = float(g4.macro()["PB"])
	g4.state["clock_day"] = int(p4.rival.st()["showdown"]) - (g4.year() + 1) * 365
	p4.on_day()
	check(not p4.rival.active() and not p4.rival.ousted(), "a loyal Politbüro stands by you and he falls")
	check(float(g4.macro()["PB"]) > pb0, "the failed plot strengthens you")
	check(p4.member_name(old_id) != old_name and p4.st()["members"][old_id].has("successor"), "a loyal successor takes his seat")
	check(p4.rival.st()["fallen"][-1]["outcome"] == "crushed", "the fallen rival is remembered")
	check(int(p4.rival.st()["cooldown_until"]) > g4.year() + 1, "the next rival needs a few years")

	# --- counter-moves ---
	var sa := _active_rival(30.0)
	var p5 = sa[1]; var g5 = sa[0]
	g5.state["macro"]["PB"] = 60.0; g5.state["macro"]["MB"] = 70.0
	if p5.rival.arch().get("moscow_backed", false):
		g5.state["macro"]["MB"] = 40.0
		check(p5.rival.can("send_abroad").contains("Moscow"), "Moscow protects its man")
		g5.state["macro"]["MB"] = 70.0
	check(p5.rival.can("send_abroad") == "", "a weak rival can be sent abroad")
	p5.rival.st()["power"] = 70.0
	check(p5.rival.can("send_abroad") != "", "a strong one cannot")
	var hr: Dictionary = p5.rival.act("heir")
	check(hr["ok"] and p5.rival.st()["heir"] and p5.rival.power() < 70.0, "naming him your heir stops the plot")
	check(p5.rival.vote_reason(p5.rival.rival_id()).is_empty(), "an heir does not work against your bills")
	var hp: float = p5.rival.power()
	p5.rival._month()
	check(is_equal_approx(p5.rival.power(), hp), "an heir's power stands still")
	g5.state["macro"]["PB"] = 20.0
	p5.rival._month()
	check(not p5.rival.st()["heir"] and p5.rival.power() >= 60.0, "when you weaken, the heir stops waiting")
	g5.state["macro"]["PB"] = 60.0
	p5.rival.st()["power"] = 30.0
	var sr: Dictionary = p5.rival.act("send_abroad")
	check(sr["ok"] and not p5.rival.active() and p5.rival.st()["fallen"][-1]["outcome"] == "sent abroad", "sent abroad: %s" % p5.rival.st()["fallen"][-1]["detail"])

	var pg := _active_rival(50.0)
	var p6 = pg[1]; var g6 = pg[0]
	g6.state["macro"]["PB"] = 60.0
	for id in p6.st()["members"]: p6.st()["members"][id]["loyalty"] = 70.0
	var pr: Dictionary = p6.rival.act("purge")
	check(pr["ok"] and pr["success"] and not p6.rival.active(), "a loyal Politbüro expels him (%d of %d)" % [pr["yes"], pr["total"]])
	var pf := _active_rival(50.0)
	var p7 = pf[1]; var g7 = pf[0]
	g7.state["macro"]["PB"] = 60.0
	for id in p7.st()["members"]: p7.st()["members"][id]["loyalty"] = 30.0
	var pr2: Dictionary = p7.rival.act("purge")
	check(pr2["ok"] and not pr2["success"] and p7.rival.power() >= 75.0, "striking first against a disloyal Politbüro backfires")

	var km := _active_rival(60.0)
	var p8 = km[1]
	check(p8.rival.can("kompromat") != "", "kompromat needs a file")
	p8.st()["members"][p8.rival.rival_id()]["file"] = true
	var kr: Dictionary = p8.rival.act("kompromat")
	check(kr["ok"] and (p8.rival.power() < 60.0) == kr["success"], "kompromat breaks him – or backfires")

	# --- events ---
	var ve := _active_rival(30.0)
	var g9 = ve[0]; var p9 = ve[1]
	p9.st()["stasi"] = 0.0
	p9.rival._push(p9.rival._event("whispers"))
	var e: Dictionary = p9.take_bill_events()[0]
	check(e["text"].contains(p9.rival.st()["name"]), "events name the rival")
	var need_stasi := false
	for o in e["options"]: if o["effects"].get("rival", {}).has("stasi"): need_stasi = true
	check(not need_stasi and e["options"].size() == 2, "options you cannot pay for are left out")
	var ign: int = e["options"].size() - 1
	var before: float = p9.rival.power()
	p9.rival.resolve(e, ign, Events.new(g9))
	check(p9.rival.power() > before, "ignoring him makes him stronger")
	check(not "Rival's power" in Events.effect_text({}) and Events.effect_text(e["options"][ign]["effects"]).contains("Rival's power"), "buttons show the effect on the rival")
	g9.state["macro"]["MB"] = 70.0
	p9.rival._push(p9.rival._event("moscow_letter"))
	var ml: Dictionary = p9.take_bill_events()[0]
	for o in ml["options"]:
		if o["effects"].has("chance"): check(o["effects"]["chance"]["p"] is float, "chances are numbers in the popup (%.0f %%)" % (float(o["effects"]["chance"]["p"]) * 100.0))
	var seen := {}
	for i in 40:
		p9.rival._maybe_event()
		for x in p9.take_bill_events(): seen[x["id"]] = true
	check(seen.size() >= 4 and not seen.has("rival_rises") and not seen.has("showdown_warning"), "he makes different moves over time (%d), each once" % seen.size())

	# --- determinism and save/load ---
	var r_a := _new(); var r_b := _new()
	_play_years(r_a[0], r_a[1], 6); _play_years(r_b[0], r_b[1], 6)
	check(JSON.stringify(r_a[0].state["laws"]["rival"]) == JSON.stringify(r_b[0].state["laws"]["rival"]), "the same game produces the same rival")
	var txt: String = r_a[0].save_game()
	var r_c := _new()
	r_c[0].load_game(txt); r_c[1].ensure_state()
	_play_years(r_a[0], r_a[1], 2); _play_years(r_c[0], r_c[1], 2)
	check(JSON.stringify(r_a[0].state["laws"]["rival"]) == JSON.stringify(r_c[0].state["laws"]["rival"]), "save, load and continue → identical rival")
	var rs: Dictionary = r_a[0].state["laws"]["rival"]
	print("  (8 passive years: %s, %s, power %.0f, %d conspirators, fallen %d, outcome %s, status %s)" % [rs["name"], rs["arch"], float(rs["power"]),
		rs["supporters"].size(), rs["fallen"].size(), rs["outcome"], r_a[0].macro()["status"]])

	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit()
