extends RefCounted
## Resources (lignite, hard coal, iron ore, oil, gas, copper, potash).
##
## Each year, per resource:
##   demand      = Σ works capacity × input coefficient of its Kombinat
##   production  = Σ mining works capacity × extraction rate, limited by the deposit
##                 (yearly capacity and remaining reserves; deposits belong to a Bezirk)
##   plan import = RGW contract: the 1970 deficit, growing with the economy (free, already in the plan)
## Surplus goes into the state stock (above a cap it is exported under the plan).
## A deficit is covered from stock, then by extra RGW deliveries (paid in XTR, up to a share
## of demand), and the rest is a SHORTAGE: consuming works lose output this year.
##
## Without player actions demand, production and plan imports all grow at the same rate,
## so there is never a shortage. Worn-out works also lose output to breakdowns (IndustrySystem.breakdown).

const Industry := preload("res://core/systems/industry_system.gd")


## 1970 demand, production and plan import per resource (from data).
static func baseline(reg) -> Dictionary:
	var out := {}
	for r in reg.resources:
		out[r["id"]] = {"demand": 0.0, "production": 0.0}
	for s in reg.factories:
		var cap: float = 278.08 * float(s["share_1970"])
		var k: Dictionary = reg.kombinat(s["kombinat"])
		for res in k["inputs"]:
			out[res]["demand"] += cap * float(k["inputs"][res])
		for res in s["extracts"]:
			out[res]["production"] += cap * float(s["extracts"][res])
	for res in out:
		out[res]["plan_import"] = maxf(0.0, out[res]["demand"] - out[res]["production"])
	return out


## Runs the yearly balance after factory capacities have grown. Sets each work's
## actual output and t["GO"]. Needs t["events"].
static func balance(st: Dictionary, reg, t: Dictionary) -> void:
	var rs: Dictionary = st["resources"]
	var go_cap := 0.0
	for id in st["factories"]:
		go_cap += float(st["factories"][id]["output"])
	var scale: float = go_cap / float(rs["go_1970"])
	var cut := {}          # site id -> output loss share
	var demand := {}
	var production := {}
	for r in reg.resources:
		demand[r["id"]] = 0.0; production[r["id"]] = 0.0
	# demand
	for s in Industry.works(st, reg):
		cut[s["id"]] = 0.0
		var k: Dictionary = reg.kombinat(s["kombinat"])
		for res in k["inputs"]:
			demand[res] += float(st["factories"][s["id"]]["output"]) * float(k["inputs"][res])
	# production, limited by deposits
	var wanted := {}   # deposit -> wanted extraction
	for s in Industry.works(st, reg):
		if s["deposit"] != null:
			for res in s["extracts"]:
				wanted[s["deposit"]] = float(wanted.get(s["deposit"], 0.0)) + float(st["factories"][s["id"]]["output"]) * float(s["extracts"][res])
	var got := {}
	for d in reg.deposits:
		var w: float = wanted.get(d["id"], 0.0)
		var left: float = rs["deposits"][d["id"]]
		var ext := minf(w, minf(deposit_capacity(st, d), left))
		rs["deposits"][d["id"]] = left - ext
		production[d["resource"]] += ext
		got[d["id"]] = ext
		if left > 0.0 and left - ext <= 0.0:
			t["events"].append({"type": "depleted", "text": "%s is exhausted." % d["name"]})
	for s in Industry.works(st, reg):
		if s["deposit"] != null and float(wanted.get(s["deposit"], 0.0)) > 0.0:
			cut[s["id"]] = 1.0 - float(got[s["deposit"]]) / float(wanted[s["deposit"]])
	# balance per resource
	var shortage_ratio := {}
	var report := {}
	var xtr_cost := 0.0
	for r in reg.resources:
		var id: String = r["id"]
		var plan: float = float(rs["plan_import"][id]) * scale
		var net: float = production[id] + plan - demand[id]
		var from_stock := 0.0; var extra := 0.0; var short := 0.0; var exported := 0.0
		var stock: float = st["stock"][id]
		if net >= 0.0:
			stock += net
			var cap: float = float(reg.resource_cfg["stock_cap_share"]) * maxf(demand[id], production[id])
			exported = maxf(0.0, stock - cap)
			stock -= exported
		else:
			var need := -net
			from_stock = minf(stock, need); stock -= from_stock; need -= from_stock
			extra = minf(need, float(reg.resource_cfg["extra_contract_share"]) * demand[id]); need -= extra
			xtr_cost += extra * float(r["contract_price_xtr"])
			short = need
		st["stock"][id] = stock
		shortage_ratio[id] = short / demand[id] if demand[id] > 0.0 else 0.0
		report[id] = {"demand": demand[id], "production": production[id], "plan_import": plan, "from_stock": from_stock,
			"extra_import": extra, "shortage": short, "plan_export": exported, "stock": stock}
		if short > 1e-9:
			t["events"].append({"type": "shortage", "text": "Shortage of %s: %.1f %s missing (%.0f%% of demand)." % [r["name"], short, r["unit"], 100.0 * shortage_ratio[id]]})
	st["accounts"]["rgw_balance"] = float(st["accounts"]["rgw_balance"]) - xtr_cost
	# consuming works lose output in proportion to the worst shortage among their inputs
	var sev: float = reg.resource_cfg["noncritical_severity"]
	for s in Industry.works(st, reg):
		var k: Dictionary = reg.kombinat(s["kombinat"])
		for res in k["inputs"]:
			var weight: float = 1.0 if res in k["critical"] else sev
			cut[s["id"]] = maxf(cut[s["id"]], shortage_ratio[res] * weight)
	var go := 0.0
	for s in Industry.works(st, reg):
		var f: Dictionary = st["factories"][s["id"]]
		f["actual_prev"] = float(f.get("actual", f["output"]))   # last year's output (UI: change per year)
		f["cut"] = clampf(cut[s["id"]], 0.0, 1.0)
		f["actual"] = float(f["output"]) * (1.0 - f["cut"]) * (1.0 - float(f.get("breakdown", 0.0)))
		go += float(f["actual"])
	rs["last"] = report
	rs["extra_cost_xtr"] = xtr_cost
	t["GO"] = go


## Yearly extraction limit of a deposit (raised by new mining fields).
static func deposit_capacity(st: Dictionary, d: Dictionary) -> float:
	return float(d["capacity"]) * float(st["resources"].get("deposit_cap", {}).get(d["id"], 1.0))
