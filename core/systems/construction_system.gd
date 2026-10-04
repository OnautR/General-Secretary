extends RefCounted
## Building & expansion (data/construction.json), ordered per Bezirk.
##   Works actions   – expand / modernise / overhaul one works (cost scales with its capacity).
##                     Modernise uses stockpiled machines when the stockpile covers it (no money,
##                     best quality first, "install"), otherwise domestic machines paid from the fund.
##   New works       – found a new works of a Kombinat in the Bezirk
##   Bezirk projects – rail & road, housing estate, Kaufhalle, filters, power station, mining field
## Money comes from the construction fund of the state budget (setting "construction", a share of
## national income) and part of it needs domestic machines. Each year-end the fund pays the projects
## in queue order, each at most cost/years. Underfunded projects run late and get dearer (overrun).
## A project is finished when it is fully paid; its effect counts from the next year.

const Industry := preload("res://core/systems/industry_system.gd")
const Stock := preload("res://core/systems/stock_system.gd")


static func init_state(st: Dictionary, reg) -> void:
	st["bezirke"] = {}
	for b in reg.bezirke:
		st["bezirke"][b["id"]] = {"ls_offset": 0.0, "mood": 0.0, "pollution": 0.0, "growth": 0.0, "flats": 0.0}
	st["construction_state"] = {"supply": 0.0, "built": 0}
	st["works_extra"] = []


## Game time as a year fraction: last settled year + day of the running year.
static func now(st: Dictionary) -> float:
	return float(st["year"]) + float(st.get("clock_day", 0)) / 365.0


# ---------------- costs & options ----------------

## Cost of an action at a works right now: {cost, machines, years} (money and machines in bn M).
static func works_cost(st: Dictionary, reg, factory_id: String, action_id: String) -> Dictionary:
	var f: Dictionary = st["factories"].get(factory_id, {})
	if f.is_empty(): return {}
	var out: float = f["output"]
	if action_id == "install":
		var ins: Dictionary = reg.construction["install_stock"]
		return {"cost": 0.0, "machines": out * float(ins["machines_per_output"]), "years": int(ins["years"])}
	var a: Dictionary = reg.works_action(action_id)
	if a.is_empty(): return {}
	var cost := maxf(float(a["min_cost"]), out * float(a["cost_per_output"]))
	return {"cost": cost, "machines": cost * float(a["machine_share"]), "years": int(a["years"])}


## Kombinate that can found a new works in a Bezirk (no mining – those need a deposit).
static func new_works_options(reg) -> Array:
	var nw: Dictionary = reg.construction["new_works"]
	var out := []
	for k in reg.kombinate:
		if k["good"] == null or k["sector"] in nw["excluded_sectors"]: continue
		out.append({"kombinat": k["id"], "name": k["name"], "good": k["good"], "cost": float(nw["capacity"]) * float(nw["cost_per_capacity"]),
			"machines": float(nw["capacity"]) * float(nw["cost_per_capacity"]) * float(nw["machine_share"]), "years": int(nw["years"]),
			"capacity": float(nw["capacity"])})
	return out


## Deposit in a Bezirk (for "open a new mining field"), or {}.
static func deposit_in(reg, bezirk: String) -> Dictionary:
	for d in reg.deposits:
		if d["bezirk"] == bezirk: return d
	return {}


## Everything the Bezirk build menu needs: projects with cost and whether they can start now.
static func bezirk_options(st: Dictionary, reg, bezirk: String) -> Dictionary:
	var active := active_in(st, bezirk)
	var full: bool = active.size() >= int(reg.construction["max_per_bezirk"])
	var projects := []
	for bp in reg.construction["bezirk_projects"]:
		var why := blocker(st, reg, {"project": bp["id"], "bezirk": bezirk})
		var e: Dictionary = bp.duplicate()
		e["available"] = why == ""; e["reason"] = why
		if bp.get("needs_deposit", false) and not deposit_in(reg, bezirk).is_empty(): e["deposit"] = deposit_in(reg, bezirk)["name"]
		projects.append(e)
	var works := []
	for fd in Industry.works(st, reg):
		if fd["bezirk"] != bezirk or not fd["upgradable"]: continue
		var acts := []
		for a in reg.construction["works_actions"]:
			var c := works_cost(st, reg, fd["id"], a["id"])
			var why := blocker(st, reg, {"project": a["id"], "factory": fd["id"]})
			acts.append({"id": a["id"], "name": a["name"], "text": a["text"], "cost": c["cost"], "machines": c["machines"], "years": c["years"],
				"available": why == "", "reason": why})
		works.append({"id": fd["id"], "name": fd["name"], "kombinat": fd["kombinat"], "good": fd["good"], "actions": acts})
	return {"bezirk": bezirk, "active": active, "max": int(reg.construction["max_per_bezirk"]), "full": full,
		"projects": projects, "works": works, "new_works": new_works_options(reg), "new_works_text": reg.construction["new_works"]["text"]}


## What a new works of a Kombinat would be like: {tech, workers (thousand), pollution}.
## Technology = the Kombinat's average + tech_bonus; 10 % more productive than its works today.
static func new_works_profile(st: Dictionary, reg, kombinat_id: String) -> Dictionary:
	var nw: Dictionary = reg.construction["new_works"]
	var out := 0.0; var wk := 0.0; var tech_w := 0.0; var pol := 0.0; var n := 0
	for fd in Industry.works(st, reg):
		if fd["kombinat"] != kombinat_id: continue
		var f: Dictionary = st["factories"][fd["id"]]
		out += float(f["output"]); wk += Industry.workers(st, reg, fd["id"]); tech_w += float(f["output"]) * float(f["tech"])
		pol += float(fd["pollution"]); n += 1
	var tech: float = (tech_w / maxf(out, 1e-9) if out > 0.0 else float(st["macro"]["MG"])) + float(nw["tech_bonus"])
	var workers: float = float(nw["capacity"]) / maxf(out / maxf(wk, 1e-9), 1e-9) * 0.9
	return {"tech": tech, "workers": workers, "pollution": round(pol / maxi(n, 1)), "wear": float(nw["wear"])}


## The build menu's catalogue, grouped:
##   works   – a new works for every Kombinat that may found one (with its expected profile)
##   bezirk  – Bezirk projects
##   upgrade – works actions (cost scales with the works; modernise may use the stockpile)
static func catalogue(st: Dictionary, reg) -> Dictionary:
	var c: Dictionary = reg.construction
	var works := []
	for o in new_works_options(reg):
		var k: Dictionary = reg.kombinat(o["kombinat"])
		var e: Dictionary = o.duplicate()
		e.merge({"key": "new_works:" + o["kombinat"], "project": "new_works", "sector": k["sector"], "text": c["new_works"]["text"],
			"annual": float(o["cost"]) / float(o["years"]), "machine_share": float(c["new_works"]["machine_share"])}, true)
		e.merge(new_works_profile(st, reg, o["kombinat"]), true)
		works.append(e)
	var bezirk := []
	for bp in c["bezirk_projects"]:
		var e: Dictionary = bp.duplicate()
		e.merge({"key": bp["id"], "project": bp["id"], "machines": float(bp["cost"]) * float(bp["machine_share"]),
			"annual": float(bp["cost"]) / float(bp["years"])}, true)
		bezirk.append(e)
	var upgrade := []
	for a in c["works_actions"]:
		var e: Dictionary = a.duplicate()
		e.merge({"key": a["id"], "project": a["id"], "per_works": true}, true)
		upgrade.append(e)
	return {"works": works, "bezirk": bezirk, "upgrade": upgrade}


## Where a Bezirk building (Bezirk project or new works) can go: one row per Bezirk with the
## figures that matter for the choice and whether it can start there now.
static func sites(st: Dictionary, reg, project: String, kombinat: String = "") -> Array:
	var bm := Industry.bezirk_metrics(st, reg)
	var out := []
	for b in reg.bezirke:
		var m: Dictionary = bm[b["id"]]
		var why := blocker(st, reg, {"project": project, "bezirk": b["id"], "kombinat": kombinat})
		var same := 0
		for fd in Industry.works(st, reg):
			if fd["bezirk"] == b["id"] and fd["kombinat"] == kombinat: same += 1
		var under_way := []
		for pr in active_in(st, b["id"]): under_way.append(pr["name"])
		var dep := deposit_in(reg, b["id"])
		out.append({"bezirk": b["id"], "name": b["name"], "region": b["region"], "available": why == "", "reason": why,
			"active": under_way.size(), "max": int(reg.construction["max_per_bezirk"]), "under_way": under_way,
			"logistics": m["logistics"], "pollution": m["pollution"], "satisfaction": m["satisfaction"], "population": m["population"],
			"flats": m["flats"], "output": m["output"], "tech": m["tech"], "wear": m["wear"], "kombinat_works": same,
			"labour": Industry.workers(st, reg, "REST_" + b["region"]) if st["factories"].has("REST_" + b["region"]) else 0.0,
			"deposit": dep.get("name", ""), "deposit_resource": dep.get("resource", "")})
	return out


## Works an upgrade (expand / modernise / overhaul / install) can be ordered for, with their state,
## the cost at that works and whether it can start now.
static func works_targets(st: Dictionary, reg, action: String, origin: String = "best") -> Array:
	var out := []
	for fd in Industry.works(st, reg):
		if not fd["upgradable"] or fd["good"] == null: continue
		var f: Dictionary = st["factories"][fd["id"]]
		var stock := uses_stock(st, reg, {"project": action, "factory": fd["id"]})
		var c := works_cost(st, reg, fd["id"], "install" if stock else action)
		var why := blocker(st, reg, {"project": action, "factory": fd["id"], "origin": origin})
		var busy := []
		for pr in st["projects"]:
			if pr["target"] == fd["id"]: busy.append(pr["name"])
		out.append({"id": fd["id"], "name": fd["name"], "kombinat": fd["kombinat"], "kombinat_name": reg.kombinat(fd["kombinat"]).get("name", ""),
			"good": fd["good"], "bezirk": fd["bezirk"], "bezirk_name": reg.bezirk(fd["bezirk"])["name"],
			"capacity": f["output"], "output": f["actual"], "tech": f["tech"], "wear": f["wear"], "western": f.get("western", []).size(),
			"shortfall": 1.0 - float(f["actual"]) / maxf(float(f["output"]), 1e-9), "shortfall_reason": Industry.shortfall_reason(st, fd),
			"cost": c["cost"], "machines": c["machines"], "years": c["years"], "stock": stock, "busy": busy, "available": why == "", "reason": why})
	return out


static func active_in(st: Dictionary, bezirk: String) -> Array:
	var out := []
	for pr in st["projects"]:
		if pr.get("bezirk", "") == bezirk: out.append(pr)
	return out


static func _busy(st: Dictionary, target: String, type_id: String) -> bool:
	for pr in st["projects"]:
		if pr["target"] == target and pr["type"] == type_id: return true
	return false


# ---------------- commands ----------------

## Why a build command cannot start now ("" = it can). start() and the build menu share these rules.
static func blocker(st: Dictionary, reg, cmd: Dictionary) -> String:
	var type_id: String = cmd.get("project", "")
	var c: Dictionary = reg.construction
	if type_id in ["expand", "modernise", "overhaul", "install"]:
		var fid: String = cmd.get("factory", "")
		var fd := Industry.work_def(st, reg, fid)
		if fd.is_empty(): return "Unknown works"
		if not fd["upgradable"]: return "This unit cannot be upgraded"
		if _busy(st, fid, type_id) or (type_id in ["modernise", "install"] and (_busy(st, fid, "modernise") or _busy(st, fid, "install"))):
			return "Already under way"
		if active_in(st, fd["bezirk"]).size() >= int(c["max_per_bezirk"]): return "Too many projects in Bezirk %s" % reg.bezirk(fd["bezirk"])["name"]
		if type_id == "install":
			var need: float = works_cost(st, reg, fid, "install")["machines"]
			if not Stock.can_take_machines(st, reg, need, cmd.get("origin", "best")):
				return "Not enough machines in the stockpile (need %.2f bn M)" % need
		return ""
	var bz: String = cmd.get("bezirk", "")
	if type_id == "new_works":
		var ok := false
		for o in new_works_options(reg): ok = ok or o["kombinat"] == cmd.get("kombinat", "")
		if not ok: return "This Kombinat cannot build new works"
		if reg.bezirk(bz).is_empty(): return "Unknown Bezirk"
	else:
		var bp: Dictionary = reg.bezirk_project(type_id)
		if bp.is_empty(): return "Unknown project " + type_id
		if reg.bezirk(bz).is_empty(): return "Unknown Bezirk"
		if _busy(st, bz, type_id): return "Already under way"
		if bp.get("needs_deposit", false) and deposit_in(reg, bz).is_empty(): return "No deposit in this Bezirk"
	if active_in(st, bz).size() >= int(c["max_per_bezirk"]): return "Too many projects in this Bezirk"
	return ""


## Modernise with stockpiled machines? Yes when the stockpile covers the works' need (cmd "stock": false = never).
static func uses_stock(st: Dictionary, reg, cmd: Dictionary) -> bool:
	if cmd.get("project", "") != "modernise" or not cmd.get("stock", true): return false
	var fid: String = cmd.get("factory", "")
	if Industry.work_def(st, reg, fid).is_empty(): return false
	return Stock.can_take_machines(st, reg, works_cost(st, reg, fid, "install")["machines"], "best")


## Command "build": {project, factory?, bezirk?, kombinat?, origin?, stock?}
##   project = expand | modernise | overhaul | install  (needs factory)
##           = new_works (needs bezirk + kombinat)
##           = a Bezirk project id (needs bezirk)
static func start(st: Dictionary, reg, cmd: Dictionary) -> Dictionary:
	var why := blocker(st, reg, cmd)
	if why != "": return {"ok": false, "error": why}
	if uses_stock(st, reg, cmd):
		cmd = cmd.duplicate(); cmd["project"] = "install"
	var type_id: String = cmd.get("project", "")
	var pr := {"id": st["next_id"], "type": type_id, "paid": 0.0, "start": now(st), "rate": 0.0, "overrun": 0.0}
	var c: Dictionary = reg.construction
	if type_id in ["expand", "modernise", "overhaul", "install"]:
		var fid: String = cmd.get("factory", "")
		var fd := Industry.work_def(st, reg, fid)
		var cost := works_cost(st, reg, fid, type_id)
		pr.merge({"kind": "works", "target": fid, "bezirk": fd["bezirk"], "cost": cost["cost"], "years": cost["years"]}, true)
		if type_id == "install":
			var weighted: float = Stock.take_machines(st, reg, cost["machines"], cmd.get("origin", "best"))
			var ins: Dictionary = c["install_stock"]
			pr["name"] = ins["name"]; pr["kind"] = "install"; pr["machine_share"] = 0.0
			pr["done_year"] = int(st["year"]) + int(ins["years"])
			pr["tech_points"] = float(ins["tech_points_per_share"]) * weighted / _ni_equiv(st, fid) * 100.0 * float(reg.kombinat(fd["kombinat"])["modernisation_gain"])
		else:
			var a: Dictionary = reg.works_action(type_id)
			pr["name"] = a["name"]; pr["machine_share"] = float(a["machine_share"])
	elif type_id == "new_works":
		var bz: String = cmd["bezirk"]
		var k: Dictionary = reg.kombinat(cmd["kombinat"])
		var nw: Dictionary = c["new_works"]
		pr.merge({"kind": "new_works", "target": k["id"], "bezirk": bz, "name": "New works: " + k["name"],
			"cost": float(nw["capacity"]) * float(nw["cost_per_capacity"]), "years": int(nw["years"]), "machine_share": float(nw["machine_share"])}, true)
	else:
		var bp: Dictionary = reg.bezirk_project(type_id)
		var bz: String = cmd["bezirk"]
		pr.merge({"kind": "bezirk", "target": bz, "bezirk": bz, "name": bp["name"], "cost": float(bp["cost"]),
			"years": int(bp["years"]), "machine_share": float(bp["machine_share"])}, true)
	st["next_id"] = int(st["next_id"]) + 1
	st["projects"].append(pr)
	return {"ok": true, "project": pr}


static func cancel(st: Dictionary, id: int) -> Dictionary:
	for i in st["projects"].size():
		if int(st["projects"][i]["id"]) == id:
			var pr: Dictionary = st["projects"][i]
			st["projects"].remove_at(i)
			return {"ok": true, "lost": float(pr["paid"])}
	return {"ok": false, "error": "Unknown project"}


## Moves a project to the front of the queue (it is paid first).
static func prioritise(st: Dictionary, id: int) -> Dictionary:
	for i in st["projects"].size():
		if int(st["projects"][i]["id"]) == id:
			var pr: Dictionary = st["projects"][i]
			st["projects"].remove_at(i)
			st["projects"].push_front(pr)
			return {"ok": true}
	return {"ok": false, "error": "Unknown project"}


# ---------------- yearly tick ----------------

## Before production: effects of Bezirk projects on national buffs (mood, shop supply).
static func apply_buffs(st: Dictionary, reg, t: Dictionary) -> void:
	var pop := 0.0; var mood := 0.0
	for b in reg.bezirke:
		pop += float(b["population_1970"])
		mood += float(st["bezirke"][b["id"]]["mood"]) * float(b["population_1970"])
	t["buffs"]["SAT"] += mood / pop
	t["buffs"]["SUPPLY"] += float(st["construction_state"]["supply"])


## Year-end: pays projects from the construction fund (`fund`, bn M) and domestic machines
## (`machines`, bn M). Returns {spent, machines_used}. Finished projects take effect now.
static func fund(st: Dictionary, reg, t: Dictionary, fund_amount: float, machines: float) -> Dictionary:
	var c: Dictionary = reg.construction
	var left := fund_amount
	var mach_left := machines
	var spent := 0.0
	var mach_used := 0.0
	var remaining := []
	for pr in st["projects"]:
		if pr["kind"] == "install":
			if int(pr["done_year"]) <= int(t["year"]): _complete(st, reg, t, pr)
			else: remaining.append(pr)
			continue
		var cost: float = pr["cost"]
		var need: float = minf(cost - float(pr["paid"]), cost / float(pr["years"]))
		var give: float = minf(need, left)
		var ms: float = pr["machine_share"]
		if ms > 0.0: give = minf(give, mach_left / ms)
		give = maxf(give, 0.0)
		if give < float(c["overrun_below"]) * need - 1e-9:
			var extra: float = cost * float(c["overrun"])
			pr["cost"] = cost + extra; pr["overrun"] = float(pr["overrun"]) + extra
		pr["paid"] = float(pr["paid"]) + give
		pr["rate"] = give / float(pr["cost"])
		left -= give; spent += give
		mach_left -= give * ms; mach_used += give * ms
		if float(pr["paid"]) >= float(pr["cost"]) - 1e-9:
			_complete(st, reg, t, pr)
		else:
			remaining.append(pr)
	st["projects"] = remaining
	return {"spent": spent, "machines_used": mach_used}


static func _ni_equiv(st: Dictionary, fid: String) -> float:
	return float(st["factories"][fid]["output"]) * (1.0 - float(st["macro"]["MI"]))


## Applies a finished project.
static func _complete(st: Dictionary, reg, t: Dictionary, pr: Dictionary) -> void:
	var text := ""
	match pr["kind"]:
		"works", "install":
			var fid: String = pr["target"]
			var f: Dictionary = st["factories"][fid]
			var fd := Industry.work_def(st, reg, fid)
			text = fd["name"]
			match pr["type"]:
				"expand":
					var fx: Dictionary = reg.works_action("expand")["effect"]
					var extra_workers: float = Industry.workers(st, reg, fid) * float(fx["workers"])
					f["output"] = float(f["output"]) * (1.0 + float(fx["capacity"]))
					f["workers"] = Industry.workers(st, reg, fid) + extra_workers
					f["wear"] = maxf(0.0, float(f["wear"]) + float(fx["wear"]))
					_take_labour(st, reg, fd["region"], extra_workers)
				"modernise":
					var fx: Dictionary = reg.works_action("modernise")["effect"]
					var pts: float = float(fx["tech_points_per_share"]) * float(pr["cost"]) / _ni_equiv(st, fid) * 100.0 \
						* float(reg.kombinat(fd["kombinat"])["modernisation_gain"]) * (1.0 + float(t["buffs"].get("MODEFF", 0.0)))
					f["tech"] = float(f["tech"]) + pts
				"overhaul":
					f["wear"] = maxf(0.0, float(f["wear"]) + float(reg.works_action("overhaul")["effect"]["wear"]))
				"install":
					f["tech"] = float(f["tech"]) + float(pr["tech_points"])
		"new_works":
			text = _found_works(st, reg, pr["target"], pr["bezirk"])
		"bezirk":
			var bp: Dictionary = reg.bezirk_project(pr["type"])
			var fx: Dictionary = bp["effect"]
			var sb: Dictionary = st["bezirke"][pr["bezirk"]]
			text = reg.bezirk(pr["bezirk"])["name"]
			sb["ls_offset"] = float(sb["ls_offset"]) + float(fx.get("logistics", 0.0))
			sb["mood"] = float(sb["mood"]) + float(fx.get("mood", 0.0))
			sb["pollution"] = float(sb["pollution"]) + float(fx.get("pollution", 0.0))
			sb["growth"] = minf(0.012, float(sb["growth"]) + float(fx.get("growth", 0.0)))
			st["modules"]["environment"] = clampf(float(st["modules"]["environment"]) + float(fx.get("environment", 0.0)), 0.0, 100.0)
			st["construction_state"]["supply"] = float(st["construction_state"]["supply"]) + float(fx.get("supply", 0.0))
			if fx.has("flats_per_bn"):
				var p: Dictionary = reg.params
				var flats: float = float(pr["cost"]) * float(p["w_eff0"]) * pow(1.0 + float(p["learn"]), int(t["year"]) - 1971) * float(fx["flats_per_bn"])
				sb["flats"] = float(sb["flats"]) + flats
				t["flats_extra"] = float(t.get("flats_extra", 0.0)) + flats
			if fx.has("reserves"):
				var d := deposit_in(reg, pr["bezirk"])
				var rs: Dictionary = st["resources"]
				if not rs.has("deposit_cap"): rs["deposit_cap"] = {}
				rs["deposit_cap"][d["id"]] = float(rs["deposit_cap"].get(d["id"], 1.0)) + float(fx["capacity"])
				rs["deposits"][d["id"]] = float(rs["deposits"][d["id"]]) * (1.0 + float(fx["reserves"]))
	st["construction_state"]["built"] = int(st["construction_state"]["built"]) + 1
	t["events"].append({"type": "project_done", "text": "%s finished: %s" % [pr["name"], text], "bezirk": pr.get("bezirk", "")})


## New works: joins the Kombinat, takes its workers from the region's residual economy.
static func _found_works(st: Dictionary, reg, kombinat_id: String, bezirk: String) -> String:
	var k: Dictionary = reg.kombinat(kombinat_id)
	var nw: Dictionary = reg.construction["new_works"]
	var cap: float = nw["capacity"]
	var prof := new_works_profile(st, reg, kombinat_id)
	var tech: float = prof["tech"]
	var workers: float = prof["workers"]      # new plant: 10 % more productive
	var bz: Dictionary = reg.bezirk(bezirk)
	var id := "NEW_%d" % int(st["next_id"]); st["next_id"] = int(st["next_id"]) + 1
	var count := 0
	for w in st["works_extra"]:
		if w["bezirk"] == bezirk: count += 1
	var coords := [float(bz["centroid"][0]) + 0.12 * (count % 3 - 1), float(bz["centroid"][1]) - 0.08 * (1.0 + floorf(count / 3.0))]
	var def := {"id": id, "name": "%s works %s" % [k["name"].split(" ")[0], bz["name"]], "kombinat": kombinat_id, "bezirk": bezirk,
		"region": bz["region"], "good": k["good"], "output_start": cap, "workers": workers, "coords": coords,
		"pollution": prof["pollution"], "upgradable": true, "extracts": {}, "deposit": null}
	st["works_extra"].append(def)
	st["factories"][id] = {"output": cap, "actual": cap, "actual_prev": cap, "tech": tech, "tech_prev": tech, "wear": float(nw["wear"]), "workers": workers, "western": []}
	_take_labour(st, reg, bz["region"], workers)
	return def["name"]


## Workers for new capacity leave the region's residual economy (with their share of its output).
static func _take_labour(st: Dictionary, reg, region: String, workers: float) -> void:
	var rid := "REST_" + region
	if not st["factories"].has(rid): return
	var f: Dictionary = st["factories"][rid]
	var w0: float = Industry.workers(st, reg, rid)
	var moved: float = minf(workers, 0.5 * w0)
	f["output"] = float(f["output"]) * (1.0 - moved / w0)
	f["workers"] = w0 - moved


# ---------------- estimates (build menu, map) ----------------
const EST_YEARS := 15
const _EST_KEYS := ["factories", "bezirke", "regions", "works_extra", "resources", "construction_state", "modules", "macro", "next_id", "year"]


## What a building brings once finished, by the game's own growth rules: the effect is applied to a copy
## of the industry state, then both copies grow EST_YEARS years (offset decay, growth, ageing).
## Returns {gain: bn M national income a year on average, total, payback: years after completion
## until the gain repays the cost (-1 = not within EST_YEARS), mood, flats}.
static func estimate(st: Dictionary, reg, cmd: Dictionary) -> Dictionary:
	var type_id: String = cmd.get("project", "")
	var pr := {"type": type_id, "name": "", "paid": 0.0, "overrun": 0.0}
	var cost := 0.0
	if type_id in ["expand", "modernise", "overhaul"]:
		var fid: String = cmd.get("factory", "")
		var fd := Industry.work_def(st, reg, fid)
		if fd.is_empty(): return {}
		cost = 0.0 if uses_stock(st, reg, cmd) else float(works_cost(st, reg, fid, type_id)["cost"])
		pr.merge({"kind": "works", "target": fid, "bezirk": fd["bezirk"], "cost": float(works_cost(st, reg, fid, type_id)["cost"])}, true)
	elif type_id == "new_works":
		var nw: Dictionary = reg.construction["new_works"]
		cost = float(nw["capacity"]) * float(nw["cost_per_capacity"])
		pr.merge({"kind": "new_works", "target": cmd.get("kombinat", ""), "bezirk": cmd.get("bezirk", ""), "cost": cost}, true)
	else:
		var bp: Dictionary = reg.bezirk_project(type_id)
		if bp.is_empty() or reg.bezirk(cmd.get("bezirk", "")).is_empty(): return {}
		if bp.get("needs_deposit", false) and deposit_in(reg, cmd["bezirk"]).is_empty(): return {}
		cost = float(bp["cost"])
		pr.merge({"kind": "bezirk", "target": cmd["bezirk"], "bezirk": cmd["bezirk"], "cost": cost}, true)
	var a := _est_copy(st); var b := _est_copy(st)
	var mood0: float = b["bezirke"].get(pr["bezirk"], {}).get("mood", 0.0)
	var flats0: float = b["bezirke"].get(pr["bezirk"], {}).get("flats", 0.0)
	var t := {"buffs": {"MODEFF": 0.0}, "events": [], "year": int(st["year"]) + 1}
	_complete(b, reg, t, pr)
	var sb: Dictionary = b["bezirke"].get(pr["bezirk"], {})
	var mood: float = float(sb.get("mood", 0.0)) - mood0
	var flats: float = float(sb.get("flats", 0.0)) - flats0
	var mi: float = st["macro"]["MI"]
	var ni: float = st["macro"]["NI"]
	var total := 0.0; var payback := -1
	for y in EST_YEARS:
		var sums := [0.0, 0.0]
		for i in 2:
			var x: Dictionary = [a, b][i]
			Industry.begin_year(x, reg, {})
			Industry.grow(x, reg, {"prev": {"LS": st["macro"]["LS"]}, "parts": {}}, 0.0)
			Industry.update_capital(x, reg, reg.ep("maint_ref") * ni, ni, float(reg.params["delta"]) * float(st["macro"]["MG"]))
			var sum := 0.0
			for id in x["factories"]:
				var f: Dictionary = x["factories"][id]
				sum += float(f["output"]) * (1.0 - float(f.get("breakdown", 0.0)))
			sums[i] = sum
		total += (sums[1] - sums[0]) * (1.0 - mi)
		if payback < 0 and total >= cost: payback = y + 1
	return {"cost": cost, "gain": total / EST_YEARS, "total": total, "payback": payback, "mood": mood, "flats": flats}


static func _est_copy(st: Dictionary) -> Dictionary:
	var c := {}
	for k in _EST_KEYS:
		var v = st[k]
		c[k] = v.duplicate(true) if v is Dictionary or v is Array else v
	return c


# ---------------- queries ----------------

## Share of a project done (0–1), including the expected progress of the running year.
static func progress(st: Dictionary, pr: Dictionary) -> float:
	if pr["kind"] == "install":
		var start: float = float(pr.get("start", float(pr["done_year"]) - 1.0))
		var total: float = float(pr["done_year"]) - start
		return 1.0 if total <= 0.0 else clampf((now(st) - start) / total, 0.0, 1.0)
	var rate: float = float(pr["rate"]) if float(pr["paid"]) > 0.0 else 1.0 / float(pr["years"])
	var day: float = float(st.get("clock_day", 0)) / 365.0
	return clampf(float(pr["paid"]) / float(pr["cost"]) + rate * day, 0.0, 1.0)


## Years until a project is paid off at its last funding rate (-1 = stalled).
static func years_left(pr: Dictionary) -> float:
	if pr["kind"] == "install": return 1.0
	var rate: float = float(pr["rate"]) if float(pr["paid"]) > 0.0 else 1.0 / float(pr["years"])
	if rate <= 1e-9: return -1.0
	return (1.0 - float(pr["paid"]) / float(pr["cost"])) / rate


static func target_name(st: Dictionary, reg, pr: Dictionary) -> String:
	match pr["kind"]:
		"works", "install": return Industry.work_def(st, reg, pr["target"]).get("name", pr["target"])
		"new_works": return reg.bezirk(pr["bezirk"])["name"]
	return reg.bezirk(pr["target"])["name"]


## All projects with names, progress and funding (for the construction page).
static func view(st: Dictionary, reg) -> Array:
	var out := []
	for pr in st["projects"]:
		var e: Dictionary = pr.duplicate()
		e["target_name"] = target_name(st, reg, pr)
		e["bezirk_name"] = reg.bezirk(pr.get("bezirk", "")).get("name", "")
		e["progress"] = progress(st, pr)
		e["years_left"] = years_left(pr)
		e["annual_need"] = 0.0 if pr["kind"] == "install" else minf(float(pr["cost"]) - float(pr["paid"]), float(pr["cost"]) / float(pr["years"]))
		out.append(e)
	return out
