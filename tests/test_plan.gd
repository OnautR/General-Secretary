extends SceneTree
## Five-year plans: the default path is unchanged, the draft opens in a congress year and closes on the congress day,
## proclaiming sets the plan path and the congress reacts, promises are judged at the plan's end (backing, factions,
## the rival), the last plan is judged in 1989, invalid proclamations are refused.
## Run:  godot --headless --path . -s tests/test_plan.gd

const Game := preload("res://core/game.gd")
const Politics := preload("res://core/politics.gd")
const Plan := preload("res://core/systems/plan_system.gd")

var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1


func _years(g, n: int) -> void:
	for i in n: g.advance_year()


func _initialize() -> void:
	# --- default: the historical path ---
	var g = Game.new()
	check(is_equal_approx(g.plan_factor(1980.0), pow(1.0 + float(g.reg.params["plan_g"]), 10.0)), "without plans the path grows by plan_g")
	_years(g, 5)
	check(not g.plan_view()["draft"].is_empty(), "1976: the IX Party Congress draft is open")
	g.state["clock_day"] = 200
	check(g.plan_view()["draft"].is_empty(), "… and closed after the congress day")
	g.state["clock_day"] = 0
	var pe0: float = g.macro()["PE"]
	g.plan_day(200)
	check(g.state["plan"]["plans"]["1976"]["status"] == "default" and g.plan_news().size() == 1, "an unproclaimed plan is adopted as drafted")
	check(is_equal_approx(g.plan_factor(1978.0), pow(1.0 + float(g.reg.params["plan_g"]), 8.0)), "… and the path stays historical")
	_years(g, 5)
	check(g.state["plan"]["plans"]["1976"]["status"] == "default" and float(g.macro()["PE"]) < pe0, "no promises, nothing judged")

	# --- refused proclamations ---
	var r = Game.new()
	check(not r.execute({"type": "proclaim_plan", "targets": {"growth": 1}})["ok"], "no plan to proclaim in 1971")
	_years(r, 5)
	check(not r.execute({"type": "proclaim_plan", "targets": {"housing": 1}})["ok"], "the growth target is required")
	check(not r.execute({"type": "proclaim_plan", "targets": {"growth": 1, "housing": 1, "living": 1, "mood": 1}})["ok"], "at most two promises")
	check(not r.execute({"type": "proclaim_plan", "targets": {"growth": 3}})["ok"], "ambition is 0–2")

	# --- a modest plan: easier path, kept promise ---
	var m = Game.new(); var pm = Politics.new(m)
	_years(m, 5)
	var pb0: float = m.macro()["PB"]
	var res: Dictionary = m.execute({"type": "proclaim_plan", "targets": {"growth": 0, "mood": 0}})
	check(res["ok"] and float(m.macro()["PB"]) < pb0, "a modest plan disappoints the congress (%+.0f backing)" % float(res["pb"]))
	check(m.plan_growth() == 0.03, "the plan path now grows 3 %")
	check(m.plan_factor(1975.0) == Plan.factor(Game.new().state, m.reg, 1975.0), "the path continues from where it was")
	var h = Game.new(); _years(h, 10)
	_years(m, 5)
	check(float(m.macro()["PE"]) > float(h.macro()["PE"]), "plan fulfilment is better against a modest path (%.2f vs %.2f)" % [m.macro()["PE"], h.macro()["PE"]])
	var pl: Dictionary = m.state["plan"]["plans"]["1976"]
	check(pl["status"] == "judged" and pl["verdict"].size() == 2, "1980: the plan is judged")
	check(m.plan_news().size() == 1, "… and reported")
	pm.new_year()
	var mood_kept: bool = pl["verdict"]["mood"]["met"]
	check(pl["politics_done"], "the Politbüro hears the verdict once")
	check(mood_kept, "a modest mood promise is kept (satisfaction %.0f ≥ 45)" % float(pl["verdict"]["mood"]["value"]))

	# --- a bold plan: the congress cheers, the promise breaks ---
	var b = Game.new(); var pb = Politics.new(b)
	_years(b, 5)
	var e0: float = b.macro()["E"]
	var pbb: float = b.macro()["PB"]
	b.execute({"type": "proclaim_plan", "targets": {"growth": 2, "housing": 2, "living": 2}})
	check(float(b.macro()["PB"]) > pbb and float(b.macro()["E"]) > e0, "bold promises: backing now, expectations up")
	_years(b, 4)
	var v: Dictionary = b.plan_view()
	var running: Dictionary = v["plans"][0]
	check(running["rows"].size() == 3 and not running["rows"][0]["result"].is_empty(), "progress is shown while the plan runs")
	_years(b, 1)
	var bv: Dictionary = b.state["plan"]["plans"]["1976"]["verdict"]
	check(not bv["growth"]["met"], "6 %% growth is not reached (%.1f %%)" % float(bv["growth"]["value"]))
	var gr0: float = pb.rival.st()["pools"]["ECON"]
	var ed0: float = pb.st()["factions"]["ECON"]["discontent"]
	pb.new_year()
	check(float(pb.rival.st()["pools"]["ECON"]) > gr0 and float(pb.st()["factions"]["ECON"]["discontent"]) > ed0, "a broken growth promise angers the economists and feeds a rival")

	# --- the last plan is judged in 1989 ---
	var l = Game.new()
	_years(l, 15)
	l.execute({"type": "proclaim_plan", "targets": {"growth": 1, "tech": 0}})
	_years(l, 4)
	check(l.state["plan"]["plans"]["1986"]["status"] == "judged", "1986–90 is judged at the end of 1989 (pro-rated)")

	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit()
