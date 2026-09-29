extends RefCounted
## Regions and factories. Gross output is the sum of all factory outputs.
## Each factory grows with the national common growth plus its own
## modernisation and its region's logistics. With identical factories this
## reproduces the national model exactly (checked by tests/test_calibration.gd).

const Stock := preload("res://core/systems/stock_system.gd")


## Game time as a year fraction: last settled year + day of the running year (UI progress bars).
static func _now(st: Dictionary) -> float:
	return float(st["year"]) + float(st.get("clock_day", 0)) / 365.0


## Share of a project's build time that has passed (0–1). Projects finish when year-end reaches done_year.
static func project_progress(st: Dictionary, pr: Dictionary) -> float:
	var start: float = float(pr.get("start", float(pr["done_year"]) - 1.0))
	var total: float = float(pr["done_year"]) - start
	return 1.0 if total <= 0.0 else clampf((_now(st) - start) / total, 0.0, 1.0)


## Plan target for an output that was o70 in 1970 (plan path grows by plan_g a year).
static func plan_target(st: Dictionary, reg, o70: float) -> float:
	return o70 * pow(1.0 + float(reg.params["plan_g"]), int(st["year"]) - 1970)


## Completes projects due this year and decays regional infrastructure bonuses.
static func begin_year(st: Dictionary, reg, t: Dictionary) -> void:
	for r in st["regions"]:
		st["regions"][r]["ls_offset"] = float(st["regions"][r]["ls_offset"]) * (1.0 - float(reg.params["region_ls_decay"]))
	var remaining := []
	for pr in st["projects"]:
		if int(pr["done_year"]) > int(t["year"]):
			remaining.append(pr)
			continue
		if pr["kind"] == "factory":
			var f: Dictionary = st["factories"][pr["target"]]
			if pr["type"] == "modernise":
				f["tech"] = float(f["tech"]) + float(pr["tech_points"])
			elif pr["type"] == "expand":
				f["output"] = float(f["output"]) * (1.0 + float(pr["capacity"]))
				f["workers"] = float(f.get("workers", reg.factory(pr["target"])["workers"])) * (1.0 + float(pr["capacity"]) * 0.5)
		elif pr["kind"] == "region":
			st["regions"][pr["target"]]["ls_offset"] = float(st["regions"][pr["target"]]["ls_offset"]) + float(pr["logistics_offset"])
		t["events"].append({"type": "project_done", "text": "%s finished: %s" % [pr["name"], _target_name(reg, pr)]})
	st["projects"] = remaining


## Grows every factory's capacity; sets the output-weighted growth parts.
## Actual output (after resource shortages) is set by ResourceSystem.balance.
static func grow(st: Dictionary, reg, t: Dictionary, common: float) -> void:
	var p: Dictionary = reg.params
	var ls_nat: float = t["prev"]["LS"]
	var go_prev := 0.0
	for id in st["factories"]:
		go_prev += float(st["factories"][id]["output"])
	var part_mg := 0.0
	var part_ls := 0.0
	for fd in reg.factories:
		var f: Dictionary = st["factories"][fd["id"]]
		var w: float = float(f["output"]) / go_prev
		var c_mg: float = p["aMGL"] * (float(f["tech"]) - p["MG0"]) / 100.0 + p["aMG"] * (float(f["tech"]) - float(f["tech_prev"])) / 100.0
		var ls: float = ls_nat + float(st["regions"][fd["region"]]["ls_offset"])
		var c_ls: float = -minf(p["capLog"], p["aLog"] * pow(maxf(0.0, p["LS_thr"] - ls) / 10.0, 1.5)) + p["aLogB"] * maxf(0.0, ls - p["LS_thr"]) / 50.0
		f["output"] = float(f["output"]) * (1.0 + common + c_mg + c_ls)
		part_mg += w * c_mg
		part_ls += w * c_ls
	t["parts"]["modernisation"] = part_mg
	t["parts"]["logistics"] = part_ls


## Installs this year's centrally allocated modernisation in every factory
## and returns the output-weighted national modernisation index.
static func install_modernisation(st: Dictionary, reg, points: float) -> float:
	var delta: float = reg.params["delta"]
	var go := 0.0
	var weighted := 0.0
	for id in st["factories"]:
		var f: Dictionary = st["factories"][id]
		f["tech_prev"] = f["tech"]
		f["tech"] = float(f["tech"]) + points - delta * float(f["tech"])
		go += float(f["output"])
		weighted += float(f["output"]) * float(f["tech"])
	return weighted / go


# ---------- player actions ----------

## Cost of an upgrade for a factory right now: {machines, raw, years}.
static func upgrade_cost(st: Dictionary, reg, factory_id: String, type_id: String) -> Dictionary:
	var u: Dictionary = reg.upgrade(type_id)
	var out: float = st["factories"][factory_id]["output"]
	return {"machines": out * float(u["machines_per_output"]), "raw": out * float(u["raw_per_output"]), "years": int(u["years"])}


static func start_factory_upgrade(st: Dictionary, reg, factory_id: String, type_id: String, origin: String) -> Dictionary:
	var fd: Dictionary = reg.factory(factory_id)
	if fd.is_empty(): return {"ok": false, "error": "Unknown factory"}
	if not fd["upgradable"]: return {"ok": false, "error": "This unit cannot be upgraded"}
	var u: Dictionary = reg.upgrade(type_id)
	if u.is_empty(): return {"ok": false, "error": "Unknown upgrade type"}
	for pr in st["projects"]:
		if pr["target"] == factory_id and pr["type"] == type_id:
			return {"ok": false, "error": "Already in progress"}
	var cost := upgrade_cost(st, reg, factory_id, type_id)
	if not Stock.can_take_machines(st, reg, cost["machines"], origin):
		return {"ok": false, "error": "Not enough machines (need %.2f bn M)" % cost["machines"]}
	if not Stock.has(st, "RAW", cost["raw"]):
		return {"ok": false, "error": "Not enough raw materials (need %.2f bn M)" % cost["raw"]}
	var weighted: float = Stock.take_machines(st, reg, cost["machines"], origin)
	Stock.take(st, "RAW", cost["raw"])
	var pr := {"id": st["next_id"], "kind": "factory", "target": factory_id, "type": type_id, "name": u["name"],
		"done_year": int(st["year"]) + int(cost["years"]), "start": _now(st)}
	st["next_id"] = int(st["next_id"]) + 1
	if type_id == "modernise":
		var ni_equiv: float = float(st["factories"][factory_id]["output"]) * (1.0 - float(st["macro"]["MI"]))
		var gain: float = reg.kombinat(fd["kombinat"])["modernisation_gain"]
		pr["tech_points"] = float(u["effect"]["tech_points_per_machine_share"]) * weighted / ni_equiv * 100.0 * float(u["effect"]["targeted_bonus"]) * gain
	elif type_id == "expand":
		pr["capacity"] = float(u["effect"]["capacity"])
	st["projects"].append(pr)
	return {"ok": true, "project": pr}


static func start_region_project(st: Dictionary, reg, region_id: String, project_id: String) -> Dictionary:
	if reg.region(region_id).is_empty(): return {"ok": false, "error": "Unknown region"}
	var d: Dictionary = reg.region_project(project_id)
	if d.is_empty(): return {"ok": false, "error": "Unknown project"}
	for pr in st["projects"]:
		if pr["target"] == region_id and pr["type"] == project_id:
			return {"ok": false, "error": "Already in progress"}
	if not Stock.has(st, "RAW", d["raw_cost"]): return {"ok": false, "error": "Not enough raw materials"}
	if not Stock.can_take_machines(st, reg, d["machines_cost"], "cheapest"): return {"ok": false, "error": "Not enough machines"}
	Stock.take(st, "RAW", d["raw_cost"])
	Stock.take_machines(st, reg, d["machines_cost"], "cheapest")
	var pr := {"id": st["next_id"], "kind": "region", "target": region_id, "type": project_id, "name": d["name"],
		"done_year": int(st["year"]) + int(d["years"]), "logistics_offset": float(d["effect"]["logistics_offset"]), "start": _now(st)}
	st["next_id"] = int(st["next_id"]) + 1
	st["projects"].append(pr)
	return {"ok": true, "project": pr}


# ---------- queries (map, UI) ----------

## Per-region values for map modes and region panels.
## Kombinate that produce energy and fuels (map mode "energy").
const ENERGY_KOMBINATE := ["ENERGY", "GAS", "HARDCOAL", "REFINERY"]


static func region_metrics(st: Dictionary, reg) -> Dictionary:
	var m: Dictionary = st["macro"]
	var total_pop := 0.0
	for r in reg.regions:
		total_pop += float(r["population_1970"])
	var out := {}
	for r in reg.regions:
		out[r["id"]] = {"output": 0.0, "tech_w": 0.0, "pollution_w": 0.0, "by_good": {}, "factories": 0, "workers": 0.0, "deposits": {},
			"output_1970": 0.0, "energy": 0.0}
	for fd in reg.factories:
		var f: Dictionary = st["factories"][fd["id"]]
		var o: Dictionary = out[fd["region"]]
		o["output"] += float(f["actual"])
		o["workers"] += workers(st, reg, fd["id"])
		o["tech_w"] += float(f["actual"]) * float(f["tech"])
		o["pollution_w"] += float(f["actual"]) * float(fd["pollution"])
		o["output_1970"] += 278.08 * float(fd["share_1970"])
		if fd["kombinat"] in ENERGY_KOMBINATE:
			o["energy"] += float(f["actual"])
		if fd["good"] != null:
			o["by_good"][fd["good"]] = float(o["by_good"].get(fd["good"], 0.0)) + float(f["actual"])
			o["factories"] += 1
	var env: float = st["modules"]["environment"]
	var pol_sum := 0.0
	for r in reg.regions:
		var o: Dictionary = out[r["id"]]
		o["pollution"] = float(r["pollution_base"]) + o["pollution_w"] / maxf(o["output"], 1e-9) * 10.0 + (70.0 - env)
		pol_sum += o["pollution"] * float(r["population_1970"])
	var pol_avg := pol_sum / total_pop
	for r in reg.regions:
		var o: Dictionary = out[r["id"]]
		o["tech"] = o["tech_w"] / maxf(o["output"], 1e-9)
		o["logistics"] = clampf(float(m["LS"]) + float(st["regions"][r["id"]]["ls_offset"]), 0.0, 100.0)
		o["population"] = float(m["Pop"]) * float(r["population_1970"]) / total_pop
		# regional satisfaction: national value plus local deviations (display only for now)
		o["satisfaction"] = clampf(float(m["Z"]) - 0.1 * (o["pollution"] - pol_avg) + 0.1 * float(st["regions"][r["id"]]["ls_offset"]), 0.0, 100.0)
		var best := "NONE"; var best_v := 0.0
		for g in o["by_good"]:
			if o["by_good"][g] > best_v:
				best = g; best_v = o["by_good"][g]
		o["dominant_good"] = best
		o["productivity"] = o["output"] / maxf(o["workers"], 1e-9) * 1000.0
		o["plan"] = o["output"] / maxf(plan_target(st, reg, o["output_1970"]), 1e-9) * 100.0
		o.erase("tech_w"); o.erase("pollution_w")
	for d in reg.deposits:
		var rid: String = reg.bezirk(d["bezirk"])["region"]
		var res: String = d["resource"]
		out[rid]["deposits"][res] = float(out[rid]["deposits"].get(res, 0.0)) + float(st["resources"]["deposits"][d["id"]])
	for rid in out:
		var main := "none"
		var best_share := 0.0
		for res in out[rid]["deposits"]:
			var share: float = float(out[rid]["deposits"][res]) / maxf(float(_total_reserves(st, reg, res)), 1e-9)
			if share > best_share:
				main = res; best_share = share
		out[rid]["main_resource"] = main
	return out


## Workforce of a work (thousand). Expansions add workers.
static func workers(st: Dictionary, reg, factory_id: String) -> float:
	return float(st["factories"][factory_id].get("workers", reg.factory(factory_id)["workers"]))


## Output per worker in thousand M (actual output).
static func productivity(st: Dictionary, reg, factory_id: String) -> float:
	return float(st["factories"][factory_id]["actual"]) / workers(st, reg, factory_id) * 1000.0


## Per Kombinat: works, output, workforce, productivity and its change since 1970.
static func kombinate_view(st: Dictionary, reg) -> Array:
	var out := []
	for k in reg.kombinate:
		var sites := []
		var o := 0.0; var w := 0.0; var o70 := 0.0; var w70 := 0.0; var tech_w := 0.0; var tech_cap := 0.0; var cap := 0.0; var o_prev := 0.0
		for fd in reg.factories:
			if fd["kombinat"] != k["id"]:
				continue
			var f: Dictionary = st["factories"][fd["id"]]
			o += float(f["actual"]); w += workers(st, reg, fd["id"]); tech_w += float(f["actual"]) * float(f["tech"])
			o_prev += float(f.get("actual_prev", f["actual"]))
			cap += float(f["output"]); tech_cap += float(f["output"]) * float(f["tech"])
			var reason := ""
			if float(f["actual"]) < float(f["output"]) - 1e-9:
				reason = "deposit exhausted" if fd["deposit"] != null and float(st["resources"]["deposits"][fd["deposit"]]) <= 0.0 else ("extraction limit" if fd["deposit"] != null else "input shortage")
			o70 += 278.08 * float(fd["share_1970"]); w70 += float(fd["workers"])
			sites.append({"id": fd["id"], "name": fd["name"], "bezirk": fd["bezirk"], "bezirk_name": reg.bezirk(fd["bezirk"])["name"],
				"region": fd["region"], "capacity": f["output"], "output": f["actual"], "workers": workers(st, reg, fd["id"]),
				"productivity": productivity(st, reg, fd["id"]), "tech": f["tech"], "upgradable": fd["upgradable"],
				"shortfall": 1.0 - float(f["actual"]) / float(f["output"]), "shortfall_reason": reason})
		var prod: float = o / w * 1000.0
		out.append({"id": k["id"], "name": k["name"], "good": k["good"], "sector": k["sector"], "output": o, "workers": w,
			"productivity": prod, "productivity_index": prod / (o70 / w70 * 1000.0) * 100.0, "tech": tech_cap / cap,
			"modernisation_gain": k["modernisation_gain"], "inputs": k["inputs"], "critical": k["critical"], "sites": sites,
			"capacity": cap, "output_prev": o_prev, "output_1970": o70, "plan": o / maxf(plan_target(st, reg, o70), 1e-9)})
	return out


## Output per worker (thousand M) per good; "other" = residual economy.
static func productivity_by_good(st: Dictionary, reg) -> Dictionary:
	var o := {}; var w := {}
	for fd in reg.factories:
		var g: String = fd["good"] if fd["good"] != null else "other"
		o[g] = float(o.get(g, 0.0)) + float(st["factories"][fd["id"]]["actual"])
		w[g] = float(w.get(g, 0.0)) + workers(st, reg, fd["id"])
	var out := {}
	for g in o:
		out[g] = o[g] / w[g] * 1000.0
	return out


static func _total_reserves(st: Dictionary, reg, res: String) -> float:
	var s := 0.0
	for d in reg.deposits:
		if d["resource"] == res:
			s += float(st["resources"]["deposits"][d["id"]])
	return s


static func _target_name(reg, pr: Dictionary) -> String:
	if pr["kind"] == "factory":
		return reg.factory(pr["target"])["name"]
	return reg.region(pr["target"])["name"]
