extends RefCounted
## Public opinion (data/public_opinion.json): what the people are angry about and which laws they want.
## Grievances 0–100 come from the state (living standard, shortages, housing, freedom), each with the causes
## behind it. A bill's public reception = Σ grievance × how the bill answers it. Members of the Politbüro and the
## Central Committee feel it according to their faction's sensitivity, the more the lower satisfaction is.

const Registry := preload("res://core/registry.gd")

var game
var cfg: Dictionary
var _key := ""
var _cache := {}


func _init(g) -> void:
	game = g
	cfg = Registry.load_json("res://data/public_opinion.json")


## {id: {value, name, demand, causes: [text]}} for the current state (cached per day and state).
func grievances() -> Dictionary:
	var st: Dictionary = game.state
	var key := JSON.stringify([game.year(), st.get("clock_day", 0), st.get("laws", {}).get("climate", 0), st["policies"]["effective"].get("REP", 0),
		st.get("principles", {}).get("current", {}), st.get("coldwar", {}).get("border", 2), game.history().size()])
	if key != _key:
		_cache = _compute(); _key = key
	return _cache


func _compute() -> Dictionary:
	var m: Dictionary = game.macro()
	var st: Dictionary = game.state
	var gv: Dictionary = cfg["grievances"]
	var out := {}
	# living standard: expectations above what people get, and falling consumption per head
	var g: Dictionary = gv["living"]
	var gap := float(m.get("E", 100.0)) - float(m.get("LL", 100.0))
	var cut := 0.0
	var h: Array = game.history()
	if h.size() >= 2:
		var a: Dictionary = h[-2]; var b: Dictionary = h[-1]
		cut = maxf(0.0, float(a["C"]) / float(a["Pop"]) - float(b["C"]) / float(b["Pop"])) / maxf(float(a["C"]) / float(a["Pop"]), 1e-9) * 100.0
	var causes := []
	if gap > 1.0: causes.append("expectations %.0f points above the living standard" % gap)
	if cut > 0.2: causes.append("consumption per head fell %.1f %%" % cut)
	var rv: Dictionary = st.get("rivalry", {})
	if float(rv.get("c_ratio", 0.0)) > 0.0 and float(rv.get("tv_factor", 1.0)) > 1.0:
		causes.append("West German TV: the Federal Republic consumes %.1f× as much per head" % (1.0 / float(rv["c_ratio"])))
	out["living"] = _g(g, float(g["base"]) + float(g["per_expectation_gap"]) * gap + float(g["per_consumption_cut"]) * cut, causes)
	# shortages: logistics, money with nothing to buy, resource shortages
	g = gv["supply"]
	var ls := float(m.get("LS", 60.0)); var ku := float(m.get("KU", 0.0)) / maxf(float(m.get("NI", 1.0)), 1e-9) * 100.0
	var short := 0
	for r in game.resource_view()["resources"]:
		if float(r["balance"].get("shortage", 0.0)) > 0.001: short += 1
	causes = []
	if ls < float(g["logistics_ref"]): causes.append("logistics at %.0f – late deliveries, empty shelves" % ls)
	if ku > 5.0: causes.append("purchasing-power overhang %.0f %% of national income – money with nothing to buy" % ku)
	if short > 0: causes.append("%d raw material%s short" % [short, "" if short == 1 else "s"])
	out["supply"] = _g(g, float(g["base"]) + float(g["per_logistics_point"]) * maxf(0.0, float(g["logistics_ref"]) - ls)
		+ float(g["per_overhang_pct"]) * ku + float(g["per_resource_shortage"]) * short, causes)
	# housing: the waiting list for flats
	g = gv["housing"]
	var wf := float(m.get("WF", 1000.0)) / float(game.reg.params.get("WF0", 1000.0))
	out["housing"] = _g(g, float(g["per_waiting_share"]) * wf, ["%.0f thousand households waiting for a flat" % float(m.get("WF", 0.0))] if wf > 0.3 else [])
	# freedom: repression, fear, a closed border, the pull of the West
	g = gv["freedom"]
	var v := float(g["base"])
	causes = []
	var clim := float(st.get("laws", {}).get("climate", 0.0))
	v += float(g["per_climate"]) * clim
	if clim > 20.0: causes.append("climate of fear %.0f" % clim)
	var rep := float(st["policies"]["effective"].get("REP", 0.0))
	v += float(g["per_surveillance"]) * rep
	if rep > 0.05: causes.append("surveillance build-up")
	if st.has("principles"):
		for cat in st["principles"]["current"]:
			var oid: String = st["principles"]["current"][cat]
			if g["options"].has(oid) and float(g["options"][oid]) > 0.0:
				v += float(g["options"][oid]); causes.append(game.reg.option(oid)["name"].to_lower())
	if st.has("coldwar"):
		var bl: int = int(st["coldwar"]["border"])
		v += float(g["border"][bl])
		if bl == 3: causes.append("hermetic border")
	var o := float(m.get("O", 0.0))
	if o > float(g["emigrant_ref"]):
		v += float(g["per_10k_emigrants_above"]) * (o - float(g["emigrant_ref"])) / 10000.0
		causes.append("%s exit applications" % _thousands(o))
	out["freedom"] = _g(g, v, causes)
	return out


func _g(def: Dictionary, v: float, causes: Array) -> Dictionary:
	return {"value": clampf(v, 0.0, 100.0), "name": def["name"], "demand": def["demand"], "causes": causes}


func _thousands(v: float) -> String:
	return "%d,%03d" % [int(v) / 1000, int(v) % 1000] if v >= 1000.0 else str(int(v))


## How strongly opinion counts now: rises as satisfaction falls.
func pressure() -> float:
	var p: Dictionary = cfg["params"]
	var z := float(game.macro().get("Z", 50.0))
	return clampf(float(p["pressure_base"]) + (float(p["z_ref"]) - z) / float(p["z_span"]), float(p["pressure_min"]), float(p["pressure_max"]))


## How a bill answers each grievance: {grievance: −1…+1 (scaled by the size of the step)}.
func answers(b: Dictionary, pol) -> Dictionary:
	var out := {}
	for gid in cfg["answers"]:
		var t: Dictionary = cfg["answers"][gid]
		var a := 0.0
		if pol.is_core(b["key"]):
			var to: String = pol.core_option(b["key"], int(b["level"]))["id"]
			var from: String = pol.core_option(b["key"], pol.level_of(b["key"], false))["id"]
			a = float(t.get(to, 0.0)) - float(t.get(from, 0.0))
		elif t.has(b["key"]):
			a = float(t[b["key"]]) * clampf(float(pol.step_of(b)) * 0.5, -1.0, 1.0)   # the first step counts half
		if absf(a) > 0.001: out[gid] = a
	return out


## The people's verdict on a bill: Σ grievance × answer (about −2…+2), and the reasons.
func reception(b: Dictionary, pol) -> Dictionary:
	var gr := grievances()
	var ans := answers(b, pol)
	var total := 0.0
	var why := []
	for gid in ans:
		var x: float = gr[gid]["value"] / 100.0 * float(ans[gid])
		total += x
		why.append([gr[gid]["name"], x])
	why.sort_custom(func(p, q): return absf(p[1]) > absf(q[1]))
	return {"value": total, "why": why}


## Shift of a member's score from public opinion (his faction's sensitivity × reception × pressure).
func member_shift(faction: String, b: Dictionary, pol) -> float:
	var sens: Dictionary = cfg["sensitivity"].get(faction, {})
	if sens.is_empty(): return 0.0
	var gr := grievances()
	var ans := answers(b, pol)
	var s := 0.0
	for gid in ans:
		s += float(sens.get(gid, 0.0)) * gr[gid]["value"] / 100.0 * float(ans[gid])
	return s * pressure() * float(cfg["params"]["scale"])
