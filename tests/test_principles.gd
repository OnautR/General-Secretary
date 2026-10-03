extends SceneTree
## Core laws: historical defaults, switching and phase-in, caps on reforms, defence doctrine, Politbüro bills
## with per-option support and the break penalty, Gorbachev's Moscow, German unification, save/load.
## Run:  godot --headless --path . -s tests/test_principles.gd

const Game := preload("res://core/game.gd")
const Politics := preload("res://core/politics.gd")

var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1


func _play(g, years: int) -> void:
	for i in years: g.advance_year()


func _status_years(g) -> Dictionary:
	var out := {}
	for h in g.history():
		if not out.has(h["status"]): out[h["status"]] = int(h["year"])
	return out


func _initialize() -> void:
	# --- defaults ---
	var g = Game.new()
	var v: Dictionary = g.principle_view()
	check(v["categories"].size() == 7, "7 core laws")
	var all_hist := true
	for c in v["categories"]:
		if c["current"] != c["options"][0]["id"]: all_hist = false
	check(all_hist, "every core law starts on its historical option")
	var grouped := 0
	for c in v["categories"]: grouped += c["reforms"].size()
	check(grouped == g.reg.policies.size() + g.reg.modules.size(), "every reform is grouped under a core law")
	check(not g.execute({"type": "set_principle", "category": "C_ECO", "option": "PLAN"})["ok"], "the option in force cannot be set again")
	check(not g.execute({"type": "set_principle", "category": "C_ECO", "option": "CONSCRIPT"})["ok"], "an option of another core law is rejected")

	# --- phase-in ---
	g.execute({"type": "set_principle", "category": "C_ECO", "option": "NOES"})
	g.advance_year()
	check(is_equal_approx(float(g.state["principles"]["progress"]["C_ECO"]), 0.5), "NÖS is half in force after one year (2-year transition)")
	g.advance_year()
	check(is_equal_approx(float(g.state["principles"]["progress"]["C_ECO"]), 1.0), "… and fully after two")

	# --- caps ---
	var c = Game.new()
	c.state["policies"]["intensity"]["AUT"] = 1.0
	c.state["modules"]["level"]["MIT"] = 2
	c.execute({"type": "set_principle", "category": "C_ECO", "option": "STALIN"})
	check(float(c.state["policies"]["intensity"]["AUT"]) == 0.0 and int(c.state["modules"]["level"]["MIT"]) == 0, "the Stalinist line cuts autonomy and private firms back to 0")
	check(not c.execute({"type": "set_policy_level", "key": "AUT", "level": 1})["ok"], "… and blocks raising them again")
	check(c.law_cap("AUT") == 0 and c.law_cap("SOZ") == 3, "caps apply only to the listed reforms")
	check(c.law_available_under("CEN", "PLAN") and not c.law_available_under("CEN", "SOCMARKET"), "centralisation exists under central planning, not under the market")
	var r2 = Game.new()
	r2.state["policies"]["intensity"]["REP"] = 1.0
	r2.execute({"type": "set_principle", "category": "C_SEC", "option": "LAW"})
	check(float(r2.state["policies"]["intensity"]["REP"]) == 0.0 and r2.law_cap("REP") == 0, "rule of law abolishes the surveillance build-up")
	var av: Array = []
	for cv in r2.principle_view()["categories"]: if cv["id"] == "C_SEC": av = cv["available"]
	check(av.is_empty(), "… so no security reform is listed under rule of law")

	# --- defence doctrine changes the defence budget ---
	var base = Game.new(); _play(base, 4)
	var pro = Game.new(); pro.execute({"type": "set_principle", "category": "C_DEF", "option": "PRO"}); _play(pro, 4)
	var mil = Game.new(); mil.execute({"type": "set_principle", "category": "C_DEF", "option": "MILITIA"}); _play(mil, 4)
	var dbase := float(base.macro()["exp_lines"]["defence"]) / float(base.macro()["NI"])
	check(float(pro.macro()["exp_lines"]["defence"]) / float(pro.macro()["NI"]) > dbase * 1.15, "a professional army costs more (share of NI)")
	check(float(mil.macro()["exp_lines"]["defence"]) / float(mil.macro()["NI"]) < dbase * 0.8, "a people's militia costs less")

	# --- Politbüro bills ---
	var pg = Game.new()
	var pol = Politics.new(pg)
	var r: Dictionary = pol.draft("C_ECO", false, 2, "none")    # NÖS
	check(r["ok"], "a core-law bill can be drafted")
	var b: Dictionary = r["bill"]
	check(pol.level_name("C_ECO", false, 2).begins_with("Planning with market"), "the bill's target is the option")
	check(pol.score("MITTAG", b) > 0.0 and pol.score("HAGER", b) < 0.0, "economists back NÖS, ideologues oppose it")
	var near: float = pol.score("MITTAG", b)
	pol.withdraw(b)
	var far: Dictionary = pol.draft("C_ECO", false, 4, "none")["bill"]     # social market economy
	check(pol.break_penalty(far) > 0.0 and pol.score("MITTAG", far) < near, "a big jump on the axis is harder than a small step")
	check(pol.tally(pol.votes(far)) < 6, "the social market economy straight from central planning is hopeless")
	pol.withdraw(far)
	var gl: Dictionary = pol.draft("C_MEDIA", false, 3, "none")["bill"]     # Glasnost
	var mos_before: float = pol.faction_line("MOS", gl)
	pg.state["year"] = 1986
	check(pol.faction_line("MOS", gl) > mos_before, "from 1985 the Moscow loyalists warm to Glasnost")
	pg.state["year"] = 1971
	pol.withdraw(gl)
	# passed bill takes effect on 1 January
	var dfb: Dictionary = pol.draft("C_DEF", false, 1, "none")["bill"]
	dfb["stage"] = "passed"
	pg.advance_year(); pol.new_year()
	check(pg.principle_option("C_DEF") == "PRO", "a passed core-law bill puts the option in force")
	pg.execute({"type": "set_principle", "category": "C_ECO", "option": "STALIN"})
	check(not pol.draft("LOHN", false, 1, "none")["ok"], "a reform above the cap cannot be drafted")

	# --- German unification ---
	var u = Game.new()
	_play(u, 15)                                              # 1985
	u.execute({"type": "set_principle", "category": "C_PARTY", "option": "ELECTIONS"})
	u.execute({"type": "set_principle", "category": "C_GER", "option": "CONFED"})
	_play(u, 4)
	var su := _status_years(u)
	check(su.has("German unification"), "free elections and confederation talks after 1985 end in German unification (%s)" % str(su))
	check(u.is_failed() and float(u.macro()["unification"]) >= 100.0, "German unification is a failure state")
	var e = Game.new()
	_play(e, 7)                                               # 1977
	e.execute({"type": "set_principle", "category": "C_PARTY", "option": "ELECTIONS"})
	_play(e, 6)
	var se := _status_years(e)
	check(se.has("Soviet intervention") or se.has("German unification"), "free elections before 1985 end in intervention or unification (%s)" % str(se))
	var h = Game.new()
	h.execute({"type": "set_principle", "category": "C_SEC", "option": "TERROR"})
	_play(h, 18)
	check(float(h.macro()["unification"]) == 0.0, "open terror keeps unification pressure at zero")

	# --- save / load ---
	var a = Game.new()
	a.execute({"type": "set_principle", "category": "C_MEDIA", "option": "THAW"})
	_play(a, 2)
	var saved: String = a.save_game()
	var l = Game.new(); l.load_game(saved)
	check(l.principle_option("C_MEDIA") == "THAW", "core laws survive save/load")
	var old: Dictionary = JSON.parse_string(saved)
	old.erase("principles")
	var o = Game.new(); o.load_game(JSON.stringify(old)); o.advance_year()
	check(o.principle_option("C_MEDIA") == "PRESS" and o.year() == 1973, "a save from before core laws loads with historical options")

	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
