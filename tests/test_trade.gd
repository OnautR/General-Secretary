extends SceneTree
## Trade: payments, stock, price response, limits, consumer goods release.
## Run:  godot --headless --path . -s tests/test_trade.gd

const Game := preload("res://core/game.gd")
const TS := preload("res://core/systems/trade_system.gd")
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
	var mm: float = TS.market_mult(g.state, g.reg, "WEST", "RAW") - 1.0
	check(mm >= 0.0 and mm < 0.002, "the pressure of the purchase has faded a year later (%+.2f %%, price %.4f → %.4f)" % [mm * 100.0, q2["unit_price"], q3["unit_price"]])
	# RGW deficit hurts Moscow
	var h = Game.new()
	h.execute({"type": "buy", "market": "EAST", "good": "RAW", "amount": 7.0})
	var mb_h: float = h.advance_year()["MB"]
	check(mb_h < a["MB"], "RGW deficit strains Moscow relations (%.1f vs %.1f)" % [mb_h, a["MB"]])
	# raw release eases logistics
	var k = Game.new()
	k.execute({"type": "release_raw", "amount": 1.0})
	check(k.advance_year()["LS"] > a["LS"], "releasing raw materials improves logistics")
	# trading partners: own prices that drift month by month, deterministic; offers pick the best
	var p = Game.new()
	var q_su: Dictionary = p.quote("EAST", "oil", 1.0, "buy", "SU")
	var q_pl: Dictionary = p.quote("EAST", "oil", 1.0, "buy", "POL")
	check(q_su["ok"] and q_pl["ok"] and absf(q_su["unit_price"] - q_pl["unit_price"]) > 1e-6, "partners quote different prices (SU %.4f, POL %.4f)" % [q_su["unit_price"], q_pl["unit_price"]])
	check(not p.quote("EAST", "oil", 1.0, "buy", "FRG")["ok"], "a Western country does not trade on the RGW market")
	p.state["clock_day"] = 200
	var q_later: Dictionary = p.quote("EAST", "oil", 1.0, "buy", "SU")
	check(absf(q_later["unit_price"] - q_su["unit_price"]) > 1e-6, "prices drift during the year (%.5f → %.5f)" % [q_su["unit_price"], q_later["unit_price"]])
	var p2 = Game.new(); p2.state["clock_day"] = 200
	check(is_equal_approx(p2.quote("EAST", "oil", 1.0, "buy", "SU")["unit_price"], q_later["unit_price"]), "fluctuation is deterministic")
	var o: Dictionary = p.trade_offers("oil", 1.0)
	var cheapest := INF; var cheapest_id := ""
	for x in o["offers"]:
		var rate: float = 1.0 if x["currency"] == "VM" else float(p.reg.market_cfg["compare_vm_per_xtr"])
		if x["buy"] > 0.0 and x["buy"] * rate < cheapest: cheapest = x["buy"] * rate; cheapest_id = x["country"]
	check(o["best_buy"] == cheapest_id and o["offers"].size() >= 4, "offers: best buy is the cheapest partner (%s of %d)" % [o["best_buy"], o["offers"].size()])
	var expect := 0.0
	for x in o["offers"]: if x["country"] == o["best_buy"]: expect = x["buy_total"]
	r = p.execute({"type": "buy", "market": "EAST", "good": "oil", "amount": 1.0, "country": o["best_buy"]})
	check(r["ok"] and absf(r["paid"] - expect) < 1e-9, "buy from a chosen partner at its quoted price (%.4f)" % expect)
	var pv: Array = p.trade_partners()
	var logged := false
	for x in pv: logged = logged or (x["id"] == o["best_buy"] and float(x["now"]["bought"]) > 0.0)
	check(logged, "the partner's trade is logged for the map routes")
	check(not p.execute({"type": "sell", "market": "THIRD", "good": "ARMS", "amount": 0.1, "country": "SU"})["ok"], "wrong market for a partner is refused")
	# market pressure: East and West are separate; buying pushes a price up, selling down; it fades
	var m = Game.new()
	var w0: float = m.quote("WEST", "RAW", 0.0, "buy")["unit_price"]
	var e0: float = m.quote("EAST", "RAW", 0.0, "buy")["unit_price"]
	m.execute({"type": "buy", "market": "EAST", "good": "RAW", "amount": 1.0, "country": "SU"})
	var e1: float = m.quote("EAST", "RAW", 0.0, "buy")["unit_price"]
	check(e1 > e0 * 1.01 and is_equal_approx(m.quote("WEST", "RAW", 0.0, "buy")["unit_price"], w0), "buying in the East raises the RGW price only (%+.1f %%)" % ((e1 / e0 - 1.0) * 100.0))
	m.state["stock"]["RAW"] = 5.0
	var s0: float = m.quote("WEST", "RAW", 0.0, "sell")["unit_price"]
	m.execute({"type": "sell", "market": "WEST", "good": "RAW", "amount": 2.0, "country": "FRG"})
	var s1: float = m.quote("WEST", "RAW", 0.0, "sell")["unit_price"]
	check(s1 < s0 and m.quote("WEST", "RAW", 0.0, "buy")["unit_price"] < w0, "selling in the West pushes the Western price down (%+.1f %%)" % ((s1 / s0 - 1.0) * 100.0))
	m.state["clock_day"] = 180
	check(TS.market_mult(m.state, m.reg, "EAST", "RAW") - 1.0 < (e1 / e0 - 1.0) * 0.5, "market pressure fades over the months")
	# small partners react more than big ones; bulk goods move less than niche goods
	var n = Game.new()
	n.execute({"type": "buy", "market": "EAST", "good": "oil", "amount": 1.0, "country": "SU"})
	n.execute({"type": "buy", "market": "EAST", "good": "oil", "amount": 1.0, "country": "HUN"})
	var su: float = TS.country_mult(n.state, n.reg, "SU", "oil") - 1.0
	var hu: float = TS.country_mult(n.state, n.reg, "HUN", "oil") - 1.0
	check(hu > su * 3.0 and su > 0.0, "a small country's price reacts more (Hungary %+.1f %%, USSR %+.1f %%)" % [hu * 100.0, su * 100.0])
	var bulk: float = TS.market_mult(n.state, n.reg, "WEST", "oil")
	n.execute({"type": "buy", "market": "WEST", "good": "oil", "amount": 1.0, "country": "NL"})
	n.execute({"type": "buy", "market": "WEST", "good": "potash", "amount": 0.5, "country": "AUT"})
	var d_oil: float = TS.market_mult(n.state, n.reg, "WEST", "oil") - bulk
	var d_pot: float = TS.market_mult(n.state, n.reg, "WEST", "potash") - 1.0
	check(d_oil < d_pot * 0.5, "bulk goods move less per lot than niche goods (oil %+.1f %%, potash %+.1f %%)" % [d_oil * 100.0, d_pot * 100.0])
	# no round trips: no partner pays more than the cheapest partner in the same currency asks
	var worst := 0.0
	for day in [0, 90, 200, 300]:
		n.state["clock_day"] = day
		for good in ["RAW", "CONS", "oil", "hard_coal", "iron_ore", "copper", "potash", "lignite", "MACH", "gas"]:
			var of: Dictionary = n.trade_offers(good, 0.0)
			for cur in ["VM", "XTR"]:
				var lo := INF; var hi := 0.0
				for x in of["offers"]:
					if x["currency"] != cur: continue
					if x["buy"] > 0.0: lo = minf(lo, x["buy"])
					hi = maxf(hi, x["sell"])
				if lo < INF: worst = maxf(worst, hi / lo)
	check(worst < 1.0, "buying from one partner and selling to another never pays (best sell / cheapest buy %.2f)" % worst)
	# long-run history: oil crises in the West, the RGW follows with the Bucharest formula's delay
	var hf := func(mk: String, good: String, y: float) -> float: return TS.history_factor(n.reg, mk, good, y)
	check(hf.call("WEST", "oil", 1974.5) > 2.0 * hf.call("WEST", "oil", 1972.5), "first oil crisis: world oil price jumps (×%.1f)" % hf.call("WEST", "oil", 1974.5))
	check(is_equal_approx(hf.call("EAST", "oil", 1974.5), 1.0) and hf.call("EAST", "oil", 1976.5) > 1.2, "RGW oil stays fixed until 1975, then follows (×%.2f in 1976)" % hf.call("EAST", "oil", 1976.5))
	check(hf.call("EAST", "oil", 1987.5) > hf.call("WEST", "oil", 1987.5), "after the 1986 collapse the RGW price lags above the world price")
	var h1 = Game.new(); h1.state["year"] = 1980
	var h2 = Game.new()
	check(h1.quote("WEST", "oil", 0.0, "buy")["unit_price"] > 2.5 * h2.quote("WEST", "oil", 0.0, "buy")["unit_price"], "prices in 1981 reflect the history")
	# monthly contracts: everything but machines; delivered each finished month at that month's price
	var k2 = Game.new()
	check(not k2.execute({"type": "set_contract", "good": "MACH", "side": "buy", "lots": 1})["ok"], "machines are not traded by contract")
	check(k2.execute({"type": "set_contract", "good": "oil", "side": "buy", "lots": 2})["ok"], "monthly oil import contract (best partner)")
	check(k2.execute({"type": "set_contract", "good": "lignite", "side": "sell", "lots": 1, "country": "FRG"})["ok"], "monthly lignite export to West Germany")
	k2.state["clock_day"] = 20
	check(k2.tick_month().is_empty(), "nothing is delivered before the first month is over")
	k2.state["clock_day"] = 100                                       # 10 April: January–March are over
	var res: Array = k2.tick_month()
	check(res.size() == 6 and absf(k2.state["stock"]["oil"] - 6.0) < 1e-6, "three months delivered: 6 Mt oil in stock (%d deliveries)" % res.size())
	check(k2.tick_month().is_empty(), "a month is delivered only once")
	check(k2.trade_contracts()["oil:buy"]["partner"] != "" and k2.trade_contracts()["oil:buy"]["auto"], "the import follows the best partner")
	var mv: Array = k2.resource_month_view()
	var lig: Dictionary = mv.filter(func(r): return r["id"] == "lignite")[0]
	check(is_equal_approx(lig["contract_export"], 5.0) and lig["net"] < lig["production"] + lig["plan_import"] - lig["consumption"], "monthly view counts the contract export (net %.2f Mt)" % lig["net"])
	k2.state["clock_day"] = 0
	k2.advance_year()
	check(absf(float(k2.state["trade"]["flows_prev"]["oil"]["imported"]) - 24.0) < 1e-6, "twelve monthly oil deliveries in the year (%.0f Mt)" % k2.state["trade"]["flows_prev"]["oil"]["imported"])
	check(float(k2.state["resources"]["last"]["lignite"]["contract_export"]) > 50.0, "lignite exported without stock comes out of production (%.0f Mt)" % k2.state["resources"]["last"]["lignite"]["contract_export"])
	check(k2.execute({"type": "set_contract", "good": "oil", "side": "buy", "lots": 0})["ok"] and not k2.trade_contracts().has("oil:buy"), "a contract ends at 0 lots")
	# bloc-exclusive goods: uranium only to the Soviet Union, coffee never from the RGW
	var x = Game.new()
	var ur: Dictionary = x.trade_offers("uranium", 25.0)
	check(ur["offers"].size() == 1 and ur["offers"][0]["country"] == "SU" and ur["best_buy"] == "", "uranium: sold only to the Soviet Union, never bought")
	var cof: Dictionary = x.trade_offers("coffee", 2.0)
	var cof_cur := {}
	for o2 in cof["offers"]: cof_cur[o2["currency"]] = true
	check(not cof_cur.has("XTR") and cof["best_buy"] != "", "coffee: only for hard currency (best from %s)" % cof["best_buy"])
	check(not x.execute({"type": "buy", "market": "WEST", "good": "coffee", "amount": 2.0, "country": "AUT"})["ok"], "Austria is no coffee partner")
	check(x.execute({"type": "set_contract", "good": "cotton", "side": "buy", "lots": 1, "country": "IND"})["ok"], "the non-aligned sell cotton now")
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
