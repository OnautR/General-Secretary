extends RefCounted
## The game backend. The ONLY entry point for UI, tests and later AI/scripting.
##
##   var game = Game.new()               # loads res://data
##   game.execute({"type": "set_budget", "key": "housing", "value": 0.09})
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
const Budget := preload("res://core/systems/budget_system.gd")
const Construction := preload("res://core/systems/construction_system.gd")
const Machinery := preload("res://core/systems/machinery_system.gd")
const Resources := preload("res://core/systems/resource_system.gd")
const Principles := preload("res://core/systems/principle_system.gd")
const Race := preload("res://core/systems/race_system.gd")
const Plan := preload("res://core/systems/plan_system.gd")

const LAST_YEAR := 1989

var reg                       # Registry (static data)
var state: Dictionary = {}    # everything that changes
var module_objs: Array = []   # structural module instances, in data order
var _silent := false          # true while projecting (no signals)
var calibration_mode := false # true: Cold War / Eastern bloc layer switched off (tests)

## Values sampled every game week (interpolated between last year-end and the projection).
## Annual rates are shown as this year's estimate; levels move gradually from last year's value.
const RATE_KEYS := ["g", "Bal", "Rev", "Exp", "O", "W", "Sub"]
const RATE_KEYS_EXTRA := ["vm_balance", "construction_spent", "iq"]
const WEEKLY_KEYS := ["NI", "GO", "g", "C", "I", "MG", "VG", "LS", "Z", "Loy", "LL", "E", "Pop", "O", "W", "WF",
	"Bal", "Rev", "Exp", "KU", "Sub", "D", "DQ", "Ex", "PB", "MB", "PE", "tension", "intervention", "border_level",
	"vm_balance", "vm_reserves", "construction_spent", "iq", "internal_debt"]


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
	Budget.apply_buffs(state, reg, t)                          #    social spending, science, prices
	Principles.apply_buffs(state, reg, t)                      #    core laws
	if not calibration_mode: Race.apply_buffs(state, reg, t)   #    prestige of the race with the West
	Construction.apply_buffs(state, reg, t)                    #    Bezirk projects: mood, supply
	Machinery.apply_buffs(state, reg, t)                       #    COCOM exposure
	Industry.begin_year(state, reg, t)                         # 3. Bezirk / region bonuses decay
	Trade.begin_year(state, t)                                 # 4. imported goods reach the shops
	Economy.production(state, reg, t)                          # 5. factories produce
	for mo in module_objs: mo.flows(state, reg, t)             # 6. module money/goods flows
	Economy.allocation(state, reg, t)                          # 7. machinery, construction, budget, Valuta, consumption
	Society.update(state, reg, t)                              # 8. people
	Politics.update(state, reg, t)                             # 9. power
	if not calibration_mode: ColdWar.end_year(state, reg, t)   #    tension, bloc, Soviet intervention
	Principles.end_year(state, reg, t)                         #    core-law phase-in, German unification
	Race.end_year(state, reg, t)                               #    race with the West: Games, values, prestige, trophies
	Plan.end_year(state, reg, t)                               #    five-year plan: progress, promises judged at its end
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
		elif (k in RATE_KEYS or k in RATE_KEYS_EXTRA) and (progress > 0.0 or state["history"].is_empty()): sample[k] = float(proj.get(k, a))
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
		"set_budget": r = Budget.set_value(state, reg, cmd["key"], float(cmd["value"]))
		"set_policy_level": r = _cmd_set_policy(cmd["key"], Policies.level_to_intensity(reg, int(cmd["level"])), true)
		"set_policy_intensity": r = _cmd_set_policy(cmd["key"], float(cmd["value"]), false)
		"set_module_level": r = _cmd_set_module(cmd["key"], int(cmd["level"]))
		"buy": r = Trade.buy(state, reg, cmd["market"], cmd["good"], float(cmd["amount"]))
		"sell": r = Trade.sell(state, reg, cmd["market"], cmd["good"], float(cmd["amount"]), cmd.get("source", "stock"))
		"release_raw": r = Trade.release_raw(state, float(cmd["amount"]))
		"build": r = Construction.start(state, reg, cmd)
		"cancel_project": r = Construction.cancel(state, int(cmd["id"]))
		"prioritise_project": r = Construction.prioritise(state, int(cmd["id"]))
		"order_machinery": r = Machinery.order(state, reg, cmd["package"], cmd["factory"], cmd.get("financing", "credit"))
		"set_defence": r = ColdWar.set_level(state, "defence", int(cmd["level"]))
		"set_border": r = ColdWar.set_level(state, "border", int(cmd["level"]))
		"bloc_action": r = ColdWar.bloc_action(state, reg, cmd["country"], cmd["action"])
		"set_principle": r = Principles.set_option(state, reg, cmd["category"], cmd["option"])
		"proclaim_plan": r = Plan.proclaim(state, reg, cmd["targets"])
		_: r = {"ok": false, "error": "Unknown command " + str(cmd.get("type"))}
	if r["ok"]:
		state_changed.emit()
	return r


func _cmd_set_policy(key: String, value: float, check_politburo: bool) -> Dictionary:
	var pol: Dictionary = reg.policy(key)
	if pol.is_empty(): return {"ok": false, "error": "Unknown policy " + key}
	if Policies.level_of(reg, value) > Principles.cap(state, reg, key):
		return {"ok": false, "error": "Not allowed under the core laws in force (max. level %d)" % Principles.cap(state, reg, key)}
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
	if level > Principles.cap(state, reg, key):
		return {"ok": false, "error": "Not allowed under the core laws in force (max. level %d)" % Principles.cap(state, reg, key)}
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

## Cost of a works action (expand / modernise / overhaul / install): {cost, machines, years}.
func works_cost(factory_id: String, action_id: String) -> Dictionary:
	return Construction.works_cost(state, reg, factory_id, action_id)
## Build menu of a Bezirk: Bezirk projects, works actions, new works, projects under way.
func bezirk_options(bezirk_id: String) -> Dictionary: return Construction.bezirk_options(state, reg, bezirk_id)
## Build menu: every building (grouped works / bezirk / upgrade), where it can go, and why not.
func build_catalogue() -> Dictionary: return Construction.catalogue(state, reg)
func build_sites(project: String, kombinat: String = "") -> Array: return Construction.sites(state, reg, project, kombinat)
func build_targets(action: String, origin: String = "best") -> Array: return Construction.works_targets(state, reg, action, origin)
func build_blocker(cmd: Dictionary) -> String: return Construction.blocker(state, reg, cmd)
func bezirk_metrics() -> Dictionary: return Industry.bezirk_metrics(state, reg)
func construction_view() -> Array: return Construction.view(state, reg)
func project_progress(pr: Dictionary) -> float: return Construction.progress(state, pr)
func machinery_view() -> Dictionary: return Machinery.view(state, reg)
func machinery_options(factory_id: String) -> Array: return Machinery.options_for_works(state, reg, factory_id)
func machinery_quote(package_id: String, factory_id: String, financing: String) -> Dictionary:
	return Machinery.quote(state, reg, package_id, factory_id, financing)
func work_def(id: String) -> Dictionary: return Industry.work_def(state, reg, id)
func works() -> Array: return Industry.works(state, reg)

## State budget and Valuta account with this year's estimate (projects the running year).
func budget_view() -> Dictionary:
	return Budget.view(state, reg, project_year())
func stock() -> Dictionary: return state["stock"]
func coldwar_view() -> Dictionary: return ColdWar.view(state, reg)
func principle_view() -> Dictionary: return Principles.view(state, reg)
## The race with the West: categories with values, ranks and history, overall table, duel, Games, trophies.
func race_view() -> Dictionary: return Race.view(state, reg)
## Daily: Summer Games whose day has come are decided now (results for the popup).
func race_day(day_of_year: int) -> Array: return Race.check_games(state, reg, year() + 1, day_of_year)
## Games results and trophies since the last call (for popups and notifications).
func race_news() -> Array: return Race.take_news(state)
## Five-year plan: the running plan with progress, the draft before a congress, past plans and verdicts.
func plan_view() -> Dictionary: return Plan.view(state, reg)
## Daily: on the congress day an unproclaimed plan is adopted as drafted.
func plan_day(day_of_year: int) -> void: Plan.day(state, reg, year() + 1, day_of_year)
func plan_news() -> Array: return Plan.take_news(state)
## The plan path relative to 1970 national income at (fractional) year y, and this year's planned growth.
func plan_factor(y: float) -> float: return Plan.factor(state, reg, y)
func plan_growth() -> float: return Plan.growth(state, reg, year() + 1)
func principle_option(category: String) -> String: return Principles.current(state, category)
func law_cap(key: String) -> int: return Principles.cap(state, reg, key)
func law_available_under(key: String, option_id: String) -> bool: return Principles.available_under(reg, key, option_id)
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
		for fd in Industry.works(state, reg):
			if fd["deposit"] == d["id"]:
				for res in fd["extracts"]:
					used += float(state["factories"][fd["id"]]["output"]) * float(fd["extracts"][res])
		if used > 0.0:
			years = left / minf(used, Resources.deposit_capacity(state, d))
		deps.append({"id": d["id"], "name": d["name"], "resource": d["resource"], "bezirk": d["bezirk"],
			"bezirk_name": reg.bezirk(d["bezirk"])["name"], "coords": reg.bezirk(d["bezirk"])["centroid"],
			"reserves": left, "capacity": Resources.deposit_capacity(state, d), "years_left": years})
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
	for fd in Industry.works(state, reg):
		var f: Dictionary = state["factories"][fd["id"]]
		var busy := []
		for pr in state["projects"]:
			if pr["target"] == fd["id"]:
				busy.append({"type": pr["type"], "name": pr["name"], "progress": Construction.progress(state, pr)})
		out[fd["region"]].append({"id": fd["id"], "name": fd["name"], "good": fd["good"], "kombinat": fd["kombinat"],
			"bezirk": fd["bezirk"], "output": f["actual"], "capacity": f["output"], "tech": f["tech"],
			"workers": Industry.workers(state, reg, fd["id"]), "productivity": Industry.productivity(state, reg, fd["id"]), "wear": f["wear"],
			"western": f.get("western", []).size(),
			"upgradable": fd["upgradable"], "projects": busy})
	return out


# ======================= save / load =======================

func save_game() -> String:
	return State.to_json(state)

func load_game(text: String) -> void:
	state = State.from_json(text, reg)
	state_changed.emit()
