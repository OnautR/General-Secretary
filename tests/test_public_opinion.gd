extends SceneTree
## Public opinion: grievances follow the state (with causes), laws answer them, only realistic factions listen,
## discontent raises the weight, and it moves Politbüro votes and the Volkskammer.
## Run:  godot --headless --path . -s tests/test_public_opinion.gd

const Game := preload("res://core/game.gd")
const Politics := preload("res://core/politics.gd")

var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1


func _bill(_pol, key: String, lvl: int, is_mod := false) -> Dictionary:
	return {"key": key, "is_module": is_mod, "level": lvl, "framing": "none", "won": {}, "tried": {}, "deals": {}}


func _initialize() -> void:
	var g = Game.new(); g.advance_year()
	var pol = Politics.new(g)
	var op = pol.opinion
	var gr: Dictionary = op.grievances()
	var in_range := true
	for k in gr: if float(gr[k]["value"]) < 0.0 or float(gr[k]["value"]) > 100.0: in_range = false
	check(gr.size() == 4 and in_range, "four grievances between 0 and 100: %s" % str(gr.keys()))

	# --- grievances follow the state, with causes ---
	var s0: float = gr["supply"]["value"]
	g.state["macro"]["LS"] = 35.0; g.state["macro"]["KU"] = float(g.macro()["NI"]) * 0.4
	g.state["clock_day"] = 1                                       # new day → recomputed
	var gs: Dictionary = op.grievances()
	check(float(gs["supply"]["value"]) > s0 + 40.0 and gs["supply"]["causes"].size() >= 2, "bad logistics and a purchasing-power overhang raise the shortage grievance, with causes")
	var f0: float = gs["freedom"]["value"]
	g.execute({"type": "set_principle", "category": "C_SEC", "option": "TERROR"})
	g.state["clock_day"] = 2
	check(float(op.grievances()["freedom"]["value"]) >= f0 + 30.0, "open terror makes the people angry about repression")
	g.execute({"type": "set_principle", "category": "C_SEC", "option": "QUIET"})
	g.state["clock_day"] = 3

	# --- laws answer grievances ---
	check(float(op.reception(_bill(pol, "AUT", 2), pol)["value"]) > 0.0, "the people want economic reform when shelves are empty")
	check(float(op.reception(_bill(pol, "PRI", 2), pol)["value"]) < 0.0, "… but not a price reform")
	check(float(op.reception(_bill(pol, "TRAV", 2), pol)["value"]) > 0.0 and float(op.reception(_bill(pol, "REP", 2), pol)["value"]) < 0.0, "travel easing is welcome, surveillance resented")
	check(float(op.reception(_bill(pol, "C_ECO", 1), pol)["value"]) < 0.0, "the Stalinist line is unpopular in a supply crisis")

	# --- only realistic factions listen; the street hardens the security apparatus ---
	var aut := _bill(pol, "AUT", 2)
	check(op.member_shift("ECON", aut, pol) > op.member_shift("IDEO", aut, pol) and op.member_shift("IDEO", aut, pol) > 0.0, "economists follow the shortage grievance more than ideologues")
	check(is_equal_approx(op.member_shift("MOS", aut, pol), 0.0), "Moscow loyalists ignore shortages")
	var trav := _bill(pol, "TRAV", 2)
	check(op.member_shift("SEC", trav, pol) < 0.0, "when the people demand freedom, the security apparatus hardens")
	check(op.member_shift("LEADER", trav, pol) == 0.0, "you are not swayed")

	# --- discontent raises the weight ---
	g.state["macro"]["Z"] = 50.0; g.state["clock_day"] = 4
	var calm: float = op.member_shift("ECON", aut, pol)
	g.state["macro"]["Z"] = 25.0; g.state["clock_day"] = 5
	var angry: float = op.member_shift("ECON", aut, pol)
	check(op.pressure() > 1.5 and angry > calm * 1.8, "low satisfaction more than doubles the weight (%.2f → %.2f)" % [calm, angry])

	# --- it moves votes and the Volkskammer ---
	var nos := _bill(pol, "C_ECO", 2)
	check(pol.opinion_votes(nos) >= 1, "in a supply crisis public opinion wins NÖS votes (%+d)" % pol.opinion_votes(nos))
	var found := false
	for r in pol.reasons("MITTAG", nos): if str(r[0]).begins_with("Public opinion"): found = true
	check(found, "members show public opinion among their reasons")
	nos["momentum"] = 0.0
	var vk_with: float = pol.vk_chance(nos)
	var st_bill := _bill(pol, "C_ECO", 1); st_bill["momentum"] = 0.0
	check(vk_with > pol.vk_chance(st_bill), "the Volkskammer is surer of a popular bill than an unpopular one")

	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
