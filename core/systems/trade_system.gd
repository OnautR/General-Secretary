extends RefCounted
## Markets: buy and sell machines, raw materials and consumer goods.
## Each market (West, East/RGW) has its own currency, prices and rules,
## so the UI can show them as separate tabs.
##
## Trades execute immediately during the year:
##   Western market (VM): paid from reserves first, the rest is added to debt.
##   RGW market (XTR):    booked on the clearing balance (may go negative up to a limit).
## Prices rise (buying) / fall (selling) with the volume traded this year.
## Imported consumer goods are released to the shops at the next year-end tick.

const Stock := preload("res://core/systems/stock_system.gd")


## Price per bn M of domestic value, averaged over the traded amount.
static func quote(st: Dictionary, reg, market_id: String, good: String, amount: float, side: String) -> Dictionary:
	var m: Dictionary = reg.market(market_id)
	if m.is_empty() or not m["goods"].has(good):
		return {"ok": false, "error": "Not traded on this market"}
	var gdef: Dictionary = m["goods"][good]
	var vol: Dictionary = st["trade"]["volume"][market_id][good]
	var e: float = m["elasticity"]
	var ref: float = gdef["volume"]
	var price: float
	var f: float = float(st.get("coldwar", {}).get("rgw_price_factor", 1.0)) if m["currency"] == "XTR" else 1.0
	if side == "buy":
		price = float(gdef["buy"]) * f * (1.0 + e * (float(vol["bought"]) + amount / 2.0) / ref)
	else:
		price = float(gdef["sell"]) / f * maxf(float(m["min_sell_mult"]), 1.0 - e * (float(vol["sold"]) + amount / 2.0) / ref)
	return {"ok": true, "unit_price": price, "total": price * amount, "currency": m["currency"]}


static func buy(st: Dictionary, reg, market_id: String, good: String, amount: float) -> Dictionary:
	if amount <= 0.0: return {"ok": false, "error": "Amount must be positive"}
	var q := quote(st, reg, market_id, good, amount, "buy")
	if not q["ok"]: return q
	var m: Dictionary = reg.market(market_id)
	if m["rules"].get("sell_only", false): return {"ok": false, "error": "This market only buys from us"}
	if float(m["goods"][good]["buy"]) <= 0.0:
		return {"ok": false, "error": m["rules"].get("no_buy_note", "Not for sale on this market")}
	var acc: Dictionary = st["accounts"]
	var cost: float = q["total"]
	if m["currency"] == "VM":
		var from_reserves := minf(float(acc["vm_reserves"]), cost)
		var on_credit := cost - from_reserves
		if on_credit > 0.0 and float(st["macro"]["DQ"]) >= float(reg.params[m["rules"]["blocked_if_debt_ratio_above"]]):
			return {"ok": false, "error": "Credit freeze: Western banks refuse new credit"}
		acc["vm_reserves"] = float(acc["vm_reserves"]) - from_reserves
		st["macro"]["D"] = float(st["macro"]["D"]) + on_credit
	else:
		if float(acc["rgw_balance"]) - cost < -float(m["rules"]["rgw_credit_limit"]):
			return {"ok": false, "error": "RGW clearing limit reached"}
		acc["rgw_balance"] = float(acc["rgw_balance"]) - cost
	Stock.add(st, good, amount, m["machine_origin"])
	st["trade"]["volume"][market_id][good]["bought"] = float(st["trade"]["volume"][market_id][good]["bought"]) + amount
	return {"ok": true, "paid": cost, "currency": m["currency"]}


## source: "stock" (all goods) or "production" (consumer goods only: taken from this year's shops).
static func sell(st: Dictionary, reg, market_id: String, good: String, amount: float, source: String = "stock") -> Dictionary:
	if amount <= 0.0: return {"ok": false, "error": "Amount must be positive"}
	var q := quote(st, reg, market_id, good, amount, "sell")
	if not q["ok"]: return q
	var m: Dictionary = reg.market(market_id)
	if source == "production":
		if good != "CONS": return {"ok": false, "error": "Only consumer goods can be sold from production"}
		var limit: float = 0.05 * float(st["macro"]["C"] if float(st["macro"]["C"]) > 0.0 else 0.71 * 109.47)
		if float(st["trade"]["year_cons_exported"]) + amount > limit:
			return {"ok": false, "error": "At most 5% of consumption can be exported per year"}
		st["trade"]["year_cons_exported"] = float(st["trade"]["year_cons_exported"]) + amount
	else:
		if not Stock.has(st, good, amount): return {"ok": false, "error": "Not enough in stock"}
		Stock.take(st, good, amount)
	var rev: float = q["total"]
	var acc: Dictionary = st["accounts"]
	if m["currency"] == "VM":
		var repay := minf(float(st["macro"]["D"]), rev)
		st["macro"]["D"] = float(st["macro"]["D"]) - repay
		acc["vm_reserves"] = float(acc["vm_reserves"]) + rev - repay
		st["trade"]["year_vm_sales"] = float(st["trade"]["year_vm_sales"]) + rev
	else:
		acc["rgw_balance"] = float(acc["rgw_balance"]) + rev
	st["trade"]["volume"][market_id][good]["sold"] = float(st["trade"]["volume"][market_id][good]["sold"]) + amount
	if good == "ARMS" and m["rules"].has("arms_side_effects") and st.has("coldwar"):
		var fx: Dictionary = m["rules"]["arms_side_effects"]
		var cw: Dictionary = st["coldwar"]
		cw["arms_vk"] = float(cw.get("arms_vk", 0.0)) + float(fx["VK"]) * amount
		cw["arms_sold"] = float(cw.get("arms_sold", 0.0)) + amount
		cw["offset"] = float(cw["offset"]) + float(fx["tension"]) * amount
		st["macro"]["MB"] = float(st["macro"]["MB"]) + float(fx["MB"]) * amount
	return {"ok": true, "received": rev, "currency": m["currency"]}


## Called at the start of the yearly tick: what trade feeds into this year.
static func begin_year(st: Dictionary, t: Dictionary) -> void:
	t["trade"] = {"cons_released": float(st["stock"]["CONS"]), "cons_exported": float(st["trade"]["year_cons_exported"]),
		"raw_released": float(st["trade"].get("raw_released", 0.0))}
	st["stock"]["CONS"] = 0.0
	st["trade"]["raw_released"] = 0.0


## Called at the end of the yearly tick: reset yearly volumes (prices recover).
static func end_year(st: Dictionary) -> void:
	for mk in st["trade"]["volume"]:
		for g in st["trade"]["volume"][mk]:
			st["trade"]["volume"][mk][g] = {"bought": 0.0, "sold": 0.0}
	st["trade"]["year_vm_sales"] = 0.0
	st["trade"]["year_cons_exported"] = 0.0


## Releases raw materials from the state reserve to ease supply bottlenecks this year.
static func release_raw(st: Dictionary, amount: float) -> Dictionary:
	if amount <= 0.0: return {"ok": false, "error": "Amount must be positive"}
	if not Stock.has(st, "RAW", amount): return {"ok": false, "error": "Not enough raw materials"}
	Stock.take(st, "RAW", amount)
	st["trade"]["raw_released"] = float(st["trade"].get("raw_released", 0.0)) + amount
	return {"ok": true}


static func _stock_amount(st: Dictionary, g: String) -> float:
	return Stock.machines_total(st) if g == "MACH" else float(st["stock"][g])


## Everything a market tab needs.
static func market_view(st: Dictionary, reg, market_id: String) -> Dictionary:
	var m: Dictionary = reg.market(market_id)
	var rows := []
	for g in m["goods"]:
		var td: Dictionary = reg.tradeable(g)
		rows.append({"good": g, "name": td["name"], "unit": td["unit"], "lot": td["lot"], "stock": _stock_amount(st, g),
			"buy_price": quote(st, reg, market_id, g, 0.0, "buy")["unit_price"],
			"sell_price": quote(st, reg, market_id, g, 0.0, "sell")["unit_price"],
			"bought": st["trade"]["volume"][market_id][g]["bought"], "sold": st["trade"]["volume"][market_id][g]["sold"]})
	var acc: Dictionary = st["accounts"]
	var balance := {"VM": {"debt": st["macro"]["D"], "reserves": acc["vm_reserves"]}, "XTR": {"balance": acc["rgw_balance"]}}
	return {"id": market_id, "name": m["name"], "currency": m["currency"], "goods": rows, "account": balance[m["currency"]],
		"sell_only": m["rules"].get("sell_only", false), "note": m["rules"].get("note", "")}
