extends SceneTree
## Save mid-game, load, continue: results must be identical.
## Run:  godot --headless --path . -s tests/test_save_load.gd

const Game := preload("res://core/game.gd")

func play(g, from: int, to: int) -> void:
	for y in range(from, to + 1):
		if y == 1972:
			g.execute({"type": "set_budget", "key": "construction", "value": 0.06})
			g.execute({"type": "set_budget", "key": "prices", "value": 1.0})
		if y == 1973:
			g.execute({"type": "build", "project": "modernise", "factory": "ROBOTRON"})
			g.execute({"type": "build", "project": "housing", "bezirk": "BER"})
			g.execute({"type": "build", "project": "new_works", "bezirk": "ROS", "kombinat": "FOOD"})
			g.execute({"type": "order_machinery", "package": "micro", "factory": "ROBOTRON", "financing": "credit"})
			g.execute({"type": "order_machinery", "package": "textile", "factory": "SAX_TEXTILE", "financing": "compensation"})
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
	for k in ["NI", "GO", "MG", "VG", "Z", "D", "PB", "VK", "KU", "Bal", "C"]:
		if absf(float(a.macro()[k]) - float(b.macro()[k])) > 1e-9:
			same = false
			print("  differs: %s %f vs %f" % [k, a.macro()[k], b.macro()[k]])
	if a.state["works_extra"].size() != b.state["works_extra"].size() or a.state["machinery"]["heat"] != b.state["machinery"]["heat"]:
		same = false
		print("  differs: works or machinery")
	# an older save without a law that was added later still loads and runs
	var old: Dictionary = JSON.parse_string(saved)
	old["policies"]["intensity"].erase("AUT"); old["policies"]["effective"].erase("AUT"); old["policies"]["log"].erase("AUT")
	old["modules"]["level"].erase("MIT")
	var c = Game.new()
	c.load_game(JSON.stringify(old))
	play(c, 1975, 1976)
	if c.year() != 1976 or c.module_level("MIT") != 0:
		same = false
		print("  differs: old save without AUT/MIT did not load")
	print("  save size %d bytes, NI 1980 %.3f vs %.3f, %d new works" % [saved.length(), a.macro()["NI"], b.macro()["NI"], a.state["works_extra"].size()])
	print("RESULT: %s" % ("PASS" if same else "FAIL"))
	quit(0 if same else 1)
