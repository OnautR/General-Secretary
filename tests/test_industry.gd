extends SceneTree
## Works and Bezirke: building through the construction fund, wear and breakdowns, Bezirk logistics.
## Run:  godot --headless --path . -s tests/test_industry.gd

const Game := preload("res://core/game.gd")
const Industry := preload("res://core/systems/industry_system.gd")
var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1

func _init() -> void:
	# costs scale with the works' capacity
	var g = Game.new()
	var big: Dictionary = g.works_cost("LEUNA", "expand")
	var small: Dictionary = g.works_cost("SUHL_ARMS", "expand")
	check(big["cost"] > small["cost"] * 5.0 and big["years"] == 2, "expanding Leuna %.2f bn M, Suhl arms %.2f bn M, 2 years" % [big["cost"], small["cost"]])
	check(g.works_cost("SCHOENEBECK", "modernise")["cost"] >= 0.08, "minimum cost for small works")
	check(not g.execute({"type": "build", "project": "modernise", "factory": "NOPE"})["ok"], "unknown works")
	# new machines: Zeiss (one works) switches to Western machines – technology jump, faster growth afterwards
	var ref = Game.new()
	check(g.execute({"type": "set_method", "kombinat": "OPTICS", "method": "west", "financing": "credit"})["ok"], "Carl Zeiss Jena orders Western machines")
	var lead: int = int(g.machinery_view()["orders"][0]["arrive_year"]) - g.year()      # embargoed: via KoKo, a year slower
	for i in lead: g.advance_year(); ref.advance_year()
	var dz: float = g.state["factories"]["ZEISS"]["tech"] - ref.state["factories"]["ZEISS"]["tech"]
	check(dz > 10.0 and g.state["factories"]["ZEISS"]["method"] == "west", "Zeiss technology +%.1f on Western machines" % dz)
	g.advance_year(); ref.advance_year()
	var gz: float = g.state["factories"]["ZEISS"]["output"] / ref.state["factories"]["ZEISS"]["output"]
	check(gz > 1.002, "Zeiss grows faster afterwards (output ×%.3f)" % gz)
	# wear: without maintenance plants wear out, break down and grow slower
	var worn = Game.new()
	worn.execute({"type": "set_budget", "key": "maintenance", "value": 0.02})
	worn.execute({"type": "set_budget", "key": "levy", "value": 0.95})
	var base = Game.new()
	for i in 6: worn.advance_year(); base.advance_year()
	check(worn.macro()["VG"] > base.macro()["VG"] + 1.5, "neglected plants: wear %.0f %% vs %.0f %%" % [worn.macro()["VG"], base.macro()["VG"]])
	check(worn.macro()["growth_parts"]["wear"] < base.macro()["growth_parts"]["wear"], "wear slows growth (%+.2f vs %+.2f points)" % [worn.macro()["growth_parts"]["wear"] * 100.0, base.macro()["growth_parts"]["wear"] * 100.0])
	check(Industry.breakdown(g.reg, 80.0) > 0.0 and Industry.breakdown(g.reg, 40.0) == 0.0, "breakdowns only in worn-out plants (80 %% wear: −%.0f %% output)" % (Industry.breakdown(g.reg, 80.0) * 100.0))
	var hot = Game.new()
	hot.state["factories"]["EKO"]["wear"] = 90.0
	hot.advance_year()
	var eko: Dictionary = hot.state["factories"]["EKO"]
	check(eko["actual"] < eko["output"] * 0.9, "EKO at 90 %% wear loses %.0f %% to breakdowns" % ((1.0 - eko["actual"] / eko["output"]) * 100.0))
	# Bezirk logistics: rail & road in Cottbus
	var ri = Game.new(); var rref = Game.new()
	check(ri.execute({"type": "build", "project": "infrastructure", "bezirk": "COT"})["ok"], "rail & road upgrade in Cottbus")
	ri.advance_year(); ri.advance_year(); rref.advance_year(); rref.advance_year()
	var m: Dictionary = ri.bezirk_metrics(); var mr: Dictionary = rref.bezirk_metrics()
	check(m["COT"]["logistics"] > mr["COT"]["logistics"] + 5.0, "Cottbus logistics %.1f vs %.1f without" % [m["COT"]["logistics"], mr["COT"]["logistics"]])
	check(absf(m["DRE"]["logistics"] - mr["DRE"]["logistics"]) < 1.0, "other Bezirke unaffected")
	check(ri.region_metrics()["LAU"]["logistics"] > rref.region_metrics()["LAU"]["logistics"], "Lusatia (the region) shows it too")
	# per-Bezirk figures add up to the region
	var rm: Dictionary = ri.region_metrics()
	var out := 0.0
	for bz in ri.reg.region("SAX")["bezirke"]: out += float(m[bz]["output"])
	check(absf(out - rm["SAX"]["output"]) < 1e-9, "Saxony = Leipzig + Dresden + Karl-Marx-Stadt (%.1f bn M)" % out)
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
