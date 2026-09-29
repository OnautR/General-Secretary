extends SceneTree
## Save mid-game, load, continue: results must be identical.
## Run:  godot --headless --path . -s tests/test_save_load.gd

const Game := preload("res://core/game.gd")
const Runner := preload("res://core/scenario_runner.gd")

func play(g, from: int, to: int) -> void:
	for y in range(from, to + 1):
		Runner.apply_year(g, "T1_Excellent", y)
		if y == 1973:
			g.execute({"type": "buy", "market": "WEST", "good": "MACH", "amount": 1.0})
			g.execute({"type": "upgrade_factory", "factory": "ROBOTRON", "upgrade": "modernise"})
			g.execute({"type": "buy", "market": "EAST", "good": "CONS", "amount": 0.5})
		g.advance_year()

func _init() -> void:
	var a = Game.new()
	a.execute({"type": "set_module_level", "key": "GEST", "level": 2})
	a.execute({"type": "set_module_level", "key": "MIT", "level": 1})
	play(a, 1971, 1974)
	var saved: String = a.save_game()
	var b = Game.new()
	b.load_game(saved)
	play(a, 1975, 1980)
	play(b, 1975, 1980)
	var same := true
	for k in ["NI", "GO", "MG", "Z", "D", "PB", "VK", "KU"]:
		if absf(float(a.macro()[k]) - float(b.macro()[k])) > 1e-9:
			same = false
			print("  differs: %s %f vs %f" % [k, a.macro()[k], b.macro()[k]])
	print("  save size %d bytes, NI 1980 %.3f vs %.3f" % [saved.length(), a.macro()["NI"], b.macro()["NI"]])
	print("RESULT: %s" % ("PASS" if same else "FAIL"))
	quit(0 if same else 1)
