extends RefCounted
## Creates the mutable game state. The state is one plain Dictionary tree:
## JSON-serialisable (string keys only), no objects, no references to data.
## Systems read and write it; nothing else holds game state.

const SAVE_VERSION := 3
const Resources := preload("res://core/systems/resource_system.gd")
const ColdWar := preload("res://core/systems/coldwar_system.gd")
const Race := preload("res://core/systems/race_system.gd")
const Plan := preload("res://core/systems/plan_system.gd")
const Budget := preload("res://core/systems/budget_system.gd")
const Construction := preload("res://core/systems/construction_system.gd")
const Machinery := preload("res://core/systems/machinery_system.gd")
const Principles := preload("res://core/systems/principle_system.gd")


static func create(reg) -> Dictionary:
	var p: Dictionary = reg.params
	var st := {
		"version": SAVE_VERSION,
		"year": 1970,
		"policies": {"intensity": {}, "effective": {}, "log": {}},
		"modules": {"level": {}, "funds": 0.0, "private_share": 0.0, "environment": p["ENV0"],
			"exposure": 0.0, "scandal": false, "scandal_VK": 0.0, "oil_cut": false},
		# macro = national aggregates at the end of the last simulated year
		"macro": {
			"GO": 278.08, "NI": 109.47, "MI": p["MI0"], "Rent": 0.536, "Sub": 11.4,
			"VG": p["VG0"], "Z": 50.0, "LL": 100.0, "E": 100.0, "O": 17519.0,
			"Pop": 17.068, "D": 2.0, "WF": p["WF0"], "PB": 60.0, "MB": 70.0,
			"iq": p["iq_ref"], "Tech": 0.0, "MG": p["MG0"], "MG_prev": p["MG0"],
			"LS": p["LS0"], "Loy": 50.0, "KU": 0.0, "RENTch": 0.0, "g": 0.0,
			"DQ": 2.0 / (p["s_ex"] * 109.47 * 0.536), "VK": p["vk_base"], "Bal": 0.0,
			"C": reg.ep("c_ref") * 109.47, "c": reg.ep("c_ref"), "status": "OK", "C70_per_head": reg.ep("c_ref") * 109.47 / 17.068,
			"Sub_need": 11.4, "general_share": 0.04, "Rev": 0.0, "Exp": 0.0, "Ex": p["s_ex"] * 109.47 * 0.536, "internal_debt": 0.0,
		},
		"regions": {},
		"factories": {},
		"projects": [],
		"stock": {"MACH": {}, "RAW": 0.0, "CONS": 0.0},
		"accounts": {"vm_reserves": 0.0, "rgw_balance": 0.0},
		"trade": {"volume": {}, "year_vm_sales": 0.0, "year_cons_exported": 0.0},
		"history": [],
		"events": [],
		"next_id": 1,
	}
	for pol in reg.policies:
		st["policies"]["intensity"][pol["key"]] = 0.0
		st["policies"]["effective"][pol["key"]] = 0.0
		st["policies"]["log"][pol["key"]] = {"1970": 0.0}
	for m in reg.modules:
		st["modules"]["level"][m["key"]] = 0
	st["modules"]["private_share"] = reg.mp("MIT", "start_share")
	for r in reg.regions:
		st["regions"][r["id"]] = {"ls_offset": 0.0}
	var wear70: Dictionary = reg.economy["wear_1970"]
	for f in reg.factories:
		var cap: float = 278.08 * float(f["share_1970"])
		var wear: float = float(wear70.get(reg.kombinat(f["kombinat"])["sector"], p["VG0"]))
		st["factories"][f["id"]] = {"output": cap, "actual": cap, "tech": p["MG0"], "tech_prev": p["MG0"], "wear": wear,
			"workers": float(f["workers"]), "western": []}
	for origin in reg.goods["MACH"]["origins"]:
		st["stock"]["MACH"][origin] = float(reg.goods["MACH"]["start_stock"].get(origin, 0.0))
	st["stock"]["RAW"] = float(reg.goods["RAW"]["start_stock"])
	st["stock"]["CONS"] = float(reg.goods["CONS"]["start_stock"])
	st["stock"]["ARMS"] = float(reg.goods["ARMS"]["start_stock"])
	var base := Resources.baseline(reg)
	st["resources"] = {"go_1970": 278.08, "deposits": {}, "plan_import": {}, "last": {}, "extra_cost_xtr": 0.0}
	for d in reg.deposits:
		st["resources"]["deposits"][d["id"]] = float(d["reserves"])
	for r in reg.resources:
		st["stock"][r["id"]] = 0.0
		st["resources"]["plan_import"][r["id"]] = base[r["id"]]["plan_import"]
	ColdWar.init_state(st, reg)
	Principles.init_state(st, reg)
	Budget.init_state(st, reg)
	Construction.init_state(st, reg)
	Machinery.init_state(st)
	Race.init_state(st, reg)
	Plan.init_state(st)
	st["macro"].merge({"tension": st["coldwar"]["tension"], "intervention": 0.0, "border_level": 2.0, "defence_level": 2.0}, true)
	for m in reg.markets:
		st["trade"]["volume"][m["id"]] = {}
		for g in m["goods"]:
			st["trade"]["volume"][m["id"]][g] = {"bought": 0.0, "sold": 0.0}
	return st


static func to_json(st: Dictionary) -> String:
	return JSON.stringify(st, "", false, true)


## `reg` (optional) fills in policies and modules added after the save was made.
static func from_json(text: String, reg = null) -> Dictionary:
	var st = JSON.parse_string(text)
	assert(st is Dictionary and int(st.get("version", 0)) == SAVE_VERSION, "Incompatible save")
	if reg != null:
		for pol in reg.policies:
			var k: String = pol["key"]
			if not st["policies"]["intensity"].has(k):
				st["policies"]["intensity"][k] = 0.0; st["policies"]["effective"][k] = 0.0
				st["policies"]["log"][k] = {"1970": 0.0}
		for m in reg.modules:
			if not st["modules"]["level"].has(m["key"]): st["modules"]["level"][m["key"]] = 0
		Principles.fill_missing(st, reg)
		for s in reg.economy["settings"]:
			if not st["budget"].has(s["key"]): st["budget"][s["key"]] = float(s["default"])
		if not st.has("race"): Race.init_state(st, reg)
		if not st.has("plan"): Plan.init_state(st)
	# JSON turns integers into floats; restore the few that must be ints
	st["year"] = int(st["year"]); st["next_id"] = int(st["next_id"])
	for k in st["modules"]["level"]:
		st["modules"]["level"][k] = int(st["modules"]["level"][k])
	for pr in st["projects"]:
		pr["id"] = int(pr["id"]); pr["years"] = int(pr["years"])
		if pr.has("done_year"): pr["done_year"] = int(pr["done_year"])
	for o in st["machinery"]["orders"]:
		o["id"] = int(o["id"]); o["arrive_year"] = int(o["arrive_year"])
	for c in st["machinery"]["compensation"]:
		c["years_left"] = int(c["years_left"])
	st["coldwar"]["defence"] = int(st["coldwar"]["defence"]); st["coldwar"]["border"] = int(st["coldwar"]["border"])
	st["budget_state"]["price_level_prev"] = int(st["budget_state"]["price_level_prev"])
	st["race"]["doping"] = int(st["race"]["doping"])
	for gy in st["race"]["games"]:
		var row: Array = st["race"]["games"][gy]["GDR"]
		for i in row.size(): row[i] = int(row[i])
	for k in st["race"]["trophies"]: st["race"]["trophies"][k] = int(st["race"]["trophies"][k])
	for a in st.get("plan", {}).get("anchors", []): a["from"] = int(a["from"])
	for id in st.get("plan", {}).get("plans", {}):
		var pl: Dictionary = st["plan"]["plans"][id]
		for k in pl.get("promises", {}): pl["promises"][k] = int(pl["promises"][k])
		if pl.has("acc"): pl["acc"]["years"] = int(pl["acc"]["years"])
	for i in st["race"]["scandals"].size(): st["race"]["scandals"][i] = int(st["race"]["scandals"][i])
	for id in st["factories"]:
		for w in st["factories"][id].get("western", []):
			w["year"] = int(w["year"])
	return st
