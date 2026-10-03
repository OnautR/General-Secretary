extends SceneTree
## Runs the game headless year by year and writes the key numbers as JSON.
## Usage (from the project folder):
##   godot --headless --path . -s .claude/skills/balance-check/scripts/simulate.gd -- \
##     --out run.json [--label name] [--until 1989] [--data /path/to/data] [--cmd '{"type": "set_policy_level", "key": "AUT", "level": 2}'] ...
## --data loads the JSON from another folder (a tuning copy of data/) instead of res://data.
## A --cmd may carry "year": N to be executed just before year N is simulated (default: at the start).
## set_policy_level / set_module_level bypass the Politbüro gate here (they are applied as intensity / level directly),
## so the run shows the economic effect, not whether the bill would pass.

const Game := preload("res://core/game.gd")
const Policies := preload("res://core/systems/policy_system.gd")
const KEYS := ["NI", "GO", "g", "C", "I", "Rev", "Exp", "Bal", "KU", "D", "DQ", "vm_reserves", "Z", "Loy", "E", "LL",
	"O", "Pop", "H", "LS", "VG", "MG", "PE", "PB", "MB", "VK", "tension", "unrest_threshold", "environment", "intervention", "unification", "status"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := "user://balance_run.json"
	var label := "run"
	var until := 1989
	var cmds := []
	var data_dir := "res://data"
	var i := 0
	while i < args.size():
		match args[i]:
			"--out": out = args[i + 1]; i += 1
			"--label": label = args[i + 1]; i += 1
			"--until": until = int(args[i + 1]); i += 1
			"--data": data_dir = args[i + 1]; i += 1
			"--cmd":
				var c = JSON.parse_string(args[i + 1])
				if not c is Dictionary: printerr("bad --cmd JSON: ", args[i + 1]); quit(2); return
				cmds.append(c); i += 1
		i += 1
	var g = Game.new(data_dir)
	var applied := []
	var years := []
	var first_fail := {}
	var first: int = g.year() + 1
	for y in range(first, until + 1):
		for c in cmds:
			if maxi(int(c.get("year", 0)), first) == y:
				applied.append({"year": y, "cmd": c, "result": _run(g, c)})
		var r: Dictionary = g.advance_year()
		if r.is_empty(): break                     # past the game's last year
		var row := {"year": y}
		for k in KEYS:
			var v = r.get(k, null)
			if typeof(v) == TYPE_FLOAT and (is_nan(v) or is_inf(v)): v = "NaN"
			row[k] = v
		row["shortages"] = _shortages(g)
		years.append(row)
		if first_fail.is_empty() and g.is_failed(): first_fail = {"year": y, "status": r["status"]}
	var data := {"label": label, "data": data_dir, "until": until, "commands": applied, "failed": first_fail, "years": years}
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, " "))
	f.close()
	print("saved %s (%d years, %s)" % [out, years.size(), "failed %s in %d" % [first_fail["status"], first_fail["year"]] if not first_fail.is_empty() else "no failure"])
	quit()


## Policies and modules are set directly so a run is not blocked by the Politbüro gate.
func _run(g, c: Dictionary) -> Dictionary:
	var cmd := c.duplicate(); cmd.erase("year")
	match cmd.get("type", ""):
		"set_policy_level":
			if g.reg.policy(cmd["key"]).is_empty(): return {"ok": false, "error": "Unknown policy " + str(cmd["key"])}
			g.state["policies"]["intensity"][cmd["key"]] = Policies.level_to_intensity(g.reg, int(cmd["level"])); return {"ok": true}
		"set_module_level":
			if g.reg.module(cmd["key"]).is_empty(): return {"ok": false, "error": "Unknown module " + str(cmd["key"])}
			g.state["modules"]["level"][cmd["key"]] = clampi(int(cmd["level"]), 0, 3); return {"ok": true}
	var r: Dictionary = g.execute(cmd)
	if not r["ok"]: printerr("command failed: ", JSON.stringify(c), " -> ", r.get("error", ""))
	return {"ok": r["ok"], "error": r.get("error", "")}


## Resources with a shortage last year: id -> amount short.
func _shortages(g) -> Dictionary:
	var out := {}
	for r in g.resource_view()["resources"]:
		var s := float(r["balance"].get("shortage", 0.0))
		if s > 0.001: out[r["id"]] = snappedf(s, 0.01)
	return out
