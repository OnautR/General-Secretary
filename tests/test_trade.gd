extends SceneTree
## Trade: payments, stock, price response, limits, consumer goods release.
## Run:  godot --headless --path . -s tests/test_trade.gd

const Game := preload("res://core/game.gd")
var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1

func _init() -> void:
	var g = Game.new()
	# Western machinery is not sold on the market (complete packages: order_machinery)
	var r: Dictionary = g.execute({"type": "buy", "market": "WEST", "good": "MACH", "amount": 0.5})
	check(not r["ok"], "no Western machines on the market: " + str(r.get("error", "")))
	# West raw materials on credit
	var d0: float = g.macro()["D"]
	var raw0: float = g.stock()["RAW"]
	var q1: Dictionary = g.quote("WEST", "RAW", 0.5, "buy")
	r = g.execute({"type": "buy", "market": "WEST", "good": "RAW", "amount": 0.5})
	check(r["ok"], "buy Western raw materials")
	check(absf(g.macro()["D"] - d0 - r["paid"]) < 1e-9, "paid on credit: debt rises by the price")
	check(absf(g.stock()["RAW"] - raw0 - 0.5) < 1e-9, "raw materials in stock")
	var q2: Dictionary = g.quote("WEST", "RAW", 0.5, "buy")
	check(q2["unit_price"] > q1["unit_price"], "price rises after buying (%.3f → %.3f)" % [q1["unit_price"], q2["unit_price"]])
	# RGW purchase uses the clearing balance and its limit
	r = g.execute({"type": "buy", "market": "EAST", "good": "RAW", "amount": 2.0})
	check(r["ok"] and g.state["accounts"]["rgw_balance"] < 0.0, "RGW purchase books a clearing deficit")
	r = g.execute({"type": "buy", "market": "EAST", "good": "RAW", "amount": 20.0})
	check(not r["ok"], "RGW clearing limit blocks large purchase: " + str(r.get("error", "")))
	# selling needs stock
	r = g.execute({"type": "sell", "market": "WEST", "good": "CONS", "amount": 1.0})
	check(not r["ok"], "cannot sell consumer goods that are not in stock")
	r = g.execute({"type": "sell", "market": "WEST", "good": "CONS", "amount": 1.0, "source": "production"})
	check(r["ok"], "export consumer goods from production")
	var d_before: float = g.macro()["D"]
	# imported consumer goods raise consumption at the next tick
	var base = Game.new()
	var with_imports = Game.new()
	with_imports.execute({"type": "buy", "market": "WEST", "good": "CONS", "amount": 1.0})
	var a: Dictionary = base.advance_year()
	var b: Dictionary = with_imports.advance_year()
	check(b["C"] > a["C"] + 0.99, "imported consumer goods reach the shops (+%.2f bn M)" % (b["C"] - a["C"]))
	check(b["KU"] <= a["KU"] and b["Bal"] > a["Bal"], "their sale improves the budget")
	# yearly reset
	g.advance_year()
	var q3: Dictionary = g.quote("WEST", "RAW", 0.5, "buy")
	check(absf(q3["unit_price"] - q1["unit_price"]) < 1e-9, "prices recover at the new year")
	# RGW deficit hurts Moscow
	var h = Game.new()
	h.execute({"type": "buy", "market": "EAST", "good": "RAW", "amount": 7.0})
	var mb_h: float = h.advance_year()["MB"]
	check(mb_h < a["MB"], "RGW deficit strains Moscow relations (%.1f vs %.1f)" % [mb_h, a["MB"]])
	# raw release eases logistics
	var k = Game.new()
	k.execute({"type": "release_raw", "amount": 1.0})
	check(k.advance_year()["LS"] > a["LS"], "releasing raw materials improves logistics")
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
