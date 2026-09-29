extends RefCounted
## The game backend. The ONLY entry point for UI, tests and later AI/scripting.
##
##   var game = Game.new()               # loads res://data
##   game.execute({"type": "set_lever", "key": "c", "value": 0.72})
##   game.advance_year()                 # one simulated year
##   game.state                          # full state (read-only for callers)
##
## Rules:
## - Callers never write game.state directly; they send commands via execute().
## - Every command returns {ok: bool, error: String?, ...}.
## - The simulation is deterministic: same state + same commands = same result.
## - The state is a plain JSON-serialisable Dictionary (save_game / load_game).

signal year_advanced(snapshot: Dictionary)
signal event_raised(event: Dictionary)
signal state_changed()
signal week_sampled(sample: Dictionary)

const Registry := preload("res://core/registry.gd")
const State := preload("res://core/state.gd")
const Policies := preload("res://core/systems/policy_system.gd")
const Industry := preload("res://core/systems/industry_system.gd")
const Economy := preload("res://core/systems/economy_system.gd")
const Society := preload("res://core/systems/society_system.gd")
const Politics := preload("res://core/systems/politics_system.gd")
const Trade := preload("res://core/systems/trade_system.gd")
const Stock := preload("res://core/systems/stock_system.gd")
const Politburo := preload("res://core/politburo.gd")
const MapModes := preload("res://core/map_modes.gd")
const ColdWar := preload("res://core/systems/coldwar_system.gd")

const LAST_YEAR := 1989
const LEVER_RANGES := {"c": [0.5, 0.9], "h": [0.0, 0.25], "X": [-5.0, 8.0], "q": [0.0, 1.0], "m": [0.0, 1.0], "j": [0.0, 0.15], "r_mach": [0.0, 1.0]}

var reg                       # Registry (static data)
var state: Dictionary = {}    # everything that changes
var module_objs: Array = []   # structural module instances, in data order
var _silent := false          # true while projecting (no signals)
var calibration_mode := false # true: Cold War / Eastern bloc switched off (reproduces the spreadsheet)

## Values sampled every game week (interpolated between last year-end and the projection).
## Annual rates are shown as this year's estimate; levels move gradually from last year's value.
const RATE_KEYS := ["g", "Bal", "Rev", "Exp", "O", "W", "Sub"]
const WEEKLY_KEYS := ["NI", "GO", "g", "C", "I", "MG", "LS", "Z", "Loy", "LL", "E", "Pop", "O", "W", "WF",
	"Bal", "Rev", "Exp", "KU", "Sub", "D", "DQ", "Ex", "PB", "MB", "PE", "tension", "intervention", "border_level"]


func _init(data_dir: String = "res://data", options: Dictionary = {}) -> void:
	calibration_mode = bool(options.get("calibration_mode", false))
	reg = Registry.new(data_dir)
	for m in reg.modules:
		module_objs.append(load("res://core/modules/%s.gd" % m["script"]).new())
	new_game()


func new_game() -> void:
	state = State.create(reg)
	state_changed.emit()


# ======================= yearly tick =======================

## Simulates one year. Order matters – see docs/ARCHITECTURE.md.
func advance_year() -> Dictionary:
	if state["year"] >= LAST_YEAR:
		return {}
	state["year"] = int(state["year"]) + 1
	var t := {
		"year": state["year"], "prev": state["macro"].duplicate(), "new": {}, "events": [],
		"flows": {"retained": 0.0, "firm_budget": 0.0, "goods_to_west": 0.0, "hard_currency": 0.0, "knowhow": 0.0, "absorbed": 0.0},
	}
	t["buffs"] = Policies.update(state, reg, t["year"])        # 1. reforms build up
	for mo in module_objs: mo.apply_buffs(state, reg, t)       # 2. structural decisions
	if not calibration_mode: ColdWar.apply_buffs(state, reg, t) #    Cold War, military, Eastern bloc
	Industry.begin_year(state, reg, t)                         # 3. finished projects take effect
	Trade.begin_year(state, t)                                 # 4. imported goods reach the shops
	Economy.production(state, reg, t)                          # 5. factories produce
	for mo in module_objs: mo.flows(state, reg, t)             # 6. module money/goods flows
	Economy.allocation(state, reg, t)                          # 7. resources, investment, budget, debt
	Society.update(state, reg, t)                              # 8. people
	Politics.update(state, reg, t)                             # 9. power
	if not calibration_mode: ColdWar.end_year(state, reg, t)   #    tension, bloc, Soviet intervention
	Trade.end_year(state)                                      # 10. markets reset
	state["macro"] = t["new"]
	var snap: Dictionary = state["macro"].duplicate(true)
	snap["year"] = state["year"]
	snap["buffs"] = t["buffs"]
	snap["private_share"] = state["modules"]["private_share"]
	snap["environment"] = state["modules"]["environment"]
	snap["funds"] = state["modules"]["funds"]
	state["history"].append(snap)
	for e in t["events"]:
		e["year"] = state["year"]
		state["events"].append(e)
		if not _silent: event_raised.emit(e)
	if not _silent:
		year_advanced.emit(snap)
		state_changed.emit()
	return snap


## Simulates the current year on a copy of the state and returns its year-end snapshot
## without changing anything. Used for weekly estimates.
func project_year() -> Dictionary:
	if state["year"] >= LAST_YEAR:
		return {}
	var weekly = state.get("weekly", [])
	state.erase("weekly")
	var backup: Dictionary = state.duplicate(true)
	_silent = true
	var snap := advance_year()
	_silent = false
	state = backup
	state["weekly"] = weekly
	return snap


## Records a weekly sample: last year-end values moved toward this year's projection by `progress` (0..1).
func sample_week(progress: float) -> Dictionary:
	if not state.has("weekly"):
		state["weekly"] = []
	var last: Dictionary = state["macro"]
	var proj := project_year()
	var sample := {"t": float(state["year"]) + 1.0 + progress}
	for k in WEEKLY_KEYS:
		var a: float = float(last.get(k, 0.0))
		if proj.is_empty(): sample[k] = a
		elif k in RATE_KEYS and (progress > 0.0 or state["history"].is_empty()): sample[k] = float(proj.get(k, a))
		else: sample[k] = a + (float(proj.get(k, a)) - a) * progress
	if proj.is_empty(): sample["t"] = float(state["year"]) + 1.0
	state["weekly"].append(sample)
	week_sampled.emit(sample)
	return sample


func weekly() -> Array:
	return state.get("weekly", [])


# ======================= commands =======================

## Executes one player command. See docs/ARCHITECTURE.md for the full list.
func execute(cmd: Dictionary) -> Dictionary:
	var r: Dictionary
	match cmd.get("type", ""):
		"set_lever": r = _cmd_set_lever(cmd)
		"set_policy_level": r = _cmd_set_policy(cmd["key"], Policies.level_to_intensity(reg, int(cmd["level"])), true)
		"set_policy_intensity": r = _cmd_set_policy(cmd["key"], float(cmd["value"]), false)
		"set_module_level": r = _cmd_set_module(cmd["key"], int(cmd["level"]))
		"buy": r = Trade.buy(state, reg, cmd["market"], cmd["good"], float(cmd["amount"]))
		"sell": r = Trade.sell(state, reg, cmd["market"], cmd["good"], float(cmd["amount"]), cmd.get("source", "stock"))
		"release_raw": r = Trade.release_raw(state, float(cmd["amount"]))
		"upgrade_factory": r = Industry.start_factory_upgrade(state, reg, cmd["factory"], cmd["upgrade"], cmd.get("origin", "best"))
		"region_project": r = Industry.start_region_project(state, reg, cmd["region"], cmd["project"])
		"set_defence": r = ColdWar.set_level(state, "defence", int(cmd["level"]))
		"set_border": r = ColdWar.set_level(state, "border", int(cmd["level"]))
		"bloc_action": r = ColdWar.bloc_action(state, reg, cmd["country"], cmd["action"])
		_: r = {"ok": false, "error": "Unknown command " + str(cmd.get("type"))}
	if r["ok"]:
		state_changed.emit()
	return r


func _cmd_set_lever(cmd: Dictionary) -> Dictionary:
	var k: String = cmd["key"]
	if not LEVER_RANGES.has(k): return {"ok": false, "error": "Unknown lever " + k}
	state["levers"][k] = clampf(float(cmd["value"]), LEVER_RANGES[k][0], LEVER_RANGES[k][1])
	return {"ok": true}


func _cmd_set_policy(key: String, value: float, check_politburo: bool) -> Dictionary:
	var pol: Dictionary = reg.policy(key)
	if pol.is_empty(): return {"ok": false, "error": "Unknown policy " + key}
	if check_politburo:
		var from := policy_level(key)
		var to := Policies.level_of(reg, value)
		if not Politburo.passes(state, reg, pol["kind"], maxi(from, 0), to):
			return {"ok": false, "error": "Politbüro rejects the change", "support": Politburo.support(state, reg, pol["kind"], maxi(from, 0), to)}
	state["policies"]["intensity"][key] = clampf(value, 0.0, 1.0)
	return {"ok": true}


func _cmd_set_module(key: String, level: int) -> Dictionary:
	var m: Dictionary = reg.module(key)
	if m.is_empty(): return {"ok": false, "error": "Unknown module " + key}
	var from: int = state["modules"]["level"][key]
	if not Politburo.passes(state, reg, m["kind"], from, level):
		return {"ok": false, "error": "Politbüro rejects the change", "support": Politburo.support(state, reg, m["kind"], from, level)}
	state["modules"]["level"][key] = clampi(level, 0, 3)
	return {"ok": true}


# ======================= queries =======================

func year() -> int: return state["year"]
func macro() -> Dictionary: return state["macro"]
func history() -> Array: return state["history"]
func is_failed() -> bool: return state["macro"]["status"] in Politics.FAIL_STATES

func policy_level(key: String) -> int:
	return Policies.level_of(reg, float(state["policies"]["intensity"][key]))

func module_level(key: String) -> int:
	return state["modules"]["level"][key]

## Expected Politbüro vote for changing a policy/module to `level`.
func politburo_support(key: String, level: int, is_module: bool) -> Dictionary:
	var d: Dictionary = reg.module(key) if is_module else reg.policy(key)
	var from: int = module_level(key) if is_module else maxi(policy_level(key), 0)
	return Politburo.support(state, reg, d["kind"], from, level)

func map_modes() -> Array: return MapModes.list_modes(reg)
func map_mode(mode_id: String) -> Dictionary: return MapModes.evaluate(state, reg, mode_id)
func factory_markers() -> Array: return MapModes.factory_markers(state, reg)
func deposit_markers() -> Array: return MapModes.deposit_markers(state, reg)
func region_metrics() -> Dictionary: return Industry.region_metrics(state, reg)
func market_view(market_id: String) -> Dictionary: return Trade.market_view(state, reg, market_id)
func quote(market_id: String, good: String, amount: float, side: String) -> Dictionary:
	return Trade.quote(state, reg, market_id, good, amount, side)
func upgrade_cost(factory_id: String, upgrade_id: String) -> Dictionary:
	return Industry.upgrade_cost(state, reg, factory_id, upgrade_id)
func stock() -> Dictionary: return state["stock"]
func coldwar_view() -> Dictionary: return ColdWar.view(state, reg)
func kombinate() -> Array: return Industry.kombinate_view(state, reg)
func productivity_by_good() -> Dictionary: return Industry.productivity_by_good(state, reg)

## Last year's balance per resource plus deposits with remaining reserves.
func resource_view() -> Dictionary:
	var deps := []
	for d in reg.deposits:
		var left: float = state["resources"]["deposits"][d["id"]]
		var last: Dictionary = state["resources"]["last"].get(d["resource"], {})
		var years := -1.0
		var used := 0.0
		for fd in reg.factories:
			if fd["deposit"] == d["id"]:
				for res in fd["extracts"]:
					used += float(state["factories"][fd["id"]]["output"]) * float(fd["extracts"][res])
		if used > 0.0:
			years = left / minf(used, float(d["capacity"]))
		deps.append({"id": d["id"], "name": d["name"], "resource": d["resource"], "bezirk": d["bezirk"],
			"bezirk_name": reg.bezirk(d["bezirk"])["name"], "coords": reg.bezirk(d["bezirk"])["centroid"],
			"reserves": left, "capacity": d["capacity"], "years_left": years})
	var res := []
	for r in reg.resources:
		res.append({"id": r["id"], "name": r["name"], "unit": r["unit"], "stock": state["stock"][r["id"]],
			"balance": state["resources"]["last"].get(r["id"], {})})
	return {"resources": res, "deposits": deps, "extra_cost_xtr": state["resources"]["extra_cost_xtr"]}
func machines_total() -> float: return Stock.machines_total(state)

## Factories with their current values, grouped by region (for industry panels).
func factories_by_region() -> Dictionary:
	var out := {}
	for r in reg.regions:
		out[r["id"]] = []
	for fd in reg.factories:
		var f: Dictionary = state["factories"][fd["id"]]
		var busy := []
		for pr in state["projects"]:
			if pr["target"] == fd["id"]:
				busy.append({"type": pr["type"], "done_year": pr["done_year"]})
		out[fd["region"]].append({"id": fd["id"], "name": fd["name"], "good": fd["good"], "kombinat": fd["kombinat"],
			"bezirk": fd["bezirk"], "output": f["actual"], "capacity": f["output"], "tech": f["tech"],
			"workers": Industry.workers(state, reg, fd["id"]), "productivity": Industry.productivity(state, reg, fd["id"]),
			"upgradable": fd["upgradable"], "projects": busy})
	return out


# ======================= save / load =======================

func save_game() -> String:
	return State.to_json(state)

func load_game(text: String) -> void:
	state = State.from_json(text)
	state_changed.emit()
