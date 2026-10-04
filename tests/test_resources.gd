extends SceneTree
## Resources, deposits, shortages, Kombinat productivity.
## Run:  godot --headless --path . -s tests/test_resources.gd

const Game := preload("res://core/game.gd")
var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1

func _init() -> void:
	# baseline: no shortages, plan imports cover the deficits
	var g = Game.new()
	var short := 0.0
	for y in range(1971, 1981):
		g.advance_year()
		for r in g.resource_view()["resources"]:
			short += float(r["balance"]["shortage"])
	check(short == 0.0, "no shortages without player action (1971–80)")
	var rv: Dictionary = g.resource_view()
	var bal := {}
	for r in rv["resources"]: bal[r["id"]] = r["balance"]
	check(bal["oil"]["plan_import"] > 0.8 * bal["oil"]["demand"], "oil comes from RGW plan imports (%.1f of %.1f Mt)" % [bal["oil"]["plan_import"], bal["oil"]["demand"]])
	check(bal["lignite"]["production"] > bal["lignite"]["demand"], "lignite: self-sufficient (%.0f Mt produced, %.0f used)" % [bal["lignite"]["production"], bal["lignite"]["demand"]])
	check(g.stock()["lignite"] > 0.0, "lignite surplus in stock (%.1f Mt), rest exported under the plan" % g.stock()["lignite"])
	# productivity differs by Kombinat and good
	var kv := {}
	for k in g.kombinate(): kv[k["id"]] = k
	check(kv["REFINERY"]["productivity"] > 3.0 * kv["TEXTILES"]["productivity"] and kv["TEXTILES"]["productivity"] < 150.0, "refinery output per worker %.0f vs textiles %.0f k M" % [kv["REFINERY"]["productivity"], kv["TEXTILES"]["productivity"]])
	var pg: Dictionary = g.productivity_by_good()
	check(pg.has("MACH") and pg.has("RAW") and pg.has("CONS"), "productivity per good: MACH %.0f, RAW %.0f, CONS %.0f k M" % [pg["MACH"], pg["RAW"], pg["CONS"]])
	check(kv["STEEL"]["sites"].size() == 3 and kv["STEEL"]["sites"][0]["bezirk_name"] == "Frankfurt (Oder)", "steel combine: 3 works, EKO in Bezirk Frankfurt (Oder)")
	# expansion of a steel works needs more iron ore → extra RGW deliveries cost XTR
	var a = Game.new(); var b = Game.new()
	check(b.execute({"type": "build", "project": "expand", "factory": "EKO"})["ok"], "expand EKO (%.2f bn M from the construction fund)" % b.works_cost("EKO", "expand")["cost"])
	for i in 3: a.advance_year(); b.advance_year()
	check(b.state["accounts"]["rgw_balance"] < a.state["accounts"]["rgw_balance"], "bigger EKO needs extra iron ore: RGW balance %.3f vs %.3f XTR" % [b.state["accounts"]["rgw_balance"], a.state["accounts"]["rgw_balance"]])
	# depleted hard coal → shortage beyond the extra contract → steel works lose output
	var d = Game.new()
	d.state["resources"]["deposits"]["ZWICKAU"] = 0.0
	d.advance_year()
	var hc: Dictionary = d.resource_view()["resources"][1]["balance"]
	var eko: Dictionary = d.state["factories"]["EKO"]
	check(hc["shortage"] > 0.0, "no domestic hard coal: shortage %.2f Mt" % hc["shortage"])
	check(eko["actual"] < eko["output"], "EKO loses output (%.1f%% below capacity)" % (100.0 * (1.0 - eko["actual"] / eko["output"])))
	check(d.state["events"].size() > 0 and d.state["events"][-1]["type"] in ["shortage", "depleted"], "shortage event raised")
	# buying hard coal on the market fills the gap
	var e = Game.new()
	e.state["resources"]["deposits"]["ZWICKAU"] = 0.0
	e.execute({"type": "buy", "market": "EAST", "good": "hard_coal", "amount": 1.5})
	e.advance_year()
	check(e.state["factories"]["EKO"]["actual"] > eko["actual"], "bought hard coal avoids the shortage")
	# selling surplus lignite earns Valutamark
	var s = Game.new()
	for i in 3: s.advance_year()
	var lig: float = s.stock()["lignite"]
	var r: Dictionary = s.execute({"type": "sell", "market": "WEST", "good": "lignite", "amount": minf(5.0, lig)})
	check(r["ok"] and r["received"] > 0.0, "sell %.1f Mt lignite for %.3f VM" % [minf(5.0, lig), r.get("received", 0.0)])
	# deposits know their Bezirk and remaining years
	var dz: Dictionary = {}
	for dep in s.resource_view()["deposits"]: dz[dep["id"]] = dep
	check(dz["ZWICKAU"]["bezirk_name"] == "Karl-Marx-Stadt" and dz["ZWICKAU"]["years_left"] > 5.0, "Zwickau hard coal in Karl-Marx-Stadt, %.0f years left" % dz["ZWICKAU"]["years_left"])
	# modernisation gain differs by Kombinat
	var m = Game.new(); var mref = Game.new()
	for org in m.state["stock"]["MACH"]: m.state["stock"]["MACH"][org] = 0.0     # paid from the fund, not the stockpile
	m.execute({"type": "build", "project": "modernise", "factory": "ZEISS"})
	m.execute({"type": "build", "project": "modernise", "factory": "MANSFELD"})
	m.advance_year(); mref.advance_year()
	# cost scales with capacity, so both get the same effort per bn M of output
	var pz: float = m.state["factories"]["ZEISS"]["tech"] - mref.state["factories"]["ZEISS"]["tech"]
	var pm: float = m.state["factories"]["MANSFELD"]["tech"] - mref.state["factories"]["MANSFELD"]["tech"]
	check(pz > pm * 1.5, "same effort: Zeiss +%.0f tech points, Mansfeld +%.0f" % [pz, pm])
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
