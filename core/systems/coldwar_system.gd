extends RefCounted
## Cold War, military and Eastern bloc (data/coldwar.json).
##   Tension      = historical baseline + your own offset (decays yearly). The offset makes Western
##                  credit dearer and lowers negotiating power.
##   Defence      = level 0–3 (2 = historical). Costs/frees resources, pleases/angers Moscow + security.
##   Border       = level 0–3 (2 = historical). Emigration vs. negotiating power and satisfaction.
##   Intervention = before 1985: reforms + bad Moscow relations build pressure; at the limit the
##                  Soviet Union intervenes (failure state). From 1985 Moscow rewards reforms.
##   Eastern bloc = relation + influence per country; reforms please reformist and annoy orthodox
##                  regimes; good relations lower RGW prices and help with Moscow.
## Every effect is a deviation from the historical baseline (defence level 2, border level 2).

const Principles := preload("res://core/systems/principle_system.gd")


static func init_state(st: Dictionary, reg) -> void:
	var cw: Dictionary = reg.coldwar
	var bloc := {}
	for c in cw["bloc"]["countries"]:
		bloc[c["id"]] = {"relation": float(c["relation"]), "influence": 10.0}
	st["coldwar"] = {"arms_vk": 0.0, "arms_sold": 0.0, "offset": 0.0, "tension": float(cw["tension_history"]["1971"]), "defence": 2, "border": 2,
		"pressure": 0.0, "bloc": bloc, "actions": {}, "rgw_price_factor": 1.0, "intervened": false}


static func reform_score(st: Dictionary, reg) -> float:
	var iv: Dictionary = reg.coldwar["intervention"]
	var s := 0.0
	for k in iv["reform_policies"]:
		s += float(st["policies"]["effective"].get(k, 0.0))
	for k in iv["reform_modules"]:
		s += float(st["modules"]["level"].get(k, 0)) / 3.0
	return s + Principles.reform(st, reg)


static func avg_relation_gap(st: Dictionary, reg) -> float:
	var gap := 0.0
	var n := 0
	for c in reg.coldwar["bloc"]["countries"]:
		gap += float(st["coldwar"]["bloc"][c["id"]]["relation"]) - float(c["relation"])
		n += 1
	return gap / n


static func avg_influence(st: Dictionary) -> float:
	var s := 0.0
	for id in st["coldwar"]["bloc"]:
		s += float(st["coldwar"]["bloc"][id]["influence"])
	return s / st["coldwar"]["bloc"].size()


## Step 2 of the tick: effects of the current settings on this year's buff channels.
static func apply_buffs(st: Dictionary, reg, t: Dictionary) -> void:
	var cw: Dictionary = reg.coldwar
	var s: Dictionary = st["coldwar"]
	var b: Dictionary = t["buffs"]
	var d: Dictionary = cw["defence"]["levels"][int(s["defence"])]
	# the defence budget itself is a line of the state budget (EconomySystem.allocation)
	b["MB"] += float(d["MB"]); b["PB"] += float(d["PB"])
	var bo: Dictionary = cw["border"]["levels"][int(s["border"])]
	b["EMIG"] += float(bo["EMIG"]); b["COST"] += float(bo["COST"]); b["VK"] += float(bo["VK"]); b["SAT"] += float(bo["SAT"])
	st["interest_extra"] = float(s["offset"]) * float(cw["tension"]["interest_per_point"])
	b["VK"] += float(s["offset"]) * float(cw["tension"]["vk_per_point"])
	b["MB"] += avg_relation_gap(st, reg) * float(cw["bloc"]["mb_per_point"])
	b["VK"] += float(s.get("arms_vk", 0.0))
	if int(t["year"]) >= int(cw["intervention"]["gorbachev_year"]):
		b["MB"] += reform_score(st, reg) * float(cw["intervention"]["gorbachev_mb_per_reform"])


## After politics: tension, Eastern bloc drift, intervention pressure, values for the UI.
static func end_year(st: Dictionary, reg, t: Dictionary) -> void:
	var cw: Dictionary = reg.coldwar
	var s: Dictionary = st["coldwar"]
	var y: int = t["year"]
	var n: Dictionary = t["new"]
	var d: Dictionary = cw["defence"]["levels"][int(s["defence"])]
	var bo: Dictionary = cw["border"]["levels"][int(s["border"])]
	if st.has("laws") and st["laws"]["factions"].has("SEC"):
		var fs: Dictionary = st["laws"]["factions"]["SEC"]
		fs["discontent"] = clampf(float(fs["discontent"]) + float(d["sec_discontent"]), 0.0, 100.0)
	# tension
	s["offset"] = float(s["offset"]) * float(cw["tension"]["offset_decay"]) + float(d["tension"]) + float(bo["tension"]) + Principles.tension(st, reg)
	var hist: float = float(cw["tension_history"].get(str(y + 1), cw["tension_history"].get(str(y), 50)))
	s["tension"] = clampf(hist + float(s["offset"]), 0.0, 100.0)
	# Eastern bloc
	var reform := reform_score(st, reg)
	var bc: Dictionary = cw["bloc"]
	for c in bc["countries"]:
		var r: Dictionary = s["bloc"][c["id"]]
		r["relation"] = clampf(float(r["relation"]) + float(bc["drift"]) * (float(c["relation"]) - float(r["relation"]))
			+ float(c["stance"]) * reform * float(bc["ideology_per_reform"]), 0.0, 100.0)
		r["influence"] = float(r["influence"]) * (1.0 - float(bc["influence_decay"]))
	s["rgw_price_factor"] = 1.0 + avg_relation_gap(st, reg) * float(bc["rgw_price_per_point"])
	s["actions"] = {}
	# arms works: part of their output is free for export, the rest equips the NVA
	var arms := 0.0
	for fd in preload("res://core/systems/industry_system.gd").works(st, reg):
		if fd["kombinat"] == "ARMS": arms += float(st["factories"][fd["id"]]["actual"])
	var exp_share: float = float(d.get("arms_export_share", 0.3))
	st["stock"]["ARMS"] = float(st["stock"].get("ARMS", 0.0)) + arms * exp_share
	s["arms_output"] = arms; s["arms_for_export"] = arms * exp_share
	s["arms_vk"] = float(s.get("arms_vk", 0.0)) * float(cw["arms"]["vk_decay"])
	s["arms_sold"] = 0.0
	# Soviet intervention
	var iv: Dictionary = cw["intervention"]
	if y < int(iv["gorbachev_year"]):
		var gap := maxf(0.0, float(iv["mb_threshold"]) - float(n["MB"]))
		s["pressure"] = maxf(0.0, float(s["pressure"]) + gap * float(iv["per_point"]) * reform - float(iv["decay"])
			- avg_influence(st) * float(iv["bloc_influence_relief"]))
	else:
		s["pressure"] = 0.0
	if float(s["pressure"]) >= float(iv["limit"]):
		s["intervened"] = true
		n["status"] = "Soviet intervention"
		t["events"].append({"type": "intervention", "text": "Soviet troops take control. You are removed from office."})
	n.merge({"tension": s["tension"], "intervention": s["pressure"], "border_level": float(s["border"]), "defence_level": float(s["defence"])}, true)


static func set_level(st: Dictionary, which: String, level: int) -> Dictionary:
	if not which in ["defence", "border"]:
		return {"ok": false, "error": "Unknown setting"}
	st["coldwar"][which] = clampi(level, 0, 3)
	return {"ok": true}


static func bloc_action(st: Dictionary, reg, country: String, action_id: String) -> Dictionary:
	var s: Dictionary = st["coldwar"]
	if not s["bloc"].has(country): return {"ok": false, "error": "Unknown country"}
	var act: Dictionary = {}
	for a in reg.coldwar["bloc"]["actions"]:
		if a["id"] == action_id: act = a
	if act.is_empty(): return {"ok": false, "error": "Unknown action"}
	var key := country + ":" + action_id
	if s["actions"].has(key): return {"ok": false, "error": "Already done this year"}
	var cost: Dictionary = act["cost"]
	if cost.has("xtr"):
		st["accounts"]["rgw_balance"] = float(st["accounts"]["rgw_balance"]) - float(cost["xtr"])
	if cost.has("backing"):
		if float(st["macro"]["PB"]) < float(cost["backing"]): return {"ok": false, "error": "Not enough Politbüro backing"}
		st["macro"]["PB"] = float(st["macro"]["PB"]) - float(cost["backing"])
	if cost.has("machines"):
		var total := 0.0
		for o in st["stock"]["MACH"]: total += float(st["stock"]["MACH"][o])
		if total < float(cost["machines"]): return {"ok": false, "error": "Not enough machines in stock"}
		var need: float = cost["machines"]
		for o in st["stock"]["MACH"]:
			var used := minf(float(st["stock"]["MACH"][o]), need)
			st["stock"]["MACH"][o] = float(st["stock"]["MACH"][o]) - used; need -= used
	var r: Dictionary = s["bloc"][country]
	r["relation"] = clampf(float(r["relation"]) + float(act["relation"]), 0.0, 100.0)
	r["influence"] = clampf(float(r["influence"]) + float(act["influence"]), 0.0, 100.0)
	s["actions"][key] = true
	return {"ok": true}


static func view(st: Dictionary, reg) -> Dictionary:
	var cw: Dictionary = reg.coldwar
	var s: Dictionary = st["coldwar"]
	var countries := []
	for c in cw["bloc"]["countries"]:
		var r: Dictionary = s["bloc"][c["id"]]
		var done := []
		for a in cw["bloc"]["actions"]:
			if s["actions"].has(c["id"] + ":" + a["id"]): done.append(a["id"])
		countries.append({"id": c["id"], "name": c["name"], "leader": c["leader"], "note": c["note"], "stance": c["stance"],
			"relation": r["relation"], "base": c["relation"], "influence": r["influence"], "done": done})
	var hist := {}
	for k in cw["tension_history"]: hist[int(k)] = float(cw["tension_history"][k])
	return {"tension": s["tension"], "offset": s["offset"], "history": hist, "defence": s["defence"], "border": s["border"],
		"defence_levels": cw["defence"]["levels"], "border_levels": cw["border"]["levels"], "pressure": s["pressure"],
		"pressure_limit": cw["intervention"]["limit"], "gorbachev_year": cw["intervention"]["gorbachev_year"],
		"reform_score": reform_score(st, reg), "countries": countries, "actions": cw["bloc"]["actions"],
		"rgw_price_factor": s["rgw_price_factor"], "interest_extra": st.get("interest_extra", 0.0),
		"arms_output": s.get("arms_output", 0.0), "arms_for_export": s.get("arms_for_export", 0.0),
		"arms_stock": st["stock"].get("ARMS", 0.0), "arms_vk": s.get("arms_vk", 0.0), "arms_sold": s.get("arms_sold", 0.0)}
