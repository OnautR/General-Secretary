extends SceneTree
## Each structural decision at levels 1–3 against scenario T2: prints the change in 1980.
## Run:  godot --headless --path . -s tests/test_modules.gd

const Game := preload("res://core/game.gd")
const Runner := preload("res://core/scenario_runner.gd")
const SHOW := ["NI", "MG", "Z", "Loy", "D", "Bal", "KU", "PB", "MB", "VK"]

func run(game, mod: String, level: int) -> Dictionary:
	game.new_game()
	if mod != "":
		game.execute({"type": "set_module_level", "key": mod, "level": level})
	var fail := "OK"
	for y in range(1971, 1981):
		Runner.apply_year(game, "T2_Competent", y)
		var r: Dictionary = game.advance_year()
		if game.is_failed() and fail == "OK":
			fail = "%s %d" % [r["status"], y]
	var out: Dictionary = game.macro().duplicate()
	out["fail"] = fail
	return out

func _init() -> void:
	var game = Game.new()
	var base := run(game, "", 0)
	var bad := 0
	for m in game.reg.modules:
		for lvl in [1, 2, 3]:
			var r := run(game, m["key"], lvl)
			var parts := []
			for k in SHOW:
				var d := float(r[k]) - float(base[k])
				if is_nan(d): bad += 1
				if absf(d) > 0.05: parts.append("%s %+.1f" % [k, d])
			print("%s L%d  %s  [%s]" % [m["key"], lvl, "  ".join(parts), r["fail"]])
	print("RESULT: %s" % ("PASS" if bad == 0 else "FAIL"))
	quit(0 if bad == 0 else 1)
