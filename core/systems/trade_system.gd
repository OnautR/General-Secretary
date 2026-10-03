extends RefCounted
## Markets: buy and sell machines, raw materials and consumer goods.
## Separate markets for West (VM), East/RGW (XTR) and the non-aligned world (VM, buys only).
##
## Trades execute immediately during the year:
##   Western market (VM): paid from reserves first, the rest is added to debt.
##   RGW market (XTR):    booked on the clearing balance (may go negative up to a limit).
## Imported consumer goods are released to the shops at the next year-end tick.
##
## Price of a good with a partner country =
##   base price × history × market pressure × leaning × monthly drift × country pressure   (sell: capped)
##   history          – long-run real price level since 1971 (markets.json history: oil crises, 1986
##                      collapse …); the RGW follows the world market by the Bucharest formula (from 1975
##                      the average of the previous five years), so Eastern prices lag behind
##   market pressure  – buying in a market pushes the good's price up there, selling pushes it down:
##                      1 + elasticity × pressure / volume (volume = depth: bulk goods move less);
##                      the pressure fades with the market's half_life_days (trade.pressure)
##   country pressure – the same per partner, stronger: country_elasticity / size, so small countries
##                      react more than big ones; fades with country_half_life_days (trade.country_pressure)
##   drift            – ±swing / sqrt(size), smooth between monthly values of a seeded RNG (trade.seed)
##   sell cap         – no partner pays more than the cheapest partner in the same currency asks,
##                      minus arbitrage_margin, so buying from one and selling to another never pays.
## Everything is deterministic and lives in the state, so save/load and replays are exact.
##
## Contracts: everything except machines is traded as standing monthly contracts (trade.contracts,
## one per "good:side", lots per month, a pinned partner or "" = the best offer each month). Each
## finished month runs every contract at that month's prices (run_months – called by the clock at a
## month change and by the yearly tick for the rest of the year). Resources exported without stock come
## out of production (trade.export_due, added to the year's demand). Machines raise productivity and are
## bought once, lot by lot.

const Stock := preload("res://core/systems/stock_system.gd")


## Calendar year as a fraction (the running year is state.year + 1).
static func year_now(st: Dictionary) -> float:
	return float(st["year"]) + 1.0 + float(st.get("clock_day", 0)) / 365.0


## Long-run price level of a good in a market at time t (1 = 1971), from markets.json "history".
static func history_factor(reg, market_id: String, good: String, t: float) -> float:
	var h: Dictionary = reg.market_cfg.get("history", {}).get(market_id, {})
	var series: Array = h.get("goods", {}).get(good, [])
	if not series.is_empty(): return _interp(series, t)
	if not h.has("follows"): return 1.0
	var lag := int(h.get("lag_years", 0))
	if lag <= 0: return history_factor(reg, h["follows"], good, t)
	var y := floori(t)
	if y < int(h.get("from", 0)): return 1.0
	var sum := 0.0
	for i in lag: sum += history_factor(reg, h["follows"], good, float(y - lag + i) + 0.5)
	return sum / lag


## What drives the price level now: the latest note of the series (within three years), or the formula.
static func history_note(reg, market_id: String, good: String, t: float) -> String:
	var h: Dictionary = reg.market_cfg.get("history", {}).get(market_id, {})
	var series: Array = h.get("goods", {}).get(good, [])
	if series.is_empty() and h.has("follows"):
		var lag := int(h.get("lag_years", 0))
		if lag <= 0: return history_note(reg, h["follows"], good, t)
		var y := floori(t)
		return (str(h.get("note", "")) % [y - lag, y - 1]) if y >= int(h.get("from", 0)) and h.has("note") else ""
	var note := ""
	for pt in series:
		if float(pt[0]) <= t and t - float(pt[0]) < 3.0 and pt.size() > 2: note = pt[2]
	return note


static func _interp(series: Array, t: float) -> float:
	if t <= float(series[0][0]): return float(series[0][1])
	for i in range(1, series.size()):
		if t <= float(series[i][0]):
			var a: Array = series[i - 1]; var b: Array = series[i]
			return lerpf(float(a[1]), float(b[1]), (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1e-6))
	return float(series[-1][1])


## Days since 1 January 1971 (the running year is state.year + 1).
static func _today(st: Dictionary) -> float:
	return (float(st["year"]) + 1.0 - 1971.0) * 365.0 + float(st.get("clock_day", 0))


## Pressure left today of a {p, day} record: it halves every `half_life` days.
static func _faded(rec: Dictionary, half_life: float, today: float) -> float:
	if rec.is_empty(): return 0.0
	return float(rec["p"]) * pow(0.5, maxf(0.0, today - float(rec["day"])) / maxf(half_life, 1.0))


## Net amount bought (+) / sold (−) of a good in a market, faded to today.
static func market_pressure(st: Dictionary, reg, market_id: String, good: String) -> float:
	var rec: Dictionary = st["trade"].get("pressure", {}).get(market_id, {}).get(good, {})
	return _faded(rec, float(reg.market(market_id).get("half_life_days", 120.0)), _today(st))


## The same for one partner country.
static func country_pressure(st: Dictionary, reg, country_id: String, good: String) -> float:
	var rec: Dictionary = st["trade"].get("country_pressure", {}).get(country_id, {}).get(good, {})
	return _faded(rec, float(reg.market_cfg.get("country_half_life_days", 60.0)), _today(st))


static func _push(st: Dictionary, bucket: String, key: String, good: String, amount: float, half_life: float) -> void:
	var tr: Dictionary = st["trade"]
	if not tr.has(bucket): tr[bucket] = {}
	if not tr[bucket].has(key): tr[bucket][key] = {}
	var today := _today(st)
	tr[bucket][key][good] = {"p": _faded(tr[bucket][key].get(good, {}), half_life, today) + amount, "day": today}


## Records a trade: market and (if given) country pressure move by +amount (buy) / −amount (sell).
static func _record(st: Dictionary, reg, market_id: String, country: String, good: String, amount: float) -> void:
	_push(st, "pressure", market_id, good, amount, float(reg.market(market_id).get("half_life_days", 120.0)))
	if country != "":
		_push(st, "country_pressure", country, good, amount, float(reg.market_cfg.get("country_half_life_days", 60.0)))


## Price multiplier of the market for a good at pressure p (plus half the trade being quoted).
static func market_mult(st: Dictionary, reg, market_id: String, good: String, extra: float = 0.0) -> float:
	var m: Dictionary = reg.market(market_id)
	var p := market_pressure(st, reg, market_id, good) + extra
	return clampf(1.0 + float(m["elasticity"]) * p / float(m["goods"][good]["volume"]),
		float(m.get("min_sell_mult", 0.5)), float(m.get("max_mult", 2.0)))


## Price multiplier of a partner from its own pressure: small countries react more.
static func country_mult(st: Dictionary, reg, country_id: String, good: String, extra: float = 0.0) -> float:
	var c: Dictionary = reg.country(country_id)
	var vol := float(reg.market(c["market"])["goods"][good]["volume"])
	var e := float(reg.market_cfg.get("country_elasticity", 0.8)) / maxf(float(c.get("size", 1.0)), 0.1)
	return clampf(1.0 + e * (country_pressure(st, reg, country_id, good) + extra) / vol, 0.6, 2.0)


## Leaning (prices[good] or prices.all) times the monthly drift of up to ±swing / sqrt(size),
## smoothly interpolated between monthly values.
static func country_factor(st: Dictionary, reg, country_id: String, good: String) -> float:
	var c: Dictionary = reg.country(country_id)
	if c.is_empty(): return 1.0
	var pr: Dictionary = c.get("prices", {})
	var base := float(pr.get(good, pr.get("all", 1.0)))
	var swing := float(reg.market_cfg.get("swing", 0.0)) * clampf(1.0 / sqrt(maxf(float(c.get("size", 1.0)), 0.1)), 0.6, 1.6)
	var months := (float(st["year"]) + 1.0 - 1971.0) * 12.0 + float(st.get("clock_day", 0)) / (365.0 / 12.0)
	var m0 := floorf(months)
	var f := months - m0
	f = f * f * (3.0 - 2.0 * f)
	var sd := int(st["trade"].get("seed", 1971))
	var a := _noise(sd, country_id, good, int(m0))
	var b := _noise(sd, country_id, good, int(m0) + 1)
	return base * (1.0 + swing * lerpf(a, b, f))


## Deterministic value in [-1, 1] per partner, good and month.
static func _noise(sd: int, country_id: String, good: String, month: int) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d:%s:%s:%d" % [sd, country_id, good, month])
	return r.randf_range(-1.0, 1.0)


## True if the country belongs to the market and trades the good there (a market good with "partners"
## – uranium, coffee, cotton … – is traded only with those countries).
static func trades(reg, country_id: String, market_id: String, good: String) -> bool:
	var c: Dictionary = reg.country(country_id)
	if c.is_empty() or c["market"] != market_id or (c.has("goods") and not good in c["goods"]): return false
	var gd: Dictionary = reg.market(market_id)["goods"].get(good, {})
	return not gd.has("partners") or country_id in gd["partners"]


## Price per bn M of domestic value, averaged over the traded amount (the pressure the trade
## itself adds counts half). With `country`, that partner's price; without, the plain market price.
static func quote(st: Dictionary, reg, market_id: String, good: String, amount: float, side: String, country: String = "") -> Dictionary:
	var m: Dictionary = reg.market(market_id)
	if m.is_empty() or not m["goods"].has(good):
		return {"ok": false, "error": "Not traded on this market"}
	if country != "" and not trades(reg, country, market_id, good):
		return {"ok": false, "error": "%s does not trade this" % reg.country(country).get("name", country)}
	var gdef: Dictionary = m["goods"][good]
	var half := amount / 2.0 * (1.0 if side == "buy" else -1.0)
	var f: float = float(st.get("coldwar", {}).get("rgw_price_factor", 1.0)) if m["currency"] == "XTR" else 1.0
	var price: float = (float(gdef["buy"]) * f if side == "buy" else float(gdef["sell"]) / f) * market_mult(st, reg, market_id, good, half) \
		* history_factor(reg, market_id, good, year_now(st))
	if country != "":
		price *= country_factor(st, reg, country, good) * country_mult(st, reg, country, good, half)
		if side == "sell": price = minf(price, _sell_cap(st, reg, m["currency"], good))
	return {"ok": true, "unit_price": price, "total": price * amount, "currency": m["currency"]}


## Highest price any partner pays in this currency: the cheapest partner's asking price minus the margin.
static func _sell_cap(st: Dictionary, reg, currency: String, good: String) -> float:
	var cap := INF
	for c in reg.countries:
		var m: Dictionary = reg.market(c["market"])
		if m["currency"] != currency or m["rules"].get("sell_only", false) or not m["goods"].has(good) or not trades(reg, c["id"], m["id"], good): continue
		if float(m["goods"][good].get("buy", 0.0)) <= 0.0: continue
		cap = minf(cap, float(quote(st, reg, m["id"], good, 0.0, "buy", c["id"])["unit_price"]))
	return cap * (1.0 - float(reg.market_cfg.get("arbitrage_margin", 0.0)))


static func buy(st: Dictionary, reg, market_id: String, good: String, amount: float, country: String = "") -> Dictionary:
	if amount <= 0.0: return {"ok": false, "error": "Amount must be positive"}
	var q := quote(st, reg, market_id, good, amount, "buy", country)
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
	_record(st, reg, market_id, country, good, amount)
	_log_partner(st, country, "bought", cost)
	return {"ok": true, "paid": cost, "currency": m["currency"], "country": country}


## source: "stock" (all goods) or "production" (consumer goods only: taken from this year's shops).
static func sell(st: Dictionary, reg, market_id: String, good: String, amount: float, source: String = "stock", country: String = "") -> Dictionary:
	if amount <= 0.0: return {"ok": false, "error": "Amount must be positive"}
	var q := quote(st, reg, market_id, good, amount, "sell", country)
	if not q["ok"]: return q
	var m: Dictionary = reg.market(market_id)
	if source == "production" and reg.resource(good).size() > 0:
		# resources: exported out of this year's output – the yearly balance counts it as demand
		var due: Dictionary = st["trade"].get("export_due", {})
		due[good] = float(due.get(good, 0.0)) + amount
		st["trade"]["export_due"] = due
	elif source == "production":
		if good != "CONS": return {"ok": false, "error": "Only consumer goods and resources can be sold from production"}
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
	_record(st, reg, market_id, country, good, -amount)
	_log_partner(st, country, "sold", rev)
	return {"ok": true, "received": rev, "currency": m["currency"], "country": country}


## This year's trade per partner (in its currency) – the map draws the routes from it.
static func _log_partner(st: Dictionary, country: String, side: String, value: float) -> void:
	if country == "": return
	if not st["trade"].has("partners"): st["trade"]["partners"] = {}
	var p: Dictionary = st["trade"]["partners"]
	if not p.has(country): p[country] = {"bought": 0.0, "sold": 0.0}
	p[country][side] = float(p[country][side]) + value


## Called at the start of the yearly tick: what trade feeds into this year.
static func begin_year(st: Dictionary, t: Dictionary) -> void:
	t["trade"] = {"cons_released": float(st["stock"]["CONS"]), "cons_exported": float(st["trade"]["year_cons_exported"]),
		"raw_released": float(st["trade"].get("raw_released", 0.0))}
	st["stock"]["CONS"] = 0.0
	st["trade"]["raw_released"] = 0.0


## Called at the end of the yearly tick: reset this year's trade statistics (prices recover on their own).
static func end_year(st: Dictionary) -> void:
	for mk in st["trade"]["volume"]:
		for g in st["trade"]["volume"][mk]:
			st["trade"]["volume"][mk][g] = {"bought": 0.0, "sold": 0.0}
	st["trade"]["year_vm_sales"] = 0.0
	st["trade"]["year_cons_exported"] = 0.0
	st["trade"]["partners_prev"] = st["trade"].get("partners", {})
	st["trade"]["partners"] = {}
	st["trade"]["flows_prev"] = st["trade"].get("flows", {})
	st["trade"]["flows"] = {}


# ---------------- monthly contracts ----------------
## Month number since January 1971 of month m (0–11) of the running year.
static func month_index(st: Dictionary, m: int) -> int:
	return (int(st["year"]) + 1 - 1971) * 12 + m


static func month_of_day(day: float) -> int:
	return mini(int(day / (365.0 / 12.0)), 11)


## Last month that is over (runs on the first day of the next month).
static func last_finished_month(st: Dictionary) -> int:
	return month_index(st, month_of_day(float(st.get("clock_day", 0)))) - 1


## Starts, changes or (lots = 0) ends the monthly contract for a good and side.
## country "" = the best offer each month; otherwise that partner (pinned).
static func set_contract(st: Dictionary, reg, good: String, side: String, lots: int, country: String = "") -> Dictionary:
	if good == "MACH": return {"ok": false, "error": "Machines raise productivity – they are bought once, lot by lot, not by contract"}
	if not side in ["buy", "sell"] or reg.tradeable(good).is_empty(): return {"ok": false, "error": "Unknown contract"}
	var cs: Dictionary = st["trade"].get("contracts", {})
	st["trade"]["contracts"] = cs
	var key := good + ":" + side
	lots = clampi(lots, 0, int(reg.market_cfg.get("contract_max_lots", 10)))
	if lots == 0:
		cs.erase(key)
		return {"ok": true}
	if country != "":
		var c: Dictionary = reg.country(country)
		if c.is_empty() or not trades(reg, country, c["market"], good) or not reg.market(c["market"])["goods"].has(good):
			return {"ok": false, "error": "%s does not trade this" % c.get("name", country)}
		var m: Dictionary = reg.market(c["market"])
		if side == "buy" and (m["rules"].get("sell_only", false) or float(m["goods"][good]["buy"]) <= 0.0):
			return {"ok": false, "error": "%s does not sell this to us" % c["name"]}
	elif offers(st, reg, good, 0.0)["best_" + side] == "":
		return {"ok": false, "error": "Nobody trades this"}
	if not st["trade"].has("month_done"): st["trade"]["month_done"] = last_finished_month(st)
	cs[key] = {"good": good, "side": side, "lots": lots, "country": country}
	return {"ok": true}


## Runs every contract for each month up to `upto` that has not run yet. Returns the results
## [{key, month, ok, country, amount, value, currency, error}] (the UI reports failures).
static func run_months(st: Dictionary, reg, upto: int) -> Array:
	var tr: Dictionary = st["trade"]
	var done := int(tr.get("month_done", upto))
	var out := []
	if upto <= done:
		tr["month_done"] = done
		return out
	var day0 = st.get("clock_day", 0)
	var keys: Array = tr.get("contracts", {}).keys()
	keys.sort()
	for mi in range(done + 1, upto + 1):
		var m := mi - month_index(st, 0)
		if m >= 0 and m < 12: st["clock_day"] = int((m + 0.5) * 365.0 / 12.0)   # prices of that month
		for key in keys:
			var r := _run_contract(st, reg, tr["contracts"][key])
			r["key"] = key; r["month"] = mi
			out.append(r)
		tr["month_done"] = mi
	st["clock_day"] = day0
	tr["last_month"] = out.filter(func(r): return int(r["month"]) == upto)
	return out


static func _run_contract(st: Dictionary, reg, c: Dictionary) -> Dictionary:
	var good: String = c["good"]; var side: String = c["side"]
	var amount: float = float(reg.tradeable(good)["lot"]) * int(c["lots"])
	var cid: String = c["country"]
	if cid == "": cid = offers(st, reg, good, amount)["best_" + side]
	if cid == "": return {"ok": false, "country": "", "amount": amount, "error": "Nobody trades this"}
	var mk: String = reg.country(cid)["market"]
	var r: Dictionary
	if side == "buy":
		r = buy(st, reg, mk, good, amount, cid)
	else:
		var src := "stock"
		if not Stock.has(st, good, amount) and (good == "CONS" or not reg.resource(good).is_empty()): src = "production"
		r = sell(st, reg, mk, good, amount, src, cid)
	var out := {"ok": r["ok"], "country": cid, "amount": amount, "currency": reg.market(mk)["currency"],
		"value": float(r.get("paid", r.get("received", 0.0))), "error": str(r.get("error", ""))}
	if r["ok"]:
		var fl: Dictionary = st["trade"].get("flows", {})
		st["trade"]["flows"] = fl
		if not fl.has(good): fl[good] = {"imported": 0.0, "exported": 0.0}
		fl[good]["imported" if side == "buy" else "exported"] = float(fl[good]["imported" if side == "buy" else "exported"]) + amount
	return out


## Running contracts with their current partner, price and last month's result (Trade panel).
static func contracts_view(st: Dictionary, reg) -> Dictionary:
	var out := {}
	var last := {}
	for r in st["trade"].get("last_month", []): last[r["key"]] = r
	for key in st["trade"].get("contracts", {}):
		var c: Dictionary = st["trade"]["contracts"][key]
		var amount: float = float(reg.tradeable(c["good"])["lot"]) * int(c["lots"])
		var cid: String = c["country"] if c["country"] != "" else offers(st, reg, c["good"], amount)["best_" + c["side"]]
		var v: Dictionary = c.duplicate()
		v["amount"] = amount; v["partner"] = cid; v["auto"] = c["country"] == ""
		if cid != "":
			var mk: String = reg.country(cid)["market"]
			var q := quote(st, reg, mk, c["good"], amount, c["side"], cid)
			v["monthly"] = q.get("total", 0.0); v["currency"] = reg.market(mk)["currency"]; v["partner_name"] = reg.country(cid)["name"]
		v["last"] = last.get(key, {})
		out[key] = v
	return out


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


## Why buying now would fail (credit freeze, clearing limit), "" if it would go through.
static func _blocked(st: Dictionary, reg, m: Dictionary, cost: float) -> String:
	var acc: Dictionary = st["accounts"]
	if m["currency"] == "VM":
		if cost > float(acc["vm_reserves"]) and float(st["macro"]["DQ"]) >= float(reg.params[m["rules"].get("blocked_if_debt_ratio_above", "dq_krit")]):
			return "Credit freeze"
	elif float(acc["rgw_balance"]) - cost < -float(m["rules"].get("rgw_credit_limit", 1e9)):
		return "Clearing limit"
	return ""


## Every partner's offer for one good (prices for `amount`), and the best one to buy from and
## to sell to. Offers in transfer roubles are ranked at compare_vm_per_xtr; blocked offers last.
static func offers(st: Dictionary, reg, good: String, amount: float) -> Dictionary:
	var td: Dictionary = reg.tradeable(good)
	var rate := float(reg.market_cfg.get("compare_vm_per_xtr", 1.0))
	var out := []
	var best_buy := ""; var best_sell := ""
	var bb := INF; var bs := -INF
	for c in reg.countries:
		var m: Dictionary = reg.market(c["market"])
		if not trades(reg, c["id"], m["id"], good) or not m["goods"].has(good): continue
		var r := 1.0 if m["currency"] == "VM" else rate
		var can_buy: bool = not m["rules"].get("sell_only", false) and float(m["goods"][good]["buy"]) > 0.0
		var o := {"country": c["id"], "name": c["name"], "capital": c["capital"], "flag": c["flag"], "market": m["id"],
			"market_name": m["name"], "currency": m["currency"], "buy": -1.0, "buy_total": 0.0, "blocked": "",
			"sell": 0.0, "sell_total": 0.0, "market_move": market_mult(st, reg, m["id"], good) - 1.0,
			"country_move": country_mult(st, reg, c["id"], good) - 1.0}
		if can_buy:
			var qb := quote(st, reg, m["id"], good, amount, "buy", c["id"])
			o["buy"] = qb["unit_price"]; o["buy_total"] = qb["total"]
			o["blocked"] = _blocked(st, reg, m, qb["total"])
			var score: float = float(qb["unit_price"]) * r + (1e6 if o["blocked"] != "" else 0.0)
			if score < bb: bb = score; best_buy = c["id"]
		var qs := quote(st, reg, m["id"], good, amount, "sell", c["id"])
		o["sell"] = qs["unit_price"]; o["sell_total"] = qs["total"]
		if float(qs["unit_price"]) * r > bs: bs = float(qs["unit_price"]) * r; best_sell = c["id"]
		out.append(o)
	var trend := {}
	for m in reg.markets:
		if m["goods"].has(good):
			var t := year_now(st)
			trend[m["id"]] = {"name": m["name"], "level": history_factor(reg, m["id"], good, t), "note": history_note(reg, m["id"], good, t)}
	return {"good": good, "name": td["name"], "unit": td["unit"], "lot": td["lot"], "stock": _stock_amount(st, good),
		"offers": out, "best_buy": best_buy, "best_sell": best_sell, "trend": trend}


## Trading partners with this and last year's trade and the goods they currently offer best.
static func partners_view(st: Dictionary, reg) -> Array:
	var now: Dictionary = st["trade"].get("partners", {})
	var prev: Dictionary = st["trade"].get("partners_prev", {})
	var best := {}
	var goods := []
	for m in reg.markets:
		for g in m["goods"]:
			if not g in goods: goods.append(g)
	for g in goods:
		var o := offers(st, reg, g, 0.0)
		for k in [["best_buy", "buy"], ["best_sell", "sell"]]:
			if o[k[0]] == "": continue
			if not best.has(o[k[0]]): best[o[k[0]]] = {"buy": [], "sell": []}
			best[o[k[0]]][k[1]].append(o["name"])
	var out := []
	for c in reg.countries:
		var m: Dictionary = reg.market(c["market"])
		out.append({"id": c["id"], "name": c["name"], "capital": c["capital"], "lonlat": c["lonlat"], "flag": c["flag"],
			"market": m["id"], "market_name": m["name"], "currency": m["currency"], "note": c.get("note", ""),
			"now": now.get(c["id"], {"bought": 0.0, "sold": 0.0}), "prev": prev.get(c["id"], {"bought": 0.0, "sold": 0.0}),
			"best_buy": best.get(c["id"], {}).get("buy", []), "best_sell": best.get(c["id"], {}).get("sell", [])})
	return out
