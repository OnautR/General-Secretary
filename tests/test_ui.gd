extends SceneTree
## Smoke test: loads the test bench, uses every tab, plays until 1980.
## Run:  godot --headless --path . -s tests/test_ui.gd

func _initialize() -> void:
	var tb = load("res://ui/test_bench.tscn").instantiate()
	root.add_child(tb)
	await process_frame
	var p: Dictionary = tb.panels
	p["Economy"]._nudge(0, 1)
	p["Policies"]._set_level("AUT", 2, false)
	p["Policies"]._set_level("GEST", 1, true)
	p["Trade"]._trade("buy", "WEST", "RAW", "stock")
	p["Industry"]._upgrade("ZEISS", "modernise")
	p["Industry"]._region_project("LAU", "infrastructure")
	p["Map"].mode_pick.select(8); p["Map"].refresh()
	p["Resources"].refresh()
	var levy_ok: bool = is_equal_approx(float(tb.game.state["budget"]["levy"]), 0.85)
	var built: bool = tb.game.state["projects"].size() == 2
	tb.advance(); tb.advance()
	var ok1: bool = levy_ok and built and tb.game.year() == 1972 and tb.game.state["factories"]["ZEISS"]["tech"] > 100.0
	for i in 8: tb.advance()
	await process_frame
	var ok2: bool = tb.game.year() == 1980
	print("UI test: year %d, NI %.2f, status %s, levy set %s, projects started %s, Zeiss modernised %s" % [tb.game.year(), tb.game.macro()["NI"], tb.game.macro()["status"], str(levy_ok), str(built), str(ok1)])
	print("RESULT: %s" % ("PASS" if ok1 and ok2 else "FAIL"))
	quit(0 if ok1 and ok2 else 1)
