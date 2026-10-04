extends RefCounted
## Event system: fires events from data/events.json by date or condition and
## applies the chosen option's effects. State in game.state["event_state"] (saved).
##   check(date) -> Array of events due (call weekly from the clock)
##   choose(event, option_index) applies the effects
##   effect_text(effects) -> short plain-language summary for buttons

const Registry := preload("res://core/registry.gd")
const NAMES := {"VK": "Negotiating power", "Z": "Satisfaction", "Loy": "Loyalty", "PB": "Politbüro", "MB": "Moscow", "E": "Expectations", "LS": "Logistics",
	"KU": "Purchasing-power overhang", "D": "Western debt", "c": "Consumption share", "RAW": "Raw materials", "CONS": "Consumer goods",
	"vm_reserves": "VM reserves", "rgw_balance": "RGW balance", "social": "Social spending", "housing": "Housing programme",
	"cons_imports": "Consumer imports (VM)", "science": "Science spending", "maintenance": "Maintenance"}
const BAD_IF_UP := ["E", "KU", "D"]

var game
var defs: Array = []


func _init(g) -> void:
	game = g
	defs = Registry.load_json("res://data/events.json")["events"]


func _st() -> Dictionary:
	if not game.state.has("event_state"):
		game.state["event_state"] = {"fired": {}, "log": []}
	return game.state["event_state"]


## Events due on `date` ({day, month, year}); marks them as fired.
func check(date: Dictionary) -> Array:
	var due := []
	var now: int = int(date["year"]) * 10000 + int(date["month"]) * 100 + int(date["day"])
	for e in defs:
		var fired: Dictionary = _st()["fired"]
		var tr: Dictionary = e["trigger"]
		if e["once"] and fired.has(e["id"]): continue
		if fired.has(e["id"]) and int(date["year"]) - int(fired[e["id"]]) < int(e.get("cooldown_years", 1)): continue
		var ok := true
		if tr.has("year"):
			ok = now >= int(tr["year"]) * 10000 + int(tr.get("month", 1)) * 100 + int(tr.get("day", 1))
		if ok and tr.has("condition"):
			if int(date["year"]) < int(tr.get("min_year", 0)): ok = false
			else:
				var c: Dictionary = tr["condition"]
				var v: float = _current(c["stat"])
				ok = v < float(c["value"]) if c["op"] == "<" else v > float(c["value"])
		if ok:
			fired[e["id"]] = int(date["year"])
			due.append(e)
	return due


## Latest weekly estimate if available, else last year-end value.
func _current(stat: String) -> float:
	var w: Array = game.weekly()
	if w.size() > 0 and w[-1].has(stat): return float(w[-1][stat])
	return float(game.macro().get(stat, 0.0))


func choose(e: Dictionary, idx: int) -> void:
	var fx: Dictionary = e["options"][idx]["effects"]
	var st: Dictionary = game.state
	for k in fx.get("macro", {}):
		st["macro"][k] = float(st["macro"].get(k, 0.0)) + float(fx["macro"][k])
	for k in fx.get("budget", {}):
		game.execute({"type": "set_budget", "key": k, "value": float(st["budget"][k]) + float(fx["budget"][k])})
	for k in fx.get("stock", {}):
		st["stock"][k] = maxf(0.0, float(st["stock"][k]) + float(fx["stock"][k]))
	for k in fx.get("accounts", {}):
		st["accounts"][k] = float(st["accounts"][k]) + float(fx["accounts"][k])
	for k in fx.get("module", {}):
		st["modules"]["level"][k] = int(fx["module"][k])
	for k in fx.get("policy", {}):
		game.execute({"type": "set_policy_level", "key": k, "level": int(fx["policy"][k])})
	for k in fx.get("rivalry", {}):
		game.execute({"type": "set_rivalry", "key": k, "level": int(fx["rivalry"][k])})
	for y in fx.get("olympics", {}):
		game.execute({"type": "olympic_attendance", "year": int(y), "attend": bool(fx["olympics"][y])})
	var cw: Dictionary = st.get("coldwar", {})
	if not cw.is_empty():
		if fx.get("coldwar", {}).has("tension"): cw["offset"] = float(cw["offset"]) + float(fx["coldwar"]["tension"]); cw["tension"] = float(cw["tension"]) + float(fx["coldwar"]["tension"])
		if fx.get("coldwar", {}).has("pressure"): cw["pressure"] = maxf(0.0, float(cw["pressure"]) + float(fx["coldwar"]["pressure"]))
		if fx.has("border"): cw["border"] = int(fx["border"])
		if fx.has("defence"): cw["defence"] = int(fx["defence"])
		for c in fx.get("bloc", {}):
			for k in fx["bloc"][c]:
				cw["bloc"][c][k] = clampf(float(cw["bloc"][c][k]) + float(fx["bloc"][c][k]), 0.0, 100.0)
	if fx.has("growth"):
		st["event_growth"] = float(st.get("event_growth", 0.0)) + float(fx["growth"])
	if st.has("laws"):
		for f in fx.get("faction_discontent", {}):
			if st["laws"]["factions"].has(f):
				st["laws"]["factions"][f]["discontent"] = clampf(float(st["laws"]["factions"][f]["discontent"]) + float(fx["faction_discontent"][f]), 0.0, 100.0)
	_st()["log"].append("%d: %s – %s" % [game.year() + 1, e["title"], e["options"][idx]["text"]])
	game.state_changed.emit()


static func effect_text(fx: Dictionary) -> String:
	var parts := []
	for group in ["macro", "budget", "stock", "accounts"]:
		for k in fx.get(group, {}):
			var v: float = fx[group][k]
			var good: bool = (v > 0.0) != (k in BAD_IF_UP)
			var shown := ("%+.1f %%" % (v * 100.0)) if group == "budget" and k != "cons_imports" else "%+.1f" % v
			parts.append("[color=#%s]%s %s[/color]" % ["2e7d32" if good else "c62828", NAMES.get(k, k), shown])
	for k in fx.get("module", {}):
		parts.append("%s → level %d" % [k, int(fx["module"][k])])
	for k in fx.get("coldwar", {}):
		var v: float = fx["coldwar"][k]
		parts.append("[color=#%s]%s %+.0f[/color]" % ["c62828" if v > 0 else "2e7d32", {"tension": "Cold War tension", "pressure": "Soviet pressure"}[k], v])
	for c in fx.get("bloc", {}):
		for k in fx["bloc"][c]:
			var v: float = fx["bloc"][c][k]
			parts.append("[color=#%s]%s %s %+.0f[/color]" % ["2e7d32" if v > 0 else "c62828", c, k, v])
	if fx.has("border"):
		parts.append("Border regime → level %d" % int(fx["border"]))
	for k in fx.get("rivalry", {}):
		parts.append("%s → level %d" % [{"sport": "Elite sport", "doping": "Doping", "chips": "Microelectronics"}.get(k, k), int(fx["rivalry"][k])])
	for y in fx.get("olympics", {}):
		parts.append("Olympic Games %s: %s" % [y, "the GDR takes part" if fx["olympics"][y] else "the GDR stays away"])
	if fx.has("growth"):
		parts.append("[color=#%s]Growth this year %+.1f pts[/color]" % ["2e7d32" if fx["growth"] > 0 else "c62828", float(fx["growth"]) * 100.0])
	for f in fx.get("faction_discontent", {}):
		parts.append("[color=#c62828]%s discontent +%.0f[/color]" % [f, fx["faction_discontent"][f]])
	if fx.has("bill"):
		parts.append("[color=#%s]Momentum for the bill %+.1f[/color]" % ["2e7d32" if float(fx["bill"]) > 0 else "c62828", float(fx["bill"])])
	if fx.has("climate"):
		parts.append("[color=#c62828]Climate of fear %+.0f[/color]" % float(fx["climate"]))
	if fx.has("chance"):
		var ch: Dictionary = fx["chance"]
		parts.append("[b]%.0f %%:[/b] %s · [b]otherwise:[/b] %s" % [float(ch["p"]) * 100.0, effect_text(ch["success"]), effect_text(ch["failure"])])
	return " · ".join(parts)
