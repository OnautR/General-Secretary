extends RefCounted
## Static game data loaded from res://data/*.json. Read-only at runtime.
## Everything tunable lives in data, never in code.

var params: Dictionary = {}
var channels: Array = []
var level_names: Array = []
var level_intensity: Array = []
var policies: Array = []        # simple reforms (buff policies)
var modules: Array = []         # structural decisions
var series: Dictionary = {}
var regions: Array = []
var factories: Array = []      # works (sites)
var kombinate: Array = []
var bezirke: Array = []
var resources: Array = []
var deposits: Array = []
var resource_cfg: Dictionary = {}
var goods: Dictionary = {}
var markets: Array = []
var map_modes: Array = []
var politburo: Dictionary = {}
var coldwar: Dictionary = {}
var economy: Dictionary = {}      # budget settings, lines, economy parameters
var construction: Dictionary = {} # building & expansion catalogue
var machinery: Dictionary = {}    # Western machinery packages
var principles: Dictionary = {}   # core laws: categories with options
var race: Dictionary = {}         # the race with the West: countries, categories, Games, trophies
var plans: Dictionary = {}        # five-year plans: congresses, targets and ambition levels

var _by_id := {}   # "kind:id" -> definition


func _init(dir: String = "res://data") -> void:
	params = load_json(dir + "/params.json")
	var pol: Dictionary = load_json(dir + "/policies.json")
	channels = pol["channels"]; level_names = pol["level_names"]
	level_intensity = pol["level_intensity"]; policies = pol["policies"]
	modules = load_json(dir + "/modules.json")["modules"]
	series = load_json(dir + "/timeseries.json")
	var rg: Dictionary = load_json(dir + "/regions.json")
	regions = rg["regions"]; bezirke = rg["bezirke"]
	var fac: Dictionary = load_json(dir + "/factories.json")
	factories = fac["factories"]; kombinate = fac["kombinate"]
	resource_cfg = load_json(dir + "/resources.json")
	resources = resource_cfg["resources"]; deposits = resource_cfg["deposits"]
	goods = load_json(dir + "/goods.json")["goods"]
	markets = load_json(dir + "/markets.json")["markets"]
	map_modes = load_json(dir + "/map_modes.json")["modes"]
	politburo = load_json(dir + "/politburo.json")
	coldwar = load_json(dir + "/coldwar.json")
	economy = load_json(dir + "/economy.json")
	construction = load_json(dir + "/construction.json")
	machinery = load_json(dir + "/machinery.json")
	principles = load_json(dir + "/principles.json")
	race = load_json(dir + "/race.json")
	plans = load_json(dir + "/plans.json")
	race["gdr_baseline"] = load_json(dir + "/race_baseline.json")["years"] if FileAccess.file_exists(dir + "/race_baseline.json") else {}
	for kind in ["policy", "module", "region", "factory", "market", "map_mode", "kombinat", "bezirk", "resource", "deposit",
			"setting", "works_action", "bezirk_project", "package"]:
		var arr: Array = {"policy": policies, "module": modules, "region": regions, "factory": factories,
			"market": markets, "map_mode": map_modes, "kombinat": kombinate, "bezirk": bezirke, "resource": resources,
			"deposit": deposits, "setting": economy["settings"], "works_action": construction["works_actions"],
			"bezirk_project": construction["bezirk_projects"], "package": machinery["packages"]}[kind]
		for d in arr:
			_by_id[kind + ":" + str(d.get("id", d.get("key")))] = d
	for c in principles["categories"]:
		_by_id["principle:" + c["id"]] = c
		for o in c["options"]: _by_id["option:" + o["id"]] = o
	var errors := validate()
	assert(errors.is_empty(), "Data errors: " + ", ".join(errors))


func policy(key: String) -> Dictionary: return _by_id.get("policy:" + key, {})
func module(key: String) -> Dictionary: return _by_id.get("module:" + key, {})
func region(id: String) -> Dictionary: return _by_id.get("region:" + id, {})
func factory(id: String) -> Dictionary: return _by_id.get("factory:" + id, {})
func market(id: String) -> Dictionary: return _by_id.get("market:" + id, {})
func map_mode(id: String) -> Dictionary: return _by_id.get("map_mode:" + id, {})
func kombinat(id: String) -> Dictionary: return _by_id.get("kombinat:" + id, {})
func bezirk(id: String) -> Dictionary: return _by_id.get("bezirk:" + id, {})
func resource(id: String) -> Dictionary: return _by_id.get("resource:" + id, {})
func deposit(id: String) -> Dictionary: return _by_id.get("deposit:" + id, {})
func setting(key: String) -> Dictionary: return _by_id.get("setting:" + key, {})
func works_action(id: String) -> Dictionary: return _by_id.get("works_action:" + id, {})
func bezirk_project(id: String) -> Dictionary: return _by_id.get("bezirk_project:" + id, {})
func package(id: String) -> Dictionary: return _by_id.get("package:" + id, {})
## Core law category (C_ECO, C_DEF, …) and one of its options.
func principle(id: String) -> Dictionary: return _by_id.get("principle:" + id, {})
func option(id: String) -> Dictionary: return _by_id.get("option:" + id, {})

## Economy parameter (data/economy.json "params").
func ep(name: String) -> float:
	return float(economy["params"][name])

## Anything that can be stocked and traded: goods (MACH/RAW/CONS) and resources.
## Returns {name, unit, lot}.
func tradeable(id: String) -> Dictionary:
	if goods.has(id):
		return {"name": goods[id]["name"], "unit": "bn M", "lot": goods[id].get("lot", 0.5)}
	var r := resource(id)
	return {} if r.is_empty() else {"name": r["name"], "unit": r["unit"], "lot": r["lot"]}

## Module parameter (scalar).
func mp(key: String, name: String) -> float:
	return float(module(key)["params"][name])

## Module parameter (per-level array).
func mpl(key: String, name: String, level: int) -> float:
	return float(module(key)["params"][name][level])

## Exogenous time series value; years without data use the series default.
func series_value(name: String, year: int) -> float:
	return float(series[name].get(str(year), series["default"][name]))


func validate() -> Array:
	var errors := []
	var share := 0.0
	for f in factories:
		share += float(f["share_1970"])
		if region(f["region"]).is_empty():
			errors.append("factory %s: unknown region %s" % [f["id"], f["region"]])
		if f["good"] != null and not goods.has(f["good"]):
			errors.append("factory %s: unknown good %s" % [f["id"], f["good"]])
		if kombinat(f["kombinat"]).is_empty():
			errors.append("factory %s: unknown kombinat %s" % [f["id"], f["kombinat"]])
		if bezirk(f["bezirk"]).is_empty() or bezirk(f["bezirk"])["region"] != f["region"]:
			errors.append("factory %s: bezirk %s missing or not in region %s" % [f["id"], f["bezirk"], f["region"]])
		if f["deposit"] != null and deposit(f["deposit"]).is_empty():
			errors.append("factory %s: unknown deposit %s" % [f["id"], f["deposit"]])
	if absf(share - 1.0) > 1e-6:
		errors.append("factory shares sum to %f, expected 1" % share)
	for p in policies:
		for ch in p["effects"]:
			if not ch in channels:
				errors.append("policy %s: unknown channel %s" % [p["key"], ch])
	for k in kombinate:
		for res in k["inputs"]:
			if resource(res).is_empty():
				errors.append("kombinat %s: unknown resource %s" % [k["id"], res])
	for d in deposits:
		if bezirk(d["bezirk"]).is_empty() or resource(d["resource"]).is_empty():
			errors.append("deposit %s: unknown bezirk or resource" % d["id"])
	for m in markets:
		for g in m["goods"]:
			if tradeable(g).is_empty():
				errors.append("market %s: unknown good %s" % [m["id"], g])
	for pk in machinery["packages"]:
		for k in pk["kombinate"]:
			if kombinat(k).is_empty():
				errors.append("package %s: unknown kombinat %s" % [pk["id"], k])
	for s in economy["settings"]:
		if not (float(s["min"]) <= float(s["default"]) and float(s["default"]) <= float(s["max"])):
			errors.append("setting %s: default outside range" % s["key"])
	for p in policies + modules:
		if p.has("core") and principle(p["core"]).is_empty():
			errors.append("%s: unknown core law %s" % [p["key"], p["core"]])
		for o in p.get("requires", []):
			var ok := false
			for x in principle(p.get("core", ""))["options"] if p.has("core") else []: if x["id"] == o: ok = true
			if not ok: errors.append("%s: requires %s, which is not an option of its core law" % [p["key"], o])
	for c in principles["categories"]:
		for o in c["options"]:
			for ch in o["effects"]:
				if not ch in channels: errors.append("option %s: unknown channel %s" % [o["id"], ch])
			for k in o.get("caps", {}):
				if policy(k).is_empty() and module(k).is_empty(): errors.append("option %s: cap on unknown law %s" % [o["id"], k])
			for f in o["support"]:
				if not f in ["ECON", "SEC", "IDEO", "MOS"]: errors.append("option %s: unknown faction %s" % [o["id"], f])
		if not c["options"][0]["effects"].is_empty():
			errors.append("core law %s: the historical (first) option must have no effects" % c["id"])
	for mm in map_modes:
		if not mm.has("metric"):
			errors.append("map mode %s: no metric" % mm["id"])
	return errors


static func load_json(path: String) -> Variant:
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text)
	assert(data != null, "Could not parse " + path)
	return data
