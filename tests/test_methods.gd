extends SceneTree
## Production methods (machine generations) per Kombinat: start method, locked research method, domestic
## retooling as construction projects, Western machines through packages, automatic machine upkeep from
## domestic production (and the stockpile), ageing without it, the menu's view, save/load.
## Run:  godot --headless --path . -s tests/test_methods.gd

const Game := preload("res://core/game.gd")
const Industry := preload("res://core/systems/industry_system.gd")
var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1

func _initialize() -> void:
	# --- start: every Kombinat and works on the domestic standard machines ---
	var g = Game.new()
	var ov: Array = g.methods_overview()
	var all_std := true
	for k in ov: all_std = all_std and k["method"] == "standard" and k["on"] == k["works"]
	check(ov.size() > 10 and all_std, "%d Kombinate, all on domestic standard machines" % ov.size())
	var v: Dictionary = g.method_view("CARS")
	var by := {}
	for m in v["methods"]: by[m["id"]] = m
	check(by["standard"]["current"] and not by["standard"]["available"], "standard is the current method")
	check(by["west"]["available"] and by["west"]["currency"] == "VM" and by["west"]["cost"] > 0.0 and by["west"]["gain"] > 0.0,
		"Western machines: %.2f bn VM, +%.2f bn M a year" % [by["west"]["cost"], by["west"]["gain"]])
	check(not by["modern"]["available"] and by["modern"]["locked"] != "", "modern domestic machines need research")
	check(by["modern"]["level"] > by["west"]["level"] and by["west"]["level"] > by["standard"]["level"] and by["standard"]["level"] > by["old"]["level"],
		"ladder: old %.0f < standard %.0f < Western %.0f < modern domestic %.0f" % [by["old"]["level"], by["standard"]["level"], by["west"]["level"], by["modern"]["level"]])
	check(not g.execute({"type": "set_method", "kombinat": "CARS", "method": "modern"})["ok"], "a locked method cannot be chosen")
	g.state["research"] = {"domestic_machines_3": true}
	check(g.method_view("CARS")["methods"][3]["available"], "research unlocks it")
	g.state["research"] = {}

	# --- domestic retooling: one project per works, paid from the fund, not a Bezirk project ---
	var r: Dictionary = g.execute({"type": "set_method", "kombinat": "CARS", "method": "old"})
	var retools := []
	for pr in g.state["projects"]: if pr["type"] == "retool": retools.append(pr)
	check(r["ok"] and retools.size() == r["works"] and r["works"] >= 1 and g.state["methods"]["CARS"] == "old", "retooling CARS: %d projects" % retools.size())
	var bz: String = retools[0]["bezirk"]
	check(g.bezirk_options(bz)["active"].is_empty(), "retooling does not take up the Bezirk's project slots")
	check(not g.execute({"type": "set_method", "kombinat": "CARS", "method": "west"})["ok"], "no second switch while retooling")
	for i in 2: g.advance_year()
	var fid: String = retools[0]["target"]
	check(g.state["factories"][fid]["method"] == "old" and absf(g.state["factories"][fid]["tech"] - Industry.method_level(g.reg, "old", "CARS")) < 3.0,
		"after retooling: %s on old machines, technology %.0f" % [fid, g.state["factories"][fid]["tech"]])

	# --- Western machines: packages for every works, delivered, spare parts every year ---
	var w = Game.new()
	var rw: Dictionary = w.execute({"type": "set_method", "kombinat": "TEXTILES", "method": "west", "financing": "credit"})
	check(rw["ok"] and w.machinery_view()["orders"].size() == rw["works"], "TEXTILES: %d Western packages ordered (%.2f bn VM)" % [rw["works"], rw["cost"]])
	var s1: Dictionary = w.advance_year()
	var on_west := 0
	for o in w.method_view("TEXTILES")["works"]: if o["method"] == "west": on_west += 1
	check(on_west == rw["works"], "delivered: all works on Western machines")
	var s2: Dictionary = w.advance_year()
	check(float(s2["vm_out"]["spare_parts"]) > 0.0, "spare parts in hard currency: %.3f bn VM a year" % s2["vm_out"]["spare_parts"])
	check(float(s1["machines"]["upkeep_need"]) > float(s2["machines"]["upkeep_need"]) * 0.97, "upkeep in domestic machines")

	# --- upkeep: automatic from domestic machines; short → technology ages; the stockpile fills gaps ---
	var short = Game.new(); var full = Game.new()
	for fd in short.works(): if fd["good"] == "MACH": short.state["factories"][fd["id"]]["output"] = 0.01      # machine-building idle
	for org in short.state["stock"]["MACH"]: short.state["stock"]["MACH"][org] = 0.0
	var ss: Dictionary = short.advance_year(); full.advance_year()
	check(ss["machines"]["coverage"] < 0.1 and short.macro()["MG"] < full.macro()["MG"] - 2.0,
		"no machines for upkeep: technology ages (MG %.1f vs %.1f)" % [short.macro()["MG"], full.macro()["MG"]])
	var stk = Game.new()
	for fd in stk.works(): if fd["good"] == "MACH": stk.state["factories"][fd["id"]]["output"] = 0.01
	stk.state["stock"]["MACH"]["EAST"] = 10.0
	var sk: Dictionary = stk.advance_year()
	check(sk["machines"]["from_stock"] > 1.0 and sk["machines"]["coverage"] > 0.99 and stk.state["stock"]["MACH"]["EAST"] < 10.0,
		"stockpiled machines fill the gap (%.1f bn M)" % sk["machines"]["from_stock"])

	# --- save / load keeps methods; old saves get the start method ---
	var a = Game.new(); a.execute({"type": "set_method", "kombinat": "CARS", "method": "old"}); a.advance_year()
	var b = Game.new(); b.load_game(a.save_game())
	a.advance_year(); b.advance_year()
	check(absf(a.macro()["NI"] - b.macro()["NI"]) < 1e-9 and b.state["methods"]["CARS"] == "old", "save/load keeps the methods")
	var old: Dictionary = JSON.parse_string(a.save_game())
	old.erase("methods")
	for id in old["factories"]: old["factories"][id].erase("method")
	var c = Game.new(); c.load_game(JSON.stringify(old))
	check(c.state["methods"]["CARS"] == "standard" and c.state["factories"]["ZEISS"]["method"] == "standard", "an old save starts on standard machines")
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
