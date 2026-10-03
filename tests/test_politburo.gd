extends SceneTree
## Politbüro law-making: draft with framing, sessions, lobbying, unanimity → acclamation,
## split vote → ZK plenum, deals & pledges, Stasi + kompromat, cadres, retirement, congress, save/load.
## Run:  godot --headless --path . -s tests/test_politburo.gd

const Game := preload("res://core/game.gd")
const Politics := preload("res://core/politics.gd")

var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1


func _initialize() -> void:
	var game = Game.new()
	var pol = Politics.new(game)
	var s: Dictionary = pol.st()
	check(pol.zk_total() == 150, "Central Committee has 150 seats")
	check(s["members"].size() == 21, "21 Politbüro members")

	# --- framing changes support ---
	var r: Dictionary = pol.draft("AUT", false, 1, "none")
	check(r["ok"], "draft a bill")
	var b: Dictionary = r["bill"]
	check(pol.is_session_day(int(b["session"]) % 365) and int(b["session"]) - pol.now() >= 10, "scheduled for a session ≥ 10 days ahead: %s" % pol.date_text(int(b["session"])))
	var plain: float = pol.score("MITTAG", b)
	b["framing"] = "necessity"
	check(pol.score("MITTAG", b) > plain, "economic framing wins the economists")
	check(pol.score("HAGER", b) < pol.score("HAGER", {"key": "AUT", "is_module": false, "level": 1, "framing": "none", "deals": {}}), "…and irritates the ideologues")
	check(not pol.draft("AUT", false, 2)["ok"], "no second bill on the same topic")

	# --- lobbying ---
	var v: Dictionary = pol.votes(b)
	var target := ""
	for id in v:
		if not v[id] and pol.chances(id, b)["persuade"] > 0.0: target = id; break
	check(target != "", "someone to persuade")
	var pb0: float = game.state["macro"]["PB"]
	var lr: Dictionary = pol.lobby(b, target, "persuade")
	check(lr["ok"] and float(game.state["macro"]["PB"]) < pb0, "persuading costs backing")
	check(not pol.lobby(b, target, "persuade")["ok"], "each action once per member and bill")
	var d0: float = game.state["macro"]["D"] + game.state["accounts"]["vm_reserves"] * -1.0
	var ftarget := ""
	for id in pol.votes(b):
		if not pol.votes(b)[id] and not b["tried"].has(id + ":favour"): ftarget = id; break
	if ftarget != "":
		pol.lobby(b, ftarget, "favour")
		check(game.state["macro"]["D"] - game.state["accounts"]["vm_reserves"] > d0 - 1e-9, "favours cost Western goods")

	# --- deal with a faction: leader + disciplined members follow, pledge recorded ---
	var before: int = pol.tally(pol.votes(b))
	var dr: Dictionary = pol.deal(b, "IDEO")
	check(dr["ok"] and s["pledges"].size() == 1, "deal with the ideologues creates a pledge")
	check(pol.tally(pol.votes(b)) >= before, "deal adds support (%d → %d)" % [before, pol.tally(pol.votes(b))])
	check(not pol.deal(b, "IDEO")["ok"], "one deal per faction and bill")

	# --- vote: unanimous → acclamation ---
	for id in pol.votes(b):
		if not pol.votes(b)[id]: b["won"][id] = "persuade"
	var vr: Dictionary = pol.convene(b)
	check(vr["passed"] and b["result"]["unanimous"] and b["stage"] == "zk", "unanimous Politbüro → on to the Central Committee")
	pol.zk_vote(b)
	check(int(b["result"]["zk_yes"]) == 150 and b["stage"] == "volkskammer", "… which carries it by acclamation 150/150")
	pol.p["vk_base"] = 1.0; pol.vk_vote(b)
	check(b["stage"] == "passed", "… and the Volkskammer adopts it")

	# --- split vote → ZK plenum by faction blocks ---
	var r2: Dictionary = pol.draft("TRAV", false, 2, "none")
	var b2: Dictionary = r2["bill"]
	var v2: Dictionary = pol.votes(b2)
	var zk: Dictionary = pol.zk_votes(v2)
	check(int(zk["GS"]) == int(s["zk"]["GS"]), "your cadres always vote for you")
	var yes2: int = pol.tally(v2)
	if yes2 * 2 > v2.size() and yes2 < v2.size():
		check(int(zk["SEC"]) < int(s["zk"]["SEC"]), "split vote: blocks follow their Politbüro members")
	var loy_sec: float = s["members"]["SEC_3"]["loyalty"]
	pol.vote(b2)
	if b2["stage"] == "zk": pol.zk_vote(b2)
	check(b2["stage"] in ["rejected", "volkskammer"], "travel easing voted: %s (%d:%d)" % [b2["stage"], b2["result"]["pb_yes"], int(b2["result"]["pb_total"]) - int(b2["result"]["pb_yes"])])

	# --- session day triggers the vote ---
	var r3: Dictionary = pol.draft("SOZ", false, 1, "principle")
	var b3: Dictionary = r3["bill"]
	game.state["clock_day"] = int(b3["session"]) % 365
	var res: Array = pol.on_day()
	check(res.size() == 1 and b3["stage"] != "consultation", "session on %s votes on the bill (%s)" % [pol.date_text(int(b3["session"])), b3["stage"]])
	game.state["clock_day"] = 0

	# --- postpone / withdraw release pledges ---
	var r4: Dictionary = pol.draft("MAT", false, 1)
	var b4: Dictionary = r4["bill"]
	var ses: int = b4["session"]
	pol.postpone(b4)
	check(int(b4["session"]) > ses, "postpone moves the bill to a later session")
	pol.deal(b4, "MOS")
	var np: int = s["pledges"].size()
	pol.withdraw(b4)
	check(s["pledges"].size() == np - 1 and b4["stage"] == "withdrawn", "withdrawing voids its deals")

	# --- Stasi + kompromat ---
	check(not pol.can_investigate("MITTAG"), "no invented kompromat on real people")
	s["members"]["MIELKE"]["loyalty"] = 80.0
	var ir: Dictionary = pol.investigate("ECON_3")
	check(ir["ok"], "investigate a member with secrets (found: %s)" % str(ir.get("found", false)))
	s["members"]["ECON_3"]["file"] = true
	var r5: Dictionary = pol.draft("PRI", false, 1)
	var b5: Dictionary = r5["bill"]
	var ch: Dictionary = pol.chances("ECON_3", b5)
	check(ch["kompromat"] > 0.9, "a file makes kompromat possible")
	var clim: float = s["climate"]
	var pch: float = pol.chances("ECON_2", b5)["persuade"]
	pol.lobby(b5, "ECON_3", "kompromat")
	check(not s["members"]["ECON_3"]["file"] and float(s["climate"]) > clim, "kompromat uses the file and raises the climate of fear")
	check(pol.chances("ECON_2", b5)["persuade"] < pch, "a fearful climate lowers persuasion (%.2f → %.2f)" % [pch, pol.chances("ECON_2", b5)["persuade"]])

	# --- cadres ---
	game.state["macro"]["PB"] = 80.0
	var gs: int = s["zk"]["GS"]
	check(pol.promote("IDEO")["ok"] and int(s["zk"]["GS"]) == gs + 3, "promote cadres: +3 ZK seats for you")
	check(not pol.promote("IDEO")["ok"], "once per faction and year")
	check(pol.can_retire("MIELKE") != "", "faction leaders cannot be retired")
	check(pol.retire("SEC_3")["ok"] and pol.member_name("SEC_3").begins_with("New") and float(s["members"]["SEC_3"]["loyalty"]) >= 70.0, "retire a member: loyal successor (%s)" % pol.member_name("SEC_3"))
	check(pol.zk_total() == 150, "seat total unchanged")

	# --- new year: law in force, pledge kept or broken, congress keeps 150 seats ---
	game.advance_year(); pol.new_year()
	check(game.policy_level("AUT") == 1, "passed bill in force on 1 January")
	pol.party_congress()
	check(pol.zk_total() == 150, "party congress re-elects 150 seats")
	for i in 3: game.advance_year(); pol.new_year()
	var broken := true
	for pl in s["pledges"]: broken = broken and pl["faction"] != "IDEO"
	check(broken, "pledge resolved (kept or broken) by its deadline")

	# --- save / load ---
	var g2 = Game.new(); g2.load_game(game.save_game())
	var pol2 = Politics.new(g2)
	check(pol2.st()["zk"]["GS"] == s["zk"]["GS"] and pol2.member_name("SEC_3") == pol.member_name("SEC_3"), "save/load keeps ZK and successors")
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
