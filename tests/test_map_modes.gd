extends SceneTree
## Every map mode returns every region with a colour; values react to the game.
## Run:  godot --headless --path . -s tests/test_map_modes.gd

const Game := preload("res://core/game.gd")
var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1

func _init() -> void:
	var g = Game.new()
	g.advance_year()
	for mode in g.map_modes():
		var res: Dictionary = g.map_mode(mode["id"])
		var ok: bool = res["regions"].size() == g.reg.regions.size()
		for rid in res["regions"]:
			var v: Dictionary = res["regions"][rid]
			ok = ok and v["color"] is Color and v["t"] >= 0.0 and v["t"] <= 1.0
		check(ok, "%s: %d regions, legend %s" % [mode["id"], res["regions"].size(), str(res["legend"].keys())])
	var before: float = g.map_mode("logistics")["regions"]["CHE"]["value"]
	g.execute({"type": "region_project", "region": "CHE", "project": "infrastructure"})
	g.advance_year(); g.advance_year()
	var other: float = g.map_mode("logistics")["regions"]["SAX"]["value"]
	check(g.map_mode("logistics")["regions"]["CHE"]["value"] > other, "logistics map mode shows the regional project")
	var works := 0
	for f in g.reg.factories: if f["good"] != null: works += 1
	check(g.factory_markers().size() == works and g.deposit_markers().size() == 8, "%d works and 8 deposits with coordinates" % works)
	check(g.map_mode("industry")["regions"]["LAU"]["value"] == "RAW", "Lusatia is a raw-material region")
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
