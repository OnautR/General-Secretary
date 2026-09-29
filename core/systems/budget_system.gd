extends RefCounted
## State budget and hard-currency (Valuta) account: the player's settings and their side effects.
## The yearly numbers themselves are computed in EconomySystem.allocation, which writes
##   macro.rev_lines / macro.exp_lines   – state budget in bn M, by line (data/economy.json)
##   macro.vm_in / macro.vm_out          – Valuta account in bn VM, by line
## Settings live in state["budget"] (see data/economy.json "settings"); change them with
## the command {"type": "set_budget", "key": …, "value": …}.


static func default_settings(reg) -> Dictionary:
	var out := {}
	for s in reg.economy["settings"]:
		out[s["key"]] = float(s["default"])
	return out


static func init_state(st: Dictionary, reg) -> void:
	st["budget"] = default_settings(reg)
	st["budget_state"] = {"price_level_prev": 0, "internal_debt": 0.0, "vm_unpaid": 0.0}


static func setting(st: Dictionary, key: String) -> float:
	return float(st["budget"][key])


## Command: change one budget setting (clamped and snapped to its step).
static func set_value(st: Dictionary, reg, key: String, value: float) -> Dictionary:
	var d: Dictionary = reg.setting(key)
	if d.is_empty(): return {"ok": false, "error": "Unknown budget setting " + key}
	var step: float = float(d["step"])
	var v := clampf(snappedf(value, step), float(d["min"]), float(d["max"]))
	st["budget"][key] = v
	return {"ok": true, "value": v}


## Shares of national income spent on each adjustable line (this year's settings).
static func share(st: Dictionary, key: String) -> float:
	return float(st["budget"].get(key, 0.0))


static func price_level(st: Dictionary) -> int:
	return int(round(float(st["budget"]["prices"])))


## Step 2 of the tick: what the settings do to this year's buff channels.
##   social spending → mood & loyalty · science → modernisation effect & growth
##   price policy → mood (a rise hurts once more) · spare-part debts → nothing here (see MachinerySystem)
static func apply_buffs(st: Dictionary, reg, t: Dictionary) -> void:
	var b: Dictionary = t["buffs"]
	var pl: Dictionary = reg.economy["price_levels"]
	var soc: float = (share(st, "social") - reg.ep("social_ref")) * 100.0
	b["SAT"] += soc * reg.ep("social_SAT_per_pct")
	b["LOY"] += soc * reg.ep("social_LOY_per_pct")
	var sci: float = (share(st, "science") - reg.ep("science_ref")) * 100.0
	b["MODEFF"] += sci * reg.ep("science_MODEFF_per_pct")
	b["TFP"] += sci * reg.ep("science_TFP_per_pct")
	var lvl := price_level(st)
	b["SAT"] += float(pl["SAT"][lvl])
	var bs: Dictionary = st["budget_state"]
	var raised: int = maxi(0, lvl - int(bs["price_level_prev"]))
	if raised > 0:
		b["SAT"] += float(pl["raise_SAT"]) * raised
		t["events"].append({"type": "prices", "text": "Shop prices rise – people queue, grumble and hoard."})
	bs["price_level_prev"] = lvl


## Everything the budget screen needs: settings with ranges, and this year's estimate.
static func view(st: Dictionary, reg, projection: Dictionary) -> Dictionary:
	var src: Dictionary = projection if not projection.is_empty() else st["macro"]
	var settings := []
	for s in reg.economy["settings"]:
		var e: Dictionary = s.duplicate()
		e["value"] = setting(st, s["key"])
		settings.append(e)
	var rev := []
	for l in reg.economy["revenue_lines"]:
		rev.append({"id": l["id"], "name": l["name"], "value": float(src.get("rev_lines", {}).get(l["id"], 0.0))})
	var spend := []
	for l in reg.economy["spending_lines"]:
		var setting_key := ""
		for s in reg.economy["settings"]:
			if s.get("line", "") == l["id"]: setting_key = s["key"]
		spend.append({"id": l["id"], "name": l["name"], "value": float(src.get("exp_lines", {}).get(l["id"], 0.0)), "setting": setting_key})
	var vin := []
	for l in reg.economy["valuta_lines"]["income"]:
		vin.append({"id": l["id"], "name": l["name"], "value": float(src.get("vm_in", {}).get(l["id"], 0.0))})
	var vout := []
	for l in reg.economy["valuta_lines"]["spending"]:
		vout.append({"id": l["id"], "name": l["name"], "value": float(src.get("vm_out", {}).get(l["id"], 0.0))})
	return {"settings": settings, "revenue": rev, "spending": spend, "vm_in": vin, "vm_out": vout,
		"Rev": float(src.get("Rev", 0.0)), "Exp": float(src.get("Exp", 0.0)), "Bal": float(src.get("Bal", 0.0)),
		"NI": float(src.get("NI", 0.0)), "C": float(src.get("C", 0.0)), "KU": float(src.get("KU", 0.0)),
		"D": float(src.get("D", 0.0)), "DQ": float(src.get("DQ", 0.0)), "Ex": float(src.get("Ex", 0.0)),
		"vm_balance": float(src.get("vm_balance", 0.0)), "reserves": float(st["accounts"]["vm_reserves"]),
		"internal_debt": float(src.get("internal_debt", st["budget_state"]["internal_debt"])),
		"machines": src.get("machines", {}), "credit_freeze": float(st["macro"]["DQ"]) >= float(reg.params["dq_krit"]),
		"estimate": not projection.is_empty()}
