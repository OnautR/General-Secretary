extends SceneTree
## Factories and regions: costs, construction time, effects.
## Run:  godot --headless --path . -s tests/test_industry.gd

const Game := preload("res://core/game.gd")
var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1

func _init() -> void:
	var g = Game.new()
	var r: Dictionary = g.execute({"type": "upgrade_factory", "factory": "LIGNITE", "upgrade": "modernise"})
	check(not r["ok"], "large factory: not enough machines at start: " + str(r.get("error", "")))
	var cost: Dictionary = g.upgrade_cost("ZEISS", "modernise")
	g.execute({"type": "buy", "market": "WEST", "good": "MACH", "amount": cost["machines"]})
	var raw0: float = g.stock()["RAW"]
	r = g.execute({"type": "upgrade_factory", "factory": "ZEISS", "upgrade": "modernise", "origin": "WEST"})
	check(r["ok"], "modernise Carl Zeiss Jena with Western machines")
	check(absf(g.stock()["RAW"] - (raw0 - cost["raw"])) < 1e-9, "raw materials paid")
	check(not g.execute({"type": "upgrade_factory", "factory": "ZEISS", "upgrade": "modernise"})["ok"], "no second identical project")
	check(not g.execute({"type": "upgrade_factory", "factory": "REST_SAX", "upgrade": "modernise"})["ok"], "residual economy cannot be upgraded")
	var ref = Game.new()
	var tech0: float = g.state["factories"]["ZEISS"]["tech"]
	g.advance_year(); ref.advance_year()
	var dz: float = g.state["factories"]["ZEISS"]["tech"] - ref.state["factories"]["ZEISS"]["tech"]
	check(dz > 30.0, "Zeiss technology jumps (+%.1f points vs. no upgrade)" % dz)
	g.advance_year(); ref.advance_year()
	var gz: float = g.state["factories"]["ZEISS"]["output"] / ref.state["factories"]["ZEISS"]["output"]
	check(gz > 1.005, "Zeiss grows faster afterwards (output ×%.3f)" % gz)
	check(g.macro()["MG"] > ref.macro()["MG"], "national modernisation index rises")
	# expansion: 2 years, then +8% output
	var e = Game.new()
	var ec: Dictionary = e.upgrade_cost("EKO", "expand")
	e.execute({"type": "buy", "market": "EAST", "good": "MACH", "amount": ec["machines"]})
	e.execute({"type": "buy", "market": "EAST", "good": "RAW", "amount": 1.0})
	r = e.execute({"type": "upgrade_factory", "factory": "EKO", "upgrade": "expand"})
	check(r["ok"] and r["project"]["done_year"] == 1972, "expansion of EKO takes two years")
	var ref2 = Game.new()
	e.advance_year(); ref2.advance_year()
	check(absf(e.state["factories"]["EKO"]["output"] / ref2.state["factories"]["EKO"]["output"] - 1.0) < 1e-9, "no effect before completion")
	e.advance_year(); ref2.advance_year()
	var ratio: float = e.state["factories"]["EKO"]["output"] / ref2.state["factories"]["EKO"]["output"]
	check(ratio > 1.07, "after completion EKO output is ×%.3f" % ratio)
	check(e.macro()["GO"] > ref2.macro()["GO"], "gross output rises with it")
	# regional infrastructure
	var ri = Game.new()
	r = ri.execute({"type": "region_project", "region": "LAU", "project": "infrastructure"})
	check(r["ok"], "rail & road upgrade in Lusatia")
	ri.advance_year(); ri.advance_year()
	var m: Dictionary = ri.region_metrics()
	check(m["LAU"]["logistics"] > m["SAX"]["logistics"], "Lusatia logistics above Saxony (%.1f vs %.1f)" % [m["LAU"]["logistics"], m["SAX"]["logistics"]])
	# machine reserve lever
	var mr = Game.new()
	mr.execute({"type": "set_lever", "key": "r_mach", "value": 0.5})
	mr.advance_year()
	check(mr.stock()["MACH"]["DOM"] > 0.5 + 1.0, "half of domestic machine output goes to the reserve (%.2f bn M)" % mr.stock()["MACH"]["DOM"])
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
