extends RefCounted
## Works, Bezirke and regions. Gross output is the sum of all works' outputs.
## Each works has a capacity (bn M a year), a technology level (1970 = 100), a wear level
## (share of its equipment that is worn out, %) and a workforce. Its capacity grows with the
## national common growth plus its own modernisation, its wear and the logistics of its Bezirk.
## Works built by the player live in state["works_extra"] and behave exactly like the historical ones:
## always iterate with works(st, reg) and look definitions up with work_def(st, reg, id).


## All works definitions: the historical ones (data) plus the ones built during the game (state).
static func works(st: Dictionary, reg) -> Array:
	var extra: Array = st.get("works_extra", [])
	if extra.is_empty(): return reg.factories
	return reg.factories + extra


static func work_def(st: Dictionary, reg, id: String) -> Dictionary:
	var d: Dictionary = reg.factory(id)
	if not d.is_empty(): return d
	for w in st.get("works_extra", []):
		if w["id"] == id: return w
	return {}


## Plan target for an output that was o70 in 1970 (plan path grows by plan_g a year).
static func plan_target(st: Dictionary, reg, o70: float) -> float:
	return o70 * pow(1.0 + float(reg.params["plan_g"]), int(st["year"]) - 1970)


## Decays regional and Bezirk infrastructure bonuses and Bezirk mood.
static func begin_year(st: Dictionary, reg, _t: Dictionary) -> void:
	for r in st["regions"]:
		st["regions"][r]["ls_offset"] = float(st["regions"][r]["ls_offset"]) * (1.0 - float(reg.params["region_ls_decay"]))
	var c: Dictionary = reg.construction
	for bz in st["bezirke"]:
		var b: Dictionary = st["bezirke"][bz]
		b["ls_offset"] = float(b["ls_offset"]) * (1.0 - float(c["bezirk_offset_decay"]))
		b["mood"] = float(b["mood"]) * (1.0 - float(c["mood_decay"]))


## Logistics level of a works: national value + its region's and its Bezirk's offsets.
static func logistics_of(st: Dictionary, fd: Dictionary, ls_nat: float) -> float:
	return ls_nat + float(st["regions"][fd["region"]]["ls_offset"]) + float(st["bezirke"][fd["bezirk"]]["ls_offset"])


## Output lost to breakdowns in worn-out plants (0–1).
static func breakdown(reg, wear: float) -> float:
	return clampf((wear - reg.ep("wear_break_from")) * reg.ep("wear_break_per_point"), 0.0, 0.5)


## Grows every works' capacity; sets the output-weighted growth parts.
## Actual output (after resource shortages and breakdowns) is set by ResourceSystem.balance.
static func grow(st: Dictionary, reg, t: Dictionary, common: float) -> void:
	var p: Dictionary = reg.params
	var ls_nat: float = t["prev"]["LS"]
	var go_prev := 0.0
	for id in st["factories"]:
		go_prev += float(st["factories"][id]["output"])
	var part_mg := 0.0
	var part_ls := 0.0
	var part_wear := 0.0
	var part_local := 0.0
	for fd in works(st, reg):
		var f: Dictionary = st["factories"][fd["id"]]
		var w: float = float(f["output"]) / go_prev
		var c_mg: float = p["aMGL"] * (float(f["tech"]) - p["MG0"]) / 100.0 + p["aMG"] * (float(f["tech"]) - float(f["tech_prev"])) / 100.0
		var ls: float = logistics_of(st, fd, ls_nat)
		var c_ls: float = -minf(p["capLog"], p["aLog"] * pow(maxf(0.0, p["LS_thr"] - ls) / 10.0, 1.5)) + p["aLogB"] * maxf(0.0, ls - p["LS_thr"]) / 50.0
		var c_wear: float = -p["aV"] * (float(f["wear"]) - p["VG0"]) / 100.0
		var c_local: float = float(st["bezirke"][fd["bezirk"]]["growth"])
		f["output"] = float(f["output"]) * (1.0 + common + c_mg + c_ls + c_wear + c_local)
		f["breakdown"] = breakdown(reg, float(f["wear"]))
		part_mg += w * c_mg
		part_ls += w * c_ls
		part_wear += w * c_wear
		part_local += w * c_local
	t["parts"]["modernisation"] = part_mg
	t["parts"]["logistics"] = part_ls
	t["parts"]["wear"] = part_wear
	t["parts"]["local"] = part_local


## Technology level a production method gives the works of a Kombinat (data/machine_methods.json):
## 100 + (method tech − 100) × the Kombinat's modernisation gain.
static func method_level(reg, method_id: String, kombinat_id: String) -> float:
	var m: Dictionary = reg.method(method_id)
	return 100.0 + (float(m.get("tech", 100.0)) - 100.0) * float(reg.kombinat(kombinat_id).get("modernisation_gain", 1.0))


## Level every works is held at by the machines it runs on: {works id: level}.
static func method_targets(st: Dictionary, reg) -> Dictionary:
	var out := {}
	for fd in works(st, reg):
		out[fd["id"]] = method_level(reg, st["factories"][fd["id"]].get("method", reg.methods["start"]), fd["kombinat"])
	return out


## Year-end: repairs against wear, and technology following the machines of every works.
##   maint_funds  – bn M for repairs (state budget + enterprises), spread by capacity
##   coverage     – share (0–1) of this year's machine upkeep that was delivered (MethodsSystem)
##   knowhow      – extra technology points for every works (modules); they fade like any bonus
##   targets      – works id → level of its production method (MethodsSystem.targets)
## Covered upkeep holds technology at the method's level and wins back lost ground; missing upkeep lets
## it age. Technology above the level (Western packages of old saves, new works, know-how) fades back.
## Returns {MG, VG}: output-weighted technology and wear.
static func update_capital(st: Dictionary, reg, maint_funds: float, NI: float, coverage: float, knowhow: float, targets: Dictionary) -> Dictionary:
	var mm: Dictionary = reg.methods
	var ratio: float = maint_funds / maxf(reg.ep("maint_ref") * NI, 1e-9)
	var dwear: float = reg.ep("wear_drift") - reg.ep("wear_maint") * ratio
	var go := 0.0
	var tech_w := 0.0
	var wear_w := 0.0
	for id in st["factories"]:
		var f: Dictionary = st["factories"][id]
		f["tech_prev"] = f["tech"]
		var lvl: float = targets.get(id, float(reg.params["MG0"]))
		var tech: float = f["tech"]
		if tech > lvl: tech = lvl + (tech - lvl) * (1.0 - float(mm["bonus_decay"]))
		else: tech += (lvl - tech) * float(mm["recovery"]) * coverage
		f["tech"] = maxf(0.6 * lvl, tech - float(mm["ageing"]) * (1.0 - coverage) * lvl + knowhow)
		f["wear"] = clampf(float(f["wear"]) + dwear, reg.ep("wear_min"), reg.ep("wear_max"))
		go += float(f["output"])
		tech_w += float(f["output"]) * float(f["tech"])
		wear_w += float(f["output"]) * float(f["wear"])
	return {"MG": tech_w / go, "VG": wear_w / go}


# ---------- queries (map, UI) ----------

## Kombinate that produce energy and fuels (map mode "energy").
const ENERGY_KOMBINATE := ["ENERGY", "GAS", "HARDCOAL", "REFINERY"]


## Per-Bezirk values for map modes and the Bezirk window.
static func bezirk_metrics(st: Dictionary, reg) -> Dictionary:
	var m: Dictionary = st["macro"]
	var total_pop := 0.0
	for b in reg.bezirke:
		total_pop += float(b["population_1970"])
	var out := {}
	for b in reg.bezirke:
		out[b["id"]] = {"output": 0.0, "capacity": 0.0, "tech_w": 0.0, "wear_w": 0.0, "pollution_w": 0.0, "by_good": {}, "factories": 0,
			"workers": 0.0, "deposits": {}, "output_1970": 0.0, "energy": 0.0, "western": 0, "projects": 0, "project_value": 0.0}
	for fd in works(st, reg):
		var f: Dictionary = st["factories"][fd["id"]]
		var o: Dictionary = out[fd["bezirk"]]
		o["output"] += float(f["actual"])
		o["capacity"] += float(f["output"])
		o["workers"] += workers(st, reg, fd["id"])
		o["tech_w"] += float(f["actual"]) * float(f["tech"])
		o["wear_w"] += float(f["output"]) * float(f["wear"])
		o["pollution_w"] += float(f["actual"]) * float(fd["pollution"])
		o["output_1970"] += output_1970(fd)
		if fd["kombinat"] in ENERGY_KOMBINATE:
			o["energy"] += float(f["actual"])
		if fd["good"] != null:
			o["by_good"][fd["good"]] = float(o["by_good"].get(fd["good"], 0.0)) + float(f["actual"])
			o["factories"] += 1
		o["western"] += int(f.get("western", []).size())
	for pr in st["projects"]:
		var bz: String = pr.get("bezirk", "")
		if out.has(bz):
			out[bz]["projects"] += 1
			out[bz]["project_value"] += float(pr["cost"]) - float(pr["paid"])
	var env: float = st["modules"]["environment"]
	var pol_sum := 0.0
	for b in reg.bezirke:
		var o: Dictionary = out[b["id"]]
		var r: Dictionary = reg.region(b["region"])
		o["pollution"] = maxf(0.0, float(r["pollution_base"]) + float(b.get("pollution_offset", 0.0)) + o["pollution_w"] / maxf(o["output"], 1e-9) * 10.0
			+ (70.0 - env) + float(st["bezirke"][b["id"]]["pollution"]))
		pol_sum += o["pollution"] * float(b["population_1970"])
	var pol_avg := pol_sum / total_pop
	for b in reg.bezirke:
		var o: Dictionary = out[b["id"]]
		var sb: Dictionary = st["bezirke"][b["id"]]
		o["name"] = b["name"]
		o["region"] = b["region"]
		o["tech"] = o["tech_w"] / maxf(o["output"], 1e-9)
		o["wear"] = o["wear_w"] / maxf(o["capacity"], 1e-9)
		o["logistics"] = clampf(float(m["LS"]) + float(st["regions"][b["region"]]["ls_offset"]) + float(sb["ls_offset"]), 0.0, 100.0)
		o["population"] = float(m["Pop"]) * float(b["population_1970"]) / total_pop
		o["satisfaction"] = clampf(float(m["Z"]) - 0.1 * (o["pollution"] - pol_avg) + 0.1 * (o["logistics"] - float(m["LS"])) + float(sb["mood"]), 0.0, 100.0)
		o["flats"] = float(sb["flats"])
		var best := "NONE"; var best_v := 0.0
		for g in o["by_good"]:
			if o["by_good"][g] > best_v:
				best = g; best_v = o["by_good"][g]
		o["dominant_good"] = best
		o["productivity"] = o["output"] / maxf(o["workers"], 1e-9) * 1000.0
		o["plan"] = o["output"] / maxf(plan_target(st, reg, o["output_1970"]), 1e-9) * 100.0
		o.erase("tech_w"); o.erase("pollution_w"); o.erase("wear_w")
	for d in reg.deposits:
		out[d["bezirk"]]["deposits"][d["resource"]] = float(out[d["bezirk"]]["deposits"].get(d["resource"], 0.0)) + float(st["resources"]["deposits"][d["id"]])
	for bz in out:
		out[bz]["main_resource"] = _main_resource(st, reg, out[bz]["deposits"])
	return out


## Per-region values: the region's Bezirke added up (population-weighted where it is a level).
static func region_metrics(st: Dictionary, reg) -> Dictionary:
	var bm := bezirk_metrics(st, reg)
	var out := {}
	for r in reg.regions:
		var o := {"output": 0.0, "capacity": 0.0, "workers": 0.0, "by_good": {}, "factories": 0, "deposits": {}, "output_1970": 0.0,
			"energy": 0.0, "population": 0.0, "western": 0, "projects": 0, "project_value": 0.0, "flats": 0.0}
		var tech_w := 0.0; var wear_w := 0.0; var pop_w := {"pollution": 0.0, "satisfaction": 0.0, "logistics": 0.0}
		for bz in r["bezirke"]:
			var b: Dictionary = bm[bz]
			for k in ["output", "capacity", "workers", "factories", "output_1970", "energy", "population", "western", "projects", "project_value", "flats"]:
				o[k] += b[k]
			for g in b["by_good"]: o["by_good"][g] = float(o["by_good"].get(g, 0.0)) + float(b["by_good"][g])
			for res in b["deposits"]: o["deposits"][res] = float(o["deposits"].get(res, 0.0)) + float(b["deposits"][res])
			tech_w += b["tech"] * b["output"]; wear_w += b["wear"] * b["capacity"]
			for k in pop_w: pop_w[k] += float(b[k]) * float(b["population"])
		o["tech"] = tech_w / maxf(o["output"], 1e-9)
		o["wear"] = wear_w / maxf(o["capacity"], 1e-9)
		for k in pop_w: o[k] = pop_w[k] / maxf(o["population"], 1e-9)
		var best := "NONE"; var best_v := 0.0
		for g in o["by_good"]:
			if o["by_good"][g] > best_v:
				best = g; best_v = o["by_good"][g]
		o["dominant_good"] = best
		o["productivity"] = o["output"] / maxf(o["workers"], 1e-9) * 1000.0
		o["plan"] = o["output"] / maxf(plan_target(st, reg, o["output_1970"]), 1e-9) * 100.0
		o["main_resource"] = _main_resource(st, reg, o["deposits"])
		out[r["id"]] = o
	return out


static func _main_resource(st: Dictionary, reg, deposits: Dictionary) -> String:
	var main := "none"
	var best_share := 0.0
	for res in deposits:
		var share: float = float(deposits[res]) / maxf(_total_reserves(st, reg, res), 1e-9)
		if share > best_share:
			main = res; best_share = share
	return main


## Workforce of a works (thousand).
static func workers(st: Dictionary, reg, factory_id: String) -> float:
	return float(st["factories"][factory_id].get("workers", work_def(st, reg, factory_id).get("workers", 0.0)))


## Output per worker in thousand M (actual output).
static func productivity(st: Dictionary, reg, factory_id: String) -> float:
	return float(st["factories"][factory_id]["actual"]) / maxf(workers(st, reg, factory_id), 1e-9) * 1000.0


## 1970 output of a works (built works: their starting capacity).
static func output_1970(fd: Dictionary) -> float:
	return 278.08 * float(fd["share_1970"]) if fd.has("share_1970") else float(fd.get("output_start", 0.0))


## Why a works produces less than its capacity ("" if it does not).
static func shortfall_reason(st: Dictionary, fd: Dictionary) -> String:
	var f: Dictionary = st["factories"][fd["id"]]
	if float(f["actual"]) >= float(f["output"]) - 1e-9: return ""
	if fd["deposit"] != null and float(st["resources"]["deposits"][fd["deposit"]]) <= 0.0: return "deposit exhausted"
	if float(f.get("breakdown", 0.0)) > 0.0 and float(f.get("cut", 0.0)) <= 0.0: return "breakdowns (worn plant)"
	if fd["deposit"] != null: return "extraction limit"
	return "input shortage"


## Per Kombinat: works, output, workforce, productivity and its change since 1970.
static func kombinate_view(st: Dictionary, reg) -> Array:
	var out := []
	for k in reg.kombinate:
		var sites := []
		var o := 0.0; var w := 0.0; var o70 := 0.0; var w70 := 0.0; var tech_cap := 0.0; var wear_cap := 0.0; var cap := 0.0; var o_prev := 0.0
		for fd in works(st, reg):
			if fd["kombinat"] != k["id"]:
				continue
			var f: Dictionary = st["factories"][fd["id"]]
			o += float(f["actual"]); w += workers(st, reg, fd["id"])
			o_prev += float(f.get("actual_prev", f["actual"]))
			cap += float(f["output"]); tech_cap += float(f["output"]) * float(f["tech"]); wear_cap += float(f["output"]) * float(f["wear"])
			o70 += output_1970(fd); w70 += float(fd["workers"])
			sites.append({"id": fd["id"], "name": fd["name"], "bezirk": fd["bezirk"], "bezirk_name": reg.bezirk(fd["bezirk"])["name"],
				"region": fd["region"], "capacity": f["output"], "output": f["actual"], "workers": workers(st, reg, fd["id"]),
				"productivity": productivity(st, reg, fd["id"]), "tech": f["tech"], "wear": f["wear"], "upgradable": fd["upgradable"],
				"western": f.get("western", []).size(), "built": fd.has("output_start"),
				"shortfall": 1.0 - float(f["actual"]) / float(f["output"]), "shortfall_reason": shortfall_reason(st, fd)})
		var prod: float = o / maxf(w, 1e-9) * 1000.0
		out.append({"id": k["id"], "name": k["name"], "good": k["good"], "sector": k["sector"], "output": o, "workers": w,
			"productivity": prod, "productivity_index": prod / (o70 / maxf(w70, 1e-9) * 1000.0) * 100.0, "tech": tech_cap / maxf(cap, 1e-9),
			"wear": wear_cap / maxf(cap, 1e-9), "modernisation_gain": k["modernisation_gain"], "inputs": k["inputs"], "critical": k["critical"], "sites": sites,
			"capacity": cap, "output_prev": o_prev, "output_1970": o70, "plan": o / maxf(plan_target(st, reg, o70), 1e-9)})
	return out


## Output per worker (thousand M) per good; "other" = residual economy.
static func productivity_by_good(st: Dictionary, reg) -> Dictionary:
	var o := {}; var w := {}
	for fd in works(st, reg):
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
