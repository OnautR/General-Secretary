extends SceneTree
## Passing a law takes time: Politbüro session → Central Committee plenum (weeks later, fresh vote) →
## Volkskammer (weeks later, may balk) → in force on 1 January with a proclamation. Law events change the
## bill's momentum, which every member and the Volkskammer feel.
## Run:  godot --headless --path . -s tests/test_law_passage.gd

const Game := preload("res://core/game.gd")
const Politics := preload("res://core/politics.gd")
const Events := preload("res://core/events.gd")

var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1


## Runs the Politbüro's daily hook up to (and including) absolute day `day`.
func _run_to(g, pol, day: int) -> void:
	while pol.now() < day:
		g.state["clock_day"] = int(g.state.get("clock_day", 0)) + 1
		pol.on_day()


func _initialize() -> void:
	var g = Game.new()
	var pol = Politics.new(g)
	pol.bill_events["params"]["chance_per_week"] = 0.0          # events tested separately below
	var b: Dictionary = pol.draft("REP", false, 1, "none")["bill"]  # passes the Politbüro (hardline)
	_run_to(g, pol, int(b["session"]) - 1)
	check(b["stage"] == "consultation", "nothing happens before the session")
	_run_to(g, pol, int(b["session"]))
	check(b["stage"] == "zk", "the Politbüro passes it on to the Central Committee")
	check(int(b["zk_date"]) - pol.now() == int(pol.p["zk_delay"]), "the plenum is %d days later" % int(pol.p["zk_delay"]))
	check(pol.next_phase(b)[0] == "Central Committee plenum", "the next phase is shown")
	_run_to(g, pol, int(b["zk_date"]) - 1)
	check(b["stage"] == "zk", "it waits for the plenum")
	_run_to(g, pol, int(b["zk_date"]))
	check(b["stage"] == "volkskammer" and b["result"].has("zk_yes"), "the Central Committee votes at the plenum and sends it to the Volkskammer")
	pol.p["vk_base"] = 1.0
	_run_to(g, pol, int(b["vk_date"]))
	check(b["stage"] == "passed", "the Volkskammer adopts it")
	check(pol.bills_under_way().is_empty(), "no bill is under way any more")
	g.advance_year(); pol.new_year()
	check(b["stage"] == "enacted" and g.policy_level("REP") == 1, "on 1 January it is in force")
	var cer: Array = pol.take_ceremonies()
	check(cer.size() == 1 and cer[0]["id"] == b["id"], "… and is proclaimed")

	# --- momentum ---
	var g2 = Game.new(); var p2 = Politics.new(g2)
	var b2: Dictionary = p2.draft("AUT", false, 1, "none")["bill"]
	var s0: float = p2.score("HAGER", b2)
	b2["momentum"] = 2.0
	check(is_equal_approx(p2.score("HAGER", b2), s0 + 2.0), "momentum makes every member more inclined")
	check(p2.tally(p2.votes(b2)) > 6, "strong momentum carries a reform the Politbüro would refuse")

	# --- the Volkskammer may balk; too often and the bill dies ---
	var g3 = Game.new(); var p3 = Politics.new(g3)
	var b3: Dictionary = p3.draft("REP", false, 1, "none")["bill"]
	b3["stage"] = "volkskammer"; b3["vk_date"] = p3.now(); b3["result"] = {"pb_yes": 16, "pb_total": 21, "unanimous": false}
	p3.p["vk_base"] = -10.0                                     # 40 % floor
	var pb0: float = float(g3.macro()["PB"])
	var balked := false
	var decided := true
	for t in 20:                                                # several readings: the 40 % floor balks often
		b3["stage"] = "volkskammer"; b3["balks"] = 0
		for i in 10:
			if b3["stage"] != "volkskammer": break
			b3["vk_date"] = p3.now(); p3.vk_vote(b3)
		if int(b3["balks"]) > 0: balked = true
		if not b3["stage"] in ["passed", "rejected"] or int(b3["balks"]) > int(p3.p["vk_max_balks"]) + 1: decided = false
	check(balked and float(g3.macro()["PB"]) < pb0, "a balking Volkskammer delays the bill and costs backing")
	check(decided, "after at most %d delays it is decided" % int(p3.p["vk_max_balks"]))

	# --- law events ---
	var g4 = Game.new(); var p4 = Politics.new(g4); var ev = Events.new(g4)
	p4.bill_events["params"]["chance_per_week"] = 1.0
	var b4: Dictionary = p4.draft("AUT", false, 1, "none")["bill"]
	check(p4.bill_direction(b4) == "liberal", "fewer plan targets is a liberal bill")
	var due: Array = []
	for d in 14:
		g4.state["clock_day"] = d; p4.on_day(); due += p4.take_bill_events()
	if due.is_empty():
		check(false, "a bill under way draws an event about it"); quit(1); return
	check(due.size() >= 1 and int(due[0]["bill_id"]) == int(b4["id"]) and not "{law}" in due[0]["text"], "a bill under way draws an event about it")
	var e: Dictionary = due[0]
	var liberal_ok := false
	for d in p4.bill_events["events"]:
		if d["id"] == e["id"]: liberal_ok = "liberal" in d["for"] or "any" in d["for"]
	check(liberal_ok, "the event fits the bill's direction")
	var m0: float = float(b4["momentum"])
	var pick := -1
	for i in e["options"].size():
		if e["options"][i]["effects"].has("bill"): pick = i
	if pick < 0: pick = 0
	p4.resolve_bill_event(e, pick, ev)
	check(not is_equal_approx(float(b4["momentum"]), m0) or e["options"][pick]["effects"].has("chance"), "the choice moves the bill's momentum")
	for d in range(14, 120):
		g4.state["clock_day"] = d; p4.on_day(); p4.take_bill_events()
	check(b4["events"].size() <= int(p4.bill_events["params"]["max_per_bill"]), "at most %d events per bill" % int(p4.bill_events["params"]["max_per_bill"]))
	var protests: Dictionary = {}
	for d in p4.bill_events["events"]: if d["id"] == "bill_protests": protests = d.duplicate(true)
	protests["bill_id"] = int(b4["id"])
	var before: float = float(b4["momentum"])
	var z0: float = float(g4.macro()["Z"])
	p4.resolve_bill_event(protests, 0, ev)                          # clamp down: satisfaction falls, momentum ±
	check(float(g4.macro()["Z"]) < z0 and not is_equal_approx(float(b4["momentum"]), before), "clamping down on protests costs satisfaction and moves momentum one way or the other")
	check(absf(float(b4["momentum"])) <= float(p4.p["momentum_cap"]), "momentum stays within its cap")
	check(Events.effect_text(protests["options"][1]["effects"]).contains("75 %"), "the popup shows the odds")

	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
