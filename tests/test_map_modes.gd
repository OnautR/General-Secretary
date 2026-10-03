extends SceneTree
## Every map mode colours every region and every Bezirk; values react to the game,
## including the construction, wear and Western machinery modes.
## Run:  godot --headless --path . -s tests/test_map_modes.gd

const Game := preload("res://core/game.gd")
var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1

func _init() -> void:
	var g = Game.new()
	g.advance_year()
	var ids := []
	for mode in g.map_modes():
		ids.append(mode["id"])
		var res: Dictionary = g.map_mode(mode["id"])
		var ok: bool = res["regions"].size() == g.reg.regions.size() and res["bezirke"].size() == g.reg.bezirke.size()
		for part in ["regions", "bezirke"]:
			for id in res[part]:
				var v: Dictionary = res[part][id]
				ok = ok and v["color"] is Color and v["t"] >= 0.0 and v["t"] <= 1.0
		check(ok, "%s: %d regions, %d Bezirke, legend %s" % [mode["id"], res["regions"].size(), res["bezirke"].size(), str(res["legend"].keys())])
	check("construction" in ids and "wear" in ids and "western" in ids, "construction, wear and Western machinery modes (%d modes)" % ids.size())
	# logistics shows a Bezirk project
	var ref = Game.new(); ref.advance_year()
	g.execute({"type": "build", "project": "infrastructure", "bezirk": "COT"})
	g.advance_year(); g.advance_year(); ref.advance_year(); ref.advance_year()
	check(g.map_mode("logistics")["bezirke"]["COT"]["value"] > ref.map_mode("logistics")["bezirke"]["COT"]["value"], "logistics map mode shows the rail & road project")
	# construction under way
	var c = Game.new()
	c.execute({"type": "build", "project": "housing", "bezirk": "DRE"})
	var cm: Dictionary = c.map_mode("construction")["bezirke"]
	check(cm["DRE"]["value"] > 1.0 and cm["LEI"]["value"] == 0.0 and cm["DRE"]["t"] > cm["LEI"]["t"], "construction mode: %.1f bn M under way in Dresden" % cm["DRE"]["value"])
	# wear
	var w = Game.new()
	w.execute({"type": "build", "project": "overhaul", "factory": "LEUNA"})
	w.execute({"type": "build", "project": "overhaul", "factory": "BUNA"})
	var before: float = w.map_mode("wear")["bezirke"]["HAL"]["value"]
	w.advance_year()
	check(w.map_mode("wear")["bezirke"]["HAL"]["value"] < before - 3.0, "wear mode: Halle %.0f → %.0f %% after two overhauls" % [before, w.map_mode("wear")["bezirke"]["HAL"]["value"]])
	# Western machinery
	var m = Game.new()
	m.state["accounts"]["vm_reserves"] = 5.0
	m.execute({"type": "order_machinery", "package": "textile", "factory": "SAX_TEXTILE", "financing": "cash"})
	m.advance_year()
	var wm: Dictionary = m.map_mode("western")["bezirke"]
	check(int(wm["KMS"]["value"]) == 1 and int(wm["DRE"]["value"]) == 0, "Western machinery mode: 1 installation in Karl-Marx-Stadt")
	var works := 0
	for f in g.works(): if f["good"] != null: works += 1
	check(g.factory_markers().size() == works and g.deposit_markers().size() == g.reg.deposits.size(), "%d works and %d deposits with coordinates" % [works, g.reg.deposits.size()])
	check(g.map_mode("industry")["regions"]["LAU"]["value"] == "RAW", "Lusatia is a raw-material region")
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
