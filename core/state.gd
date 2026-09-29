extends RefCounted
## Creates the mutable game state. The state is one plain Dictionary tree:
## JSON-serialisable (string keys only), no objects, no references to data.
## Systems read and write it; nothing else holds game state.

const SAVE_VERSION := 2
const Resources := preload("res://core/systems/resource_system.gd")
const ColdWar := preload("res://core/systems/coldwar_system.gd")


static func create(reg) -> Dictionary:
	var p: Dictionary = reg.params
	var st := {
		"version": SAVE_VERSION,
		"year": 1970,
		"levers": {"c": 0.71, "h": 0.09, "X": 0.0, "q": 0.0, "m": 0.25, "j": 0.02, "r_mach": p["r_mach_default"]},
		"policies": {"intensity": {}, "effective": {}, "log": {}},
		"modules": {"level": {}, "funds": 0.0, "private_share": 0.0, "environment": p["ENV0"],
			"exposure": 0.0, "scandal": false, "scandal_VK": 0.0, "oil_cut": false},
		# macro = national aggregates at the end of the last simulated year
		"macro": {
			"GO": 278.08, "NI": 109.47, "MI": p["MI0"], "Rent": 0.536, "Sub": 11.4,
			"VG": p["VG0"], "Z": 50.0, "LL": 100.0, "E": 100.0, "O": 17519.0,
			"Pop": 17.068, "D": 2.0, "WF": p["WF0"], "PB": 60.0, "MB": 70.0,
			"iq": p["iq_ref"], "Tech": 0.0, "c": 0.71, "MG": p["MG0"], "MG_prev": p["MG0"],
			"LS": p["LS0"], "Loy": 50.0, "KU": 0.0, "RENTch": 0.0, "g": 0.0,
			"DQ": 2.0 / (p["s_ex"] * 109.47 * 0.536), "VK": p["vk_base"], "Bal": 0.0,
			"C": 0.0, "status": "OK", "C70_per_head": 0.71 * 109.47 / 17.068,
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
	for f in reg.factories:
		var cap: float = 278.08 * float(f["share_1970"])
		st["factories"][f["id"]] = {"output": cap, "actual": cap, "tech": p["MG0"], "tech_prev": p["MG0"]}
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
	st["macro"].merge({"tension": st["coldwar"]["tension"], "intervention": 0.0, "border_level": 2.0, "defence_level": 2.0}, true)
	for m in reg.markets:
		st["trade"]["volume"][m["id"]] = {}
		for g in m["goods"]:
			st["trade"]["volume"][m["id"]][g] = {"bought": 0.0, "sold": 0.0}
	return st


static func to_json(st: Dictionary) -> String:
	return JSON.stringify(st, "", false, true)


static func from_json(text: String) -> Dictionary:
	var st = JSON.parse_string(text)
	assert(st is Dictionary and int(st.get("version", 0)) == SAVE_VERSION, "Incompatible save")
	# JSON turns integers into floats; restore the few that must be ints
	st["year"] = int(st["year"]); st["next_id"] = int(st["next_id"])
	for k in st["modules"]["level"]:
		st["modules"]["level"][k] = int(st["modules"]["level"][k])
	for pr in st["projects"]:
		pr["id"] = int(pr["id"]); pr["done_year"] = int(pr["done_year"])
	return st
