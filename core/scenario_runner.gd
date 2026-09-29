extends RefCounted
## Replays a lever/policy scenario from data/scenarios.json (used by tests and the test bench).


## Sets the scenario's levers and policy intensities for `year`.
static func apply_year(game, name: String, year: int) -> void:
	var lev: Dictionary = game.reg.scenarios[name][str(year)]
	for k in ["c", "h", "X", "q", "m", "j"]:
		if lev.has(k):
			game.execute({"type": "set_lever", "key": k, "value": lev[k]})
	for pol in game.reg.policies:
		game.execute({"type": "set_policy_intensity", "key": pol["key"], "value": float(lev.get(pol["key"], 0.0))})


## Plays years first..last with the scenario. Returns the snapshots.
static func run(game, name: String, first: int = 1971, last: int = 1980) -> Array:
	var out := []
	for y in range(first, last + 1):
		apply_year(game, name, y)
		out.append(game.advance_year())
	return out
