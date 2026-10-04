extends SceneTree
## Construction in the Bezirke: the fund pays projects in queue order, underfunded projects
## overrun, new works, housing estates, mining fields, installing stockpiled machines, limits.
## Run:  godot --headless --path . -s tests/test_construction.gd

const Game := preload("res://core/game.gd")
var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1

func _project(g, type_id: String, target: String) -> Dictionary:
	for pr in g.state["projects"]:
		if pr["type"] == type_id and pr["target"] == target: return pr
	return {}

func _initialize() -> void:
	# --- funding: a housing estate is paid cost/years a year and finishes on time ---
	var g = Game.new()
	var r: Dictionary = g.execute({"type": "build", "project": "housing", "bezirk": "DRE"})
	check(r["ok"] and r["project"]["cost"] == 1.5 and r["project"]["years"] == 2, "housing estate in Dresden: 1.5 bn M over 2 years")
	check(g.bezirk_options("DRE")["active"].size() == 1 and g.construction_view().size() == 1, "listed in the Bezirk menu and the construction view")
	var s1: Dictionary = g.advance_year()
	var pr := _project(g, "housing", "DRE")
	check(not pr.is_empty() and absf(float(pr["paid"]) - 0.75) < 1e-6 and float(pr["overrun"]) == 0.0, "first year: half paid, no overrun")
	check(absf(float(s1["construction_spent"]) - 0.75) < 1e-6, "construction spending booked (%.2f bn M)" % s1["construction_spent"])
	check(absf(float(s1["fund_unused"]) - (float(g.state["budget"]["construction"]) * float(s1["NI"]) - 0.75)) < 1e-6 and float(s1["exp_lines"]["construction"]) == float(s1["construction_spent"]),
		"only what the projects use is spent; %.2f bn M of the fund stay in the budget" % s1["fund_unused"])
	var s2: Dictionary = g.advance_year()
	check(_project(g, "housing", "DRE").is_empty(), "finished after two years")
	check(float(s2["flats_extra"]) > 0.0 and float(g.state["bezirke"]["DRE"]["flats"]) > 0.0, "%.0fk extra flats in Dresden" % s2["flats_extra"])
	check(float(g.state["bezirke"]["DRE"]["mood"]) > 0.0, "the Bezirk's mood rises")
	var done := false
	for e in g.state["events"]:
		done = done or (e["type"] == "project_done" and e.get("bezirk", "") == "DRE")
	check(done, "completion event")
	var bm: Dictionary = g.bezirk_metrics()
	check(bm["DRE"]["flats"] > 0.0 and bm["LEI"]["flats"] == 0.0, "Bezirk figures show Dresden's flats (%.0fk)" % bm["DRE"]["flats"])

	# --- overrun: no fund, the project waits and gets dearer ---
	var o = Game.new()
	o.execute({"type": "set_budget", "key": "construction", "value": 0.0})
	o.execute({"type": "build", "project": "infrastructure", "bezirk": "COT"})
	o.advance_year()
	var po := _project(o, "infrastructure", "COT")
	var cost1: float = po["cost"]
	check(float(po["paid"]) == 0.0 and float(po["overrun"]) > 0.0 and cost1 > float(o.reg.bezirk_project("infrastructure")["cost"]), "without money: nothing paid, cost %.2f (+%.2f overrun)" % [cost1, po["overrun"]])
	o.advance_year()
	check(float(po["cost"]) > cost1 and float(po["overrun"]) > 0.04, "overrun grows every year (cost %.2f)" % po["cost"])

	# --- queue order and prioritising: a small fund pays the first project only ---
	var q = Game.new()
	q.execute({"type": "set_budget", "key": "construction", "value": 0.005})
	q.execute({"type": "build", "project": "power", "bezirk": "LEI"})
	var rail: Dictionary = q.execute({"type": "build", "project": "infrastructure", "bezirk": "DRE"})["project"]
	q.advance_year()
	check(float(_project(q, "power", "LEI")["paid"]) > 0.0 and float(_project(q, "infrastructure", "DRE")["paid"]) == 0.0,
		"fund %.2f bn M pays the power station first, rail waits" % (0.005 * q.macro()["NI"]))
	check(float(_project(q, "infrastructure", "DRE")["overrun"]) > 0.0, "the waiting project overruns")
	var hint := false
	for p in q.construction_view(): hint = hint or float(p["overrun"]) > 0.005
	check(hint, "construction view flags it")
	check(q.execute({"type": "prioritise_project", "id": int(rail["id"])})["ok"] and int(q.state["projects"][0]["id"]) == int(rail["id"]), "rail moved to the front")
	q.advance_year()
	check(float(_project(q, "infrastructure", "DRE")["paid"]) > 0.0, "now rail is paid (%.2f bn M)" % _project(q, "infrastructure", "DRE")["paid"])
	var pid: int = int(_project(q, "power", "LEI")["id"])
	var c: Dictionary = q.execute({"type": "cancel_project", "id": pid})
	check(c["ok"] and c["lost"] > 0.0 and _project(q, "power", "LEI").is_empty(), "cancelling loses %.2f bn M already paid" % c.get("lost", 0.0))
	check(not q.execute({"type": "cancel_project", "id": 9999})["ok"], "unknown project")

	# --- works actions ---
	var w = Game.new(); var ref = Game.new()
	for org in w.state["stock"]["MACH"]: w.state["stock"]["MACH"][org] = 0.0
	check(w.execute({"type": "build", "project": "expand", "factory": "EKO"})["ok"], "expand EKO Eisenhüttenstadt")
	check(not w.execute({"type": "build", "project": "expand", "factory": "EKO"})["ok"], "no second identical project")
	check(not w.execute({"type": "build", "project": "expand", "factory": "REST_SAX"})["ok"], "the residual economy cannot be expanded")
	check(w.execute({"type": "build", "project": "modernise", "factory": "ZEISS"})["ok"], "modernise Carl Zeiss Jena")
	var wear0: float = w.state["factories"]["LEUNA"]["wear"]
	check(w.execute({"type": "build", "project": "overhaul", "factory": "LEUNA"})["ok"], "general overhaul at Leuna")
	var rest0: float = w.state["factories"]["REST_BRB"]["output"]
	w.advance_year(); ref.advance_year()
	var dt: float = w.state["factories"]["ZEISS"]["tech"] - ref.state["factories"]["ZEISS"]["tech"]
	check(dt > 10.0, "Zeiss technology +%.1f after one year" % dt)
	check(w.state["factories"]["LEUNA"]["wear"] < ref.state["factories"]["LEUNA"]["wear"] - 15.0, "overhaul: Leuna wear %.0f → %.0f (reference %.0f)" % [wear0, w.state["factories"]["LEUNA"]["wear"], ref.state["factories"]["LEUNA"]["wear"]])
	check(absf(w.state["factories"]["EKO"]["output"] / ref.state["factories"]["EKO"]["output"] - 1.0) < 0.01, "expansion: no effect before completion")
	w.advance_year(); ref.advance_year()
	var ratio: float = w.state["factories"]["EKO"]["output"] / ref.state["factories"]["EKO"]["output"]
	check(ratio > 1.07, "after two years EKO capacity ×%.3f" % ratio)
	check(w.state["factories"]["REST_BRB"]["output"] < ref.state["factories"]["REST_BRB"]["output"], "its new workers leave Brandenburg's residual economy (%.2f → %.2f bn M)" % [rest0, w.state["factories"]["REST_BRB"]["output"]])

	# --- install stockpiled machines ---
	var s = Game.new()
	for org in s.state["stock"]["MACH"]: s.state["stock"]["MACH"][org] = 0.0
	check(not s.execute({"type": "build", "project": "install", "factory": "ZEISS"})["ok"], "install needs machines in the stockpile")
	s.state["stock"]["MACH"]["EAST"] = 3.0
	check(s.execute({"type": "build", "project": "install", "factory": "ZEISS", "origin": "EAST"})["ok"]
		and s.execute({"type": "build", "project": "install", "factory": "MANSFELD", "origin": "EAST"})["ok"], "install Soviet machines at Zeiss and Mansfeld")
	var pz: float = _project(s, "install", "ZEISS")["tech_points"]
	var pm: float = _project(s, "install", "MANSFELD")["tech_points"]
	check(pz > pm * 1.5, "same machines: Zeiss +%.0f tech points, Mansfeld +%.0f" % [pz, pm])
	check(s.state["stock"]["MACH"]["EAST"] < 3.0, "machines taken from the stockpile")
	var sref = Game.new()
	s.advance_year(); sref.advance_year()
	check(_project(s, "install", "ZEISS").is_empty() and s.state["factories"]["ZEISS"]["tech"] > sref.state["factories"]["ZEISS"]["tech"] + pz * 0.9, "installed after one year")

	# --- modernise uses the stockpile when it covers the need, otherwise the fund ---
	var u = Game.new()
	for org in u.state["stock"]["MACH"]: u.state["stock"]["MACH"][org] = 0.0
	u.state["stock"]["MACH"]["EAST"] = 3.0
	var mz: Dictionary = u.execute({"type": "build", "project": "modernise", "factory": "ZEISS"})
	check(mz["ok"] and mz["project"]["kind"] == "install" and float(mz["project"]["cost"]) == 0.0 and u.state["stock"]["MACH"]["EAST"] < 3.0, "modernise with a full stockpile: machines installed, no money")
	check(not u.execute({"type": "build", "project": "modernise", "factory": "ZEISS"})["ok"], "no second modernisation of the same works")
	u.state["stock"]["MACH"]["EAST"] = 0.0
	var mf: Dictionary = u.execute({"type": "build", "project": "modernise", "factory": "MANSFELD"})
	check(mf["ok"] and mf["project"]["kind"] == "works" and float(mf["project"]["cost"]) > 0.0, "empty stockpile: paid from the fund")
	var stocked := false
	u.state["stock"]["MACH"]["EAST"] = 3.0
	for t in u.build_targets("modernise"): stocked = stocked or (t["id"] == "LEUNA" and t["stock"] and float(t["cost"]) == 0.0)
	check(stocked, "the build menu shows which works the stockpile covers")

	# --- new works ---
	var n = Game.new(); var nref = Game.new()
	check(not n.execute({"type": "build", "project": "new_works", "bezirk": "DRE", "kombinat": "ENERGY"})["ok"], "no new power works without a deposit")
	r = n.execute({"type": "build", "project": "new_works", "bezirk": "DRE", "kombinat": "TEXTILES"})
	check(r["ok"] and r["project"]["years"] == 3, "new textile works in Dresden: %.1f bn M, 3 years" % r["project"]["cost"])
	for i in 3: n.advance_year(); nref.advance_year()
	check(n.state["works_extra"].size() == 1, "works founded")
	var nw: Dictionary = n.state["works_extra"][0]
	check(nw["kombinat"] == "TEXTILES" and nw["bezirk"] == "DRE" and n.state["factories"].has(nw["id"]), "%s belongs to the Kombinat and the Bezirk" % nw["name"])
	var sites := 0
	for k in n.kombinate():
		if k["id"] == "TEXTILES": sites = k["sites"].size()
	check(sites == 3, "the textile Kombinat now has 3 works")
	check(n.state["factories"]["REST_SAX"]["output"] < nref.state["factories"]["REST_SAX"]["output"], "its workers come from Saxony's residual economy")
	var markers := 0
	for mk in n.factory_markers():
		if mk["id"] == nw["id"]: markers += 1
	check(markers == 1, "shown on the map")
	n.advance_year()
	check(float(n.state["factories"][nw["id"]]["actual"]) > 1.0, "it produces (%.2f bn M)" % n.state["factories"][nw["id"]]["actual"])
	var n2 = Game.new(); n2.load_game(n.save_game())
	n.advance_year(); n2.advance_year()
	check(absf(n.macro()["NI"] - n2.macro()["NI"]) < 1e-9 and n2.work_def(nw["id"])["name"] == nw["name"], "a founded works survives save/load")

	# --- limits and mining fields ---
	var l = Game.new()
	check(not l.execute({"type": "build", "project": "mine", "bezirk": "BER"})["ok"], "no mining field without a deposit")
	check(l.execute({"type": "build", "project": "mine", "bezirk": "COT"})["ok"], "new open-cast field in Cottbus")
	check(not l.execute({"type": "build", "project": "mine", "bezirk": "COT"})["ok"], "one of each project per Bezirk")
	for p in ["housing", "supply", "infrastructure"]: l.execute({"type": "build", "project": p, "bezirk": "COT"})
	check(l.bezirk_options("COT")["full"] and not l.execute({"type": "build", "project": "environment", "bezirk": "COT"})["ok"], "at most %d projects per Bezirk" % l.reg.construction["max_per_bezirk"])
	check(not l.execute({"type": "build", "project": "castle", "bezirk": "COT"})["ok"], "unknown project")
	var dep0: float = l.state["resources"]["deposits"]["LAUSITZ"]
	for i in 3: l.advance_year()
	check(float(l.state["resources"]["deposit_cap"].get("LAUSITZ", 1.0)) > 1.0, "mining field: extraction capacity ×%.2f" % l.state["resources"]["deposit_cap"].get("LAUSITZ", 1.0))
	print("  Lausitz reserves %.0f → %.0f" % [dep0, l.state["resources"]["deposits"]["LAUSITZ"]])

	# --- build menu: catalogue, sites per Bezirk, works targets (same rules as the command) ---
	var m = Game.new()
	var cat: Dictionary = m.build_catalogue()
	check(cat["bezirk"].size() == m.reg.construction["bezirk_projects"].size() and cat["upgrade"].size() == m.reg.construction["works_actions"].size(),
		"catalogue: every Bezirk project and the works actions (installing is part of modernising)")
	var kids := []
	for e in cat["works"]: kids.append(e["kombinat"])
	check("ELECTRONICS" in kids and not ("HARDCOAL" in kids) and not ("ENERGY" in kids), "new works: no mining or energy Kombinate")
	var el: Dictionary = {}
	for e in cat["works"]: if e["kombinat"] == "ELECTRONICS": el = e
	check(el["workers"] > 0.0 and el["tech"] > 0.0 and absf(el["annual"] * el["years"] - el["cost"]) < 1e-9, "new works profile: %.1fk workers, tech %.0f" % [el["workers"], el["tech"]])
	var ms: Array = m.build_sites("mine")
	var mine_ok := {}
	for st in ms: mine_ok[st["bezirk"]] = st["available"]
	check(ms.size() == m.reg.bezirke.size() and mine_ok["COT"] and not mine_ok["BER"], "mining field: only Bezirke with a deposit")
	m.execute({"type": "build", "project": "housing", "bezirk": "DRE"})
	var hs := {}
	for st in m.build_sites("housing"): hs[st["bezirk"]] = st
	check(not hs["DRE"]["available"] and hs["DRE"]["reason"] != "" and hs["DRE"]["active"] == 1 and hs["LEI"]["available"], "housing: Dresden busy, Leipzig free")
	var es := {}
	for st in m.build_sites("new_works", "ELECTRONICS"): es[st["bezirk"]] = st
	check(es["DRE"]["kombinat_works"] >= 1 and es["DRE"]["available"], "new works sites count the Kombinat's existing works")
	var tg: Array = m.build_targets("expand")
	var agree := true
	for t in tg: agree = agree and t["available"] == (m.build_blocker({"project": "expand", "factory": t["id"]}) == "")
	check(tg.size() > 10 and agree, "expand targets: %d works, availability matches the command rules" % tg.size())
	m.execute({"type": "build", "project": "expand", "factory": tg[0]["id"]})
	var again: Dictionary = m.execute({"type": "build", "project": "expand", "factory": tg[0]["id"]})
	check(not again["ok"] and again["error"] == m.build_blocker({"project": "expand", "factory": tg[0]["id"]}), "the command reports the menu's reason")
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
