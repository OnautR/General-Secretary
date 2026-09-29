extends SceneTree
## The backend must reproduce the spreadsheet (all structural decisions off, no trade, no upgrades).
## Run:  godot --headless --path . -s tests/test_calibration.gd

const Game := preload("res://core/game.gd")
const Runner := preload("res://core/scenario_runner.gd")
const Registry := preload("res://core/registry.gd")
const KEYS := ["NI", "GO", "MG", "LS", "Z", "Loy", "D", "DQ", "PB", "MB", "VK", "Bal", "KU"]

func _init() -> void:
	var expected: Dictionary = Registry.load_json("res://tests/expected.json")
	var game = Game.new("res://data", {"calibration_mode": true})
	var failures := 0
	for name in game.reg.scenarios:
		game.new_game()
		var worst := 0.0
		for y in range(1971, 1981):
			Runner.apply_year(game, name, y)
			var r: Dictionary = game.advance_year()
			var e: Dictionary = expected[name][str(y)]
			for k in KEYS:
				var diff := absf(float(r[k]) - float(e[k])) / maxf(1.0, absf(float(e[k])))
				worst = maxf(worst, diff)
				if diff > 1e-6:
					failures += 1
					print("  MISMATCH %s %d %s: got %f expected %f" % [name, y, k, r[k], e[k]])
			if r["status"] != e["status"]:
				failures += 1
				print("  STATUS MISMATCH %s %d: %s vs %s" % [name, y, r["status"], e["status"]])
		print("%s NI 1980 = %.2f  %s  max rel. error %s" % [name.rpad(18), game.macro()["NI"], str(game.macro()["status"]).rpad(13), str(worst)])
	print("RESULT: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures > 0 else 0)
