extends RefCounted
## Five-year plans and the promises of the party congress (data/plans.json).
##
## At each congress (IX 1976, X 1981, XI 1986) you proclaim the next plan with the `proclaim_plan` command:
##   growth   – mandatory: modest / as planned / bold. It sets the slope of the plan path for the plan years,
##              so plan fulfilment (PE), the Kombinate's plans and the Politbüro's patience follow it.
##   promises – up to two of housing, living standard, technology, sound finances, a contented people,
##              each with an ambition level. Targets are relative to the values when the plan begins.
## Proclaiming: bold promises please the congress (backing) and raise expectations; modest ones disappoint.
## At the plan's end (1989 for the last plan, pro-rated) every promise is judged: kept → backing,
## broken → backing lost; the faction that cared and the rival react (core/politics.gd).
## Without a proclamation by the congress day the Planning Commission's draft is adopted: historical growth,
## no promises. The default path is NI 1970 × (1 + plan_g)^(year − 1970), so the default game is unchanged.
## State: st["plan"] = {anchors: [{from, g, base}], plans: {id: {...}}, news: []}.

const LAST_YEAR := 1989


static func cfg(reg) -> Dictionary: return reg.plans


static func init_state(st: Dictionary) -> void:
	st["plan"] = {"anchors": [], "plans": {}, "news": []}


## The plan path relative to 1970 national income in (possibly fractional) year y.
static func factor(st: Dictionary, reg, y: float) -> float:
	var f := pow(1.0 + float(reg.params["plan_g"]), y - 1970.0)
	for a in st.get("plan", {}).get("anchors", []):
		if y >= float(a["from"]) - 1.0:
			f = float(a["base"]) * pow(1.0 + float(a["g"]), y - (float(a["from"]) - 1.0))
	return f


## The growth rate of the plan path in year y.
static func growth(st: Dictionary, reg, y: int) -> float:
	var g := float(reg.params["plan_g"])
	for a in st.get("plan", {}).get("anchors", []):
		if y >= int(a["from"]): g = float(a["g"])
	return g


static func plan_def(reg, id: String) -> Dictionary:
	for p in cfg(reg)["plans"]:
		if p["id"] == id: return p
	return {}


static func target_def(reg, id: String) -> Dictionary:
	for t in cfg(reg)["targets"]:
		if t["id"] == id: return t
	return {}


## The plan that covers year y ({} before 1976).
static func plan_for(reg, y: int) -> Dictionary:
	for p in cfg(reg)["plans"]:
		if int(p["start"]) <= y and y <= int(p["end"]): return p
	return {}


## The plan whose congress is still ahead this year ({} if none): you can proclaim it now.
static func draft(st: Dictionary, reg) -> Dictionary:
	var y := int(st["year"]) + 1
	var p := plan_for(reg, y)
	if p.is_empty() or int(p["start"]) != y or st["plan"]["plans"].has(p["id"]): return {}
	if int(st.get("clock_day", 0)) > int(p["congress_day"]): return {}
	return p


## Command: proclaim the plan. targets = {"growth": level, <promise id>: level, …} (levels 0–2).
static func proclaim(st: Dictionary, reg, targets: Dictionary) -> Dictionary:
	var p := draft(st, reg)
	if p.is_empty(): return {"ok": false, "error": "No five-year plan to proclaim now"}
	if not targets.has("growth"): return {"ok": false, "error": "The plan needs a growth target"}
	var par: Dictionary = cfg(reg)["params"]
	var n := 0
	for k in targets:
		if target_def(reg, k).is_empty(): return {"ok": false, "error": "Unknown target " + str(k)}
		if int(targets[k]) < 0 or int(targets[k]) > 2: return {"ok": false, "error": "Ambition must be 0–2"}
		if k != "growth": n += 1
	if n > int(par["max_promises"]): return {"ok": false, "error": "At most %d promises" % int(par["max_promises"])}
	var start := int(p["start"])
	var g: float = float(target_def(reg, "growth")["levels"][int(targets["growth"])])
	st["plan"]["anchors"].append({"from": start, "g": g, "base": factor(st, reg, float(start - 1))})
	var m: Dictionary = st["macro"]
	var promises := {}
	for k in targets: promises[k] = int(targets[k])
	var pb := 0.0
	for k in promises:
		pb += float(par["proclaim_pb"][promises[k]])
		if k in ["housing", "living", "mood"]: m["E"] = float(m["E"]) + float(par["expectations"][promises[k]])
	m["PB"] = clampf(float(m["PB"]) + pb, 0.0, 100.0)
	st["plan"]["plans"][p["id"]] = {"status": "proclaimed", "promises": promises, "acc": {"g": 0.0, "W": 0.0, "years": 0},
		"start": {"W": float(m["W"]), "LL": float(m["LL"]), "MG": float(m["MG"]), "DQ": float(m["DQ"]), "Z": float(m["Z"])},
		"verdict": {}, "pb": pb}
	return {"ok": true, "pb": pb}


## Daily: on the congress day an unproclaimed plan is adopted as the Planning Commission drafted it.
static func day(st: Dictionary, reg, year: int, doy: int) -> void:
	var p := plan_for(reg, year)
	if p.is_empty() or int(p["start"]) != year or st["plan"]["plans"].has(p["id"]): return
	if doy >= int(p["congress_day"]):
		var start := int(p["start"])
		st["plan"]["anchors"].append({"from": start, "g": float(reg.params["plan_g"]), "base": factor(st, reg, float(start - 1))})
		st["plan"]["plans"][p["id"]] = {"status": "default", "promises": {}}
		st["plan"]["news"].append({"type": "default", "plan": p["id"]})


## Target value and where we stand: {value, target, met, text}. `frac` = share of the plan years so far.
static func measure(reg, plan: Dictionary, id: String, level: int, m: Dictionary) -> Dictionary:
	var t := target_def(reg, id)
	var s: Dictionary = plan["start"]
	var acc: Dictionary = plan["acc"]
	var yrs := maxi(1, int(acc["years"]))
	var frac := float(acc["years"]) / 5.0
	var lv: float = float(t["levels"][level])
	match id:
		"growth":
			var v := float(acc["g"]) / yrs
			return {"value": v * 100.0, "target": lv * 100.0, "met": v >= lv - 1e-9, "fmt": "%.1f"}
		"housing":
			var goal := lv * 5.0 * float(s["W"]) * frac
			return {"value": float(acc["W"]), "target": goal, "met": float(acc["W"]) >= goal, "fmt": "%.0f"}
		"living":
			var v := (float(m["LL"]) / float(s["LL"]) - 1.0) * 100.0
			return {"value": v, "target": lv * 100.0 * frac, "met": v >= lv * 100.0 * frac - 1e-9, "fmt": "%+.1f"}
		"tech":
			var v := float(m["MG"]) - float(s["MG"])
			return {"value": v, "target": lv * frac, "met": v >= lv * frac - 1e-9, "fmt": "%+.1f"}
		"debt":
			var goal := maxf(0.05, float(s["DQ"]) + lv)
			return {"value": float(m["DQ"]), "target": goal, "met": float(m["DQ"]) <= goal, "fmt": "%.2f"}
		"mood":
			return {"value": float(m["Z"]), "target": lv, "met": float(m["Z"]) >= lv, "fmt": "%.0f"}
	return {}


## Step 9: add the year to the running plan; at its end (or in 1989) judge every promise.
static func end_year(st: Dictionary, reg, t: Dictionary) -> void:
	var y: int = t["year"]
	var p := plan_for(reg, y)
	if p.is_empty(): return
	if not st["plan"]["plans"].has(p["id"]): day(st, reg, y, 365)     # no daily clock (tests, fast-forward): the draft is adopted
	var pl: Dictionary = st["plan"]["plans"].get(p["id"], {})
	if pl.get("status", "") != "proclaimed": return
	var n: Dictionary = t["new"]
	pl["acc"]["g"] = float(pl["acc"]["g"]) + float(n["g"])
	pl["acc"]["W"] = float(pl["acc"]["W"]) + float(n["W"])
	pl["acc"]["years"] = int(pl["acc"]["years"]) + 1
	if y < mini(int(p["end"]), LAST_YEAR): return
	var par: Dictionary = cfg(reg)["params"]
	var pb := 0.0
	for id in pl["promises"]:
		var lvl := int(pl["promises"][id])
		var r := measure(reg, pl, id, lvl, n)
		pl["verdict"][id] = r
		pb += float(par["met_pb"][lvl]) if r["met"] else float(par["missed_pb"][lvl])
	n["PB"] = clampf(float(n["PB"]) + pb, 0.0, 100.0)
	pl["status"] = "judged"; pl["judged_pb"] = pb; pl["politics_done"] = false
	st["plan"]["news"].append({"type": "judged", "plan": p["id"]})


## What a level means today, in words ("≥ 4.9 % a year", "≥ 365 thousand flats" …), from the last settled year.
static func level_text(st: Dictionary, reg, id: String, level: int) -> String:
	var m: Dictionary = st["macro"]
	var lv: float = float(target_def(reg, id)["levels"][level])
	match id:
		"growth": return "%.1f %% a year" % (lv * 100.0)
		"housing": return "%.0f thousand flats" % (lv * 5.0 * float(m.get("W", 60.0)))
		"living": return "+%.0f %% living conditions" % (lv * 100.0)
		"tech": return "+%.0f technology points" % lv
		"debt": return "debt ratio ≤ %.2f" % maxf(0.05, float(m.get("DQ", 0.1)) + lv)
		"mood": return "satisfaction ≥ %.0f" % lv
	return ""


## Called by core/politics.gd each new year. A judged five-year plan: the faction that cared about each promise reacts; the rival feeds on broken ones.
static func apply_politics(pol) -> void:
	var par: Dictionary = pol.game.reg.plans["params"]
	for id in pol.game.state.get("plan", {}).get("plans", {}):
		var pl: Dictionary = pol.game.state["plan"]["plans"][id]
		if pl.get("status", "") != "judged" or pl.get("politics_done", true): continue
		pl["politics_done"] = true
		var kept := 0
		for t in pl["verdict"]:
			var f: String = target_def(pol.game.reg, t)["faction"]
			if pl["verdict"][t]["met"]:
				kept += 1
				pol.add_discontent(f, float(par["discontent_met"]))
				if pol.rival.active() and not pol.rival.st()["heir"]: pol.rival._add_power(float(par["rival_met"]))
			else:
				pol.add_discontent(f, float(par["discontent_missed"]))
				pol.rival.grudge(f, float(par["rival_missed"]))
		pol.note("%s judged: %d of %d promises kept" % [plan_def(pol.game.reg, id)["name"], kept, pl["verdict"].size()])


static func take_news(st: Dictionary) -> Array:
	var out: Array = st["plan"]["news"]
	st["plan"]["news"] = []
	return out


## Everything the plan page needs: the running plan with progress, the draft if a congress is ahead, history.
static func view(st: Dictionary, reg) -> Dictionary:
	var y := int(st["year"]) + 1
	var plans := []
	for p in cfg(reg)["plans"]:
		var pl: Dictionary = st["plan"]["plans"].get(p["id"], {})
		var rows := []
		for id in pl.get("promises", {}):
			var lvl := int(pl["promises"][id])
			var r: Dictionary = pl["verdict"].get(id, {}) if pl.get("status", "") == "judged" else \
				(measure(reg, pl, id, lvl, st["macro"]) if int(pl["acc"]["years"]) > 0 else {})
			rows.append({"id": id, "name": target_def(reg, id)["name"], "level": lvl, "result": r})
		plans.append({"id": p["id"], "name": p["name"], "congress": p["congress"], "start": int(p["start"]), "end": int(p["end"]),
			"status": pl.get("status", "ahead" if int(p["start"]) > y else "draft"), "rows": rows,
			"pb": float(pl.get("judged_pb", pl.get("pb", 0.0))), "years": int(pl.get("acc", {}).get("years", 0))})
	var d := draft(st, reg)
	var texts := {}
	for t in cfg(reg)["targets"]:
		texts[t["id"]] = [level_text(st, reg, t["id"], 0), level_text(st, reg, t["id"], 1), level_text(st, reg, t["id"], 2)]
	return {"level_texts": texts, "year": y, "plans": plans, "draft": d, "days_to_congress": (int(d["congress_day"]) - int(st.get("clock_day", 0))) if not d.is_empty() else -1,
		"growth": growth(st, reg, y), "targets": cfg(reg)["targets"], "params": cfg(reg)["params"]}
