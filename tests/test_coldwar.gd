extends SceneTree
## Cold War, military and Eastern bloc.
## Run:  godot --headless --path . -s tests/test_coldwar.gd

const Game := preload("res://core/game.gd")
const Runner := preload("res://core/scenario_runner.gd")
var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1

func play(g, scen: String, years: int = 10) -> void:
	for y in range(1971, 1971 + years):
		Runner.apply_year(g, scen, y); g.advance_year()

func _init() -> void:
	# historical settings = no effect
	var a = Game.new(); var b = Game.new("res://data", {"calibration_mode": true})
	play(a, "T3_StandingStill"); play(b, "T3_StandingStill")
	check(absf(a.macro()["NI"] - b.macro()["NI"]) < 1e-6, "historical defence/border/tension: identical economy (NI %.2f)" % a.macro()["NI"])
	check(a.macro()["tension"] > 60.0, "tension follows history (1980: %.0f)" % a.macro()["tension"])
	# defence
	var lo = Game.new(); var hi = Game.new(); var ref = Game.new()
	lo.execute({"type": "set_defence", "level": 0}); hi.execute({"type": "set_defence", "level": 3})
	for i in 5: lo.advance_year(); hi.advance_year(); ref.advance_year()
	check(lo.macro()["NI"] > ref.macro()["NI"] and hi.macro()["NI"] < ref.macro()["NI"], "less defence = more investment and growth (NI %.1f / %.1f / %.1f)" % [lo.macro()["NI"], ref.macro()["NI"], hi.macro()["NI"]])
	check(lo.macro()["MB"] < ref.macro()["MB"] and hi.macro()["MB"] > ref.macro()["MB"], "Moscow likes defence (MB %.0f / %.0f / %.0f)" % [lo.macro()["MB"], ref.macro()["MB"], hi.macro()["MB"]])
	check(hi.macro()["tension"] > ref.macro()["tension"], "build-up raises tension (%.0f vs %.0f)" % [hi.macro()["tension"], ref.macro()["tension"]])
	# border
	var op = Game.new(); var he = Game.new()
	op.execute({"type": "set_border", "level": 0}); he.execute({"type": "set_border", "level": 3})
	op.advance_year(); he.advance_year()
	check(op.macro()["O"] > he.macro()["O"] * 1.3, "eased border: more emigration (%.0f vs %.0f)" % [op.macro()["O"], he.macro()["O"]])
	check(op.macro()["VK"] > he.macro()["VK"], "eased border: more negotiating power")
	# intervention: hard reforms + bad Moscow relations before 1985
	var r = Game.new()
	r.execute({"type": "set_module_level", "key": "SELF", "level": 3}); r.execute({"type": "set_module_level", "key": "MIT", "level": 3})
	r.execute({"type": "set_defence", "level": 0}); r.execute({"type": "set_border", "level": 0})
	for k in ["AUT", "LOHN", "PRI", "TRAV"]: r.execute({"type": "set_policy_level", "key": k, "level": 3})
	var when := 0
	for i in 12:
		r.advance_year()
		if r.macro()["status"] == "Soviet intervention" and when == 0: when = r.year()
	check(when > 0 and when < 1985, "radical reforms with Moscow against you → Soviet intervention in %d" % when)
	# Gorbachev: from 1985 reforms please Moscow
	var gb = Game.new(); var gn = Game.new()
	gb.state["year"] = 1984; gn.state["year"] = 1984
	gb.execute({"type": "set_policy_level", "key": "AUT", "level": 3})
	gb.state["policies"]["effective"]["AUT"] = 1.0
	gb.advance_year(); gn.advance_year()
	check(gb.macro()["MB"] > gn.macro()["MB"] - 6.0 + 0.1, "1985+: Moscow rewards reform (MB %.1f vs %.1f without)" % [gb.macro()["MB"], gn.macro()["MB"]])
	# Eastern bloc
	var e = Game.new()
	var rel0: float = e.coldwar_view()["countries"][2]["relation"]
	check(e.execute({"type": "bloc_action", "country": "HUN", "action": "econ"})["ok"], "economic cooperation with Hungary")
	check(not e.execute({"type": "bloc_action", "country": "HUN", "action": "econ"})["ok"], "once per year")
	check(e.coldwar_view()["countries"][2]["relation"] > rel0, "Hungary relation rises")
	var q0: float = Game.new().quote("EAST", "oil", 1.0, "buy")["unit_price"]
	for c in ["POL", "CSR", "HUN", "ROM", "BUL"]: e.execute({"type": "bloc_action", "country": c, "action": "party"})
	e.advance_year()
	check(e.quote("EAST", "oil", 1.0, "buy")["unit_price"] < q0, "better bloc relations → cheaper RGW prices")
	var rf = Game.new()
	rf.execute({"type": "set_policy_level", "key": "AUT", "level": 3}); rf.execute({"type": "set_policy_level", "key": "LOHN", "level": 3})
	for i in 3: rf.advance_year()
	var v: Dictionary = rf.coldwar_view()
	check(v["countries"][2]["relation"] > v["countries"][2]["base"] and v["countries"][1]["relation"] < v["countries"][1]["base"], "reforms: Hungary warmer (%.0f), ČSSR cooler (%.0f)" % [v["countries"][2]["relation"], v["countries"][1]["relation"]])
	# arms: works fill the export stock, Third World buys, image in the West suffers
	var ar = Game.new(); var ar_ref = Game.new()
	ar.execute({"type": "set_defence", "level": 0})
	for i in 3: ar.advance_year(); ar_ref.advance_year()
	var stock: float = ar.stock()["ARMS"]
	check(stock > ar_ref.stock()["ARMS"] and stock > 0.5, "arms stock %.2f bn M (reduced NVA needs leave more for export than standard: %.2f)" % [stock, ar_ref.stock()["ARMS"]])
	check(not ar.execute({"type": "buy", "market": "THIRD", "good": "ARMS", "amount": 0.2})["ok"], "Third World market only buys from us")
	var d0: float = ar.macro()["D"]; var t0: float = ar.coldwar_view()["offset"]
	var sr: Dictionary = ar.execute({"type": "sell", "market": "THIRD", "good": "ARMS", "amount": 0.4})
	check(sr["ok"] and ar.macro()["D"] < d0, "arms sale earns %.3f VM and repays debt" % sr.get("received", 0.0))
	check(ar.coldwar_view()["offset"] > t0 and ar.coldwar_view()["arms_vk"] < 0.0, "…but raises tension and hurts negotiating power (%.1f)" % ar.coldwar_view()["arms_vk"])
	# save/load keeps it
	var s = Game.new(); s.execute({"type": "set_border", "level": 3}); s.advance_year()
	var t = Game.new(); t.load_game(s.save_game())
	check(t.coldwar_view()["border"] == 3, "saved with the game")
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
