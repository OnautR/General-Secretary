extends SceneTree
## Shows how the Politbüro would vote on a bill for one policy or module, at the start of the game.
## Usage (from the project folder):
##   godot --headless --path . -s .claude/skills/add-law/scripts/law_probe.gd -- KEY [--module] [--year 1975]
## KEY may be a core law (C_ECO, C_DEF, …): then one row per option instead of levels 1–3.
## Prints, for levels 1–3 and every framing: yes-votes of 21, whether it passes the Politbüro, and the
## Central Committee result for a split vote; then each faction leader's reasons at level 1 (plain framing).
## --year advances the default game to that year first (moods and backing change over time).

const Game := preload("res://core/game.gd")
const Politics := preload("res://core/politics.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty(): printerr("usage: -- KEY [--module] [--year N]"); quit(2); return
	var key: String = args[0]
	var is_module := "--module" in args
	var game = Game.new()
	var yi := args.find("--year")
	if yi >= 0:
		for y in range(game.year() + 1, int(args[yi + 1])): game.advance_year()
	var pol = Politics.new(game)
	var core: bool = pol.is_core(key)
	var d: Dictionary = game.reg.principle(key) if core else (game.reg.module(key) if is_module else game.reg.policy(key))
	if d.is_empty(): printerr("unknown law %s" % key); quit(2); return
	var levels := [1, 2, 3]
	if core:
		levels = []
		for i in d["options"].size(): if i != pol.level_of(key, false): levels.append(i)
		print("%s \"%s\" – in force: %s – year %d" % [key, d["name"], pol.level_name(key, false, pol.level_of(key, false)), game.year()])
	else:
		print("%s \"%s\" – kind: %s – year %d" % [key, d["name"], d["kind"], game.year()])
		var known := []
		for f in game.reg.politburo["factions"]:
			known.append(f["stance"].has(d["kind"]))
		if false in known: print("WARNING: kind \"%s\" is missing from some faction stances in data/politburo.json" % d["kind"])
	var gr: Dictionary = pol.opinion.grievances()
	var gl := []
	for gid in gr: gl.append("%s %.0f" % [gid, float(gr[gid]["value"])])
	print("Public opinion: %s · pressure ×%.2f (satisfaction %.0f)" % [", ".join(gl), pol.opinion.pressure(), float(game.macro()["Z"])])
	var framings: Array = pol.cfg["framings"]
	var header := "%-34s" % ("option" if core else "level")
	for fr in framings: header += "| %-22s" % fr["name"]
	print(header)
	for lvl in levels:
		var line := "%-34s" % (pol.level_name(key, false, lvl).left(33) if core else "  %d" % lvl)
		for fr in framings:
			var r: Dictionary = pol.draft(key, is_module, lvl, fr["id"])
			if not r["ok"]: line += "| %-22s" % r["error"].left(22); continue
			var b: Dictionary = r["bill"]
			var v: Dictionary = pol.votes(b)
			if fr["id"] == "none":
				var rc: Dictionary = pol.opinion.reception(b, pol)
				if absf(float(rc["value"])) > 0.01: print("  public reception of level/option %d: %+.2f %s" % [lvl, float(rc["value"]), str(rc["why"])])
			var yes: int = pol.tally(v)
			var cell := "%2d/21" % yes
			if yes * 2 > v.size():
				if yes == v.size(): cell += " unanimous"
				else:
					var zk_yes := 0
					var zk: Dictionary = pol.zk_votes(v)
					for f in zk: zk_yes += int(zk[f])
					cell += " ZK %d/%d%s" % [zk_yes, pol.zk_total(), "" if zk_yes * 2 > pol.zk_total() else " FAILS"]
			else: cell += " FAILS"
			line += "| %-22s" % cell
			pol.withdraw(b)
			pol.st()["bills"].erase(b)
		print(line)
	print("\nFaction leaders on \"%s\", plain framing (score > 0 = votes yes):" % pol.level_name(key, is_module, levels[0]))
	var b1: Dictionary = pol.draft(key, is_module, levels[0], "none")["bill"]
	for f in game.reg.politburo["factions"]:
		var lid: String = pol.faction_leader(f["id"])
		if lid == "": continue
		var parts := []
		for r in pol.reasons(lid, b1): parts.append("%s %+.1f" % [r[0], float(r[1])])
		print("  %-5s %-22s %+.2f  (%s)" % [f["id"], pol.member_name(lid), pol.score(lid, b1), "; ".join(parts)])
	quit()
