extends SceneTree
## State budget and hard-currency account: a default baseline, the accounting identities,
## and how the economy reacts to each budget setting.
## Run:  godot --headless --path . -s tests/test_economy.gd

const Game := preload("res://core/game.gd")
const KEYS := ["NI", "GO", "C", "I", "Rev", "Exp", "Bal", "KU", "D", "DQ", "Z", "MG", "VG", "LS"]
var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1

func _sum(d: Dictionary) -> float:
	var s := 0.0
	for k in d: s += float(d[k])
	return s

## A game with one budget setting changed, advanced `years` years.
func _with(key: String, value: float, years: int = 1):
	var g = Game.new()
	g.execute({"type": "set_budget", "key": key, "value": value})
	for i in years: g.advance_year()
	return g

func _ref(years: int = 1):
	var g = Game.new()
	for i in years: g.advance_year()
	return g

func _initialize() -> void:
	# --- baseline at default settings ---
	var g = Game.new()
	var ni70: float = g.macro()["NI"]
	var finite := true
	for y in range(1971, 1981):
		var s: Dictionary = g.advance_year()
		for k in KEYS:
			if is_nan(float(s[k])) or is_inf(float(s[k])):
				finite = false; print("  %d: %s = %s" % [y, k, str(s[k])])
	var m: Dictionary = g.macro()
	check(finite, "1971–80 at default settings: all key figures finite")
	# no growth for free: without the player, only the enterprises' own investment grows the economy a little
	check(m["NI"] > ni70 * 0.95 and m["NI"] < ni70 * 1.1, "without the player national income barely moves (%.1f → %.1f bn M)" % [ni70, m["NI"]])
	check(not m["growth_parts"].has("base") and float(g.history()[0]["growth_parts"]["enterprise"]) > 0.005,
		"growth comes from investment: enterprises +%.2f %% in 1971, no base rate" % (float(g.history()[0]["growth_parts"]["enterprise"]) * 100.0))
	check(m["C"] > 0.0 and m["C"] < m["NI"], "consumption %.1f of %.1f bn M national income" % [m["C"], m["NI"]])
	check(absf(_sum(m["rev_lines"]) - m["Rev"]) < 1e-6 and absf(_sum(m["exp_lines"]) - m["Exp"]) < 1e-6, "budget lines add up (revenue %.1f, spending %.1f)" % [m["Rev"], m["Exp"]])
	check(absf(m["Rev"] - m["Exp"] - m["Bal"]) < 1e-6, "balance = revenue − spending (%+.1f)" % m["Bal"])
	check(absf(_sum(m["vm_in"]) - _sum(m["vm_out"]) - m["vm_balance"]) < 1e-6, "Valuta balance = income − spending (%+.2f bn VM)" % m["vm_balance"])
	var lines_ok := true
	for l in g.reg.economy["revenue_lines"]: lines_ok = lines_ok and m["rev_lines"].has(l["id"])
	for l in g.reg.economy["spending_lines"]: lines_ok = lines_ok and m["exp_lines"].has(l["id"])
	for l in g.reg.economy["valuta_lines"]["income"]: lines_ok = lines_ok and m["vm_in"].has(l["id"])
	for l in g.reg.economy["valuta_lines"]["spending"]: lines_ok = lines_ok and m["vm_out"].has(l["id"])
	check(lines_ok, "every line of data/economy.json is booked")
	check(m["VG"] > 20.0 and m["VG"] < 80.0, "wear of plants stays in range (%.0f %%)" % m["VG"])

	# --- set_budget: clamped, snapped, unknown keys rejected ---
	var b = Game.new()
	var r: Dictionary = b.execute({"type": "set_budget", "key": "social", "value": 0.5})
	check(r["ok"] and is_equal_approx(float(b.state["budget"]["social"]), 0.26), "social policy clamped to its maximum (%.2f)" % b.state["budget"]["social"])
	r = b.execute({"type": "set_budget", "key": "housing", "value": 0.0712})
	check(r["ok"] and is_equal_approx(float(b.state["budget"]["housing"]), 0.07), "housing snapped to its step (%.3f)" % b.state["budget"]["housing"])
	check(not b.execute({"type": "set_budget", "key": "c", "value": 0.6})["ok"], "the old levers are gone")

	# --- budget_view: this year's estimate without changing the game ---
	var v = Game.new()
	v.execute({"type": "set_budget", "key": "social", "value": 0.24})
	var h0: int = v.history().size()
	var bv: Dictionary = v.budget_view()
	var social := 0.0
	for l in bv["spending"]:
		if l["id"] == "social": social = l["value"]
	check(bv["estimate"] and v.year() == 1970 and v.history().size() == h0, "budget view is an estimate: year and history unchanged")
	check(absf(social - 0.24 * bv["NI"]) < 1e-6, "estimate shows the new social spending at once (%.1f bn M)" % social)
	check(bv["settings"].size() == v.reg.economy["settings"].size(), "all %d settings listed" % bv["settings"].size())

	# --- reactions (one year unless noted) ---
	var ref = _ref()
	var ref3 = _ref(3)
	var hi = _with("social", 0.26)
	check(hi.macro()["Z"] > ref.macro()["Z"] and hi.macro()["Bal"] < ref.macro()["Bal"], "more social spending: happier (Z %.1f vs %.1f), budget worse (%+.1f vs %+.1f)" % [hi.macro()["Z"], ref.macro()["Z"], hi.macro()["Bal"], ref.macro()["Bal"]])
	var lv = _with("levy", 0.5, 3)
	check(lv.macro()["VG"] < ref3.macro()["VG"], "lower profit levy: Kombinate repair more, less wear (%.1f vs %.1f)" % [lv.macro()["VG"], ref3.macro()["VG"]])
	check(lv.macro()["rev_lines"]["profits"] < ref3.macro()["rev_lines"]["profits"], "…and the state gets less profit (%.1f vs %.1f)" % [lv.macro()["rev_lines"]["profits"], ref3.macro()["rev_lines"]["profits"]])
	var mt = _with("maintenance", 0.02, 3)
	check(mt.macro()["VG"] > ref3.macro()["VG"], "less maintenance: plants wear out (%.1f vs %.1f)" % [mt.macro()["VG"], ref3.macro()["VG"]])
	var pr = _with("prices", 2.0)
	var raised := false
	for e in pr.state["events"]:
		raised = raised or e["type"] == "prices"
	check(raised and pr.macro()["Sub"] < ref.macro()["Sub"] and pr.macro()["Z"] < ref.macro()["Z"],
		"price reform: subsidies %.1f vs %.1f, mood %.1f vs %.1f" % [pr.macro()["Sub"], ref.macro()["Sub"], pr.macro()["Z"], ref.macro()["Z"]])
	check(pr.macro()["rev_lines"]["turnover"] > ref.macro()["rev_lines"]["turnover"], "…and more turnover tax")
	var ci = _with("cons_imports", 2.0)
	check(ci.macro()["C"] > ref.macro()["C"] and ci.macro()["vm_out"]["cons_imports"] > ref.macro()["vm_out"]["cons_imports"],
		"Western consumer imports: more in the shops (C %.1f vs %.1f), paid in VM" % [ci.macro()["C"], ref.macro()["C"]])
	var ep = _with("export_push", 0.04)
	check(ep.macro()["vm_in"]["export_push"] > 0.0 and ep.macro()["C"] < ref.macro()["C"],
		"export drive: %.2f bn VM, fewer goods at home (C %.1f vs %.1f)" % [ep.macro()["vm_in"]["export_push"], ep.macro()["C"], ref.macro()["C"]])
	var cf = _with("construction", 0.0)
	check(cf.macro()["exp_lines"]["construction"] == 0.0 and not cf.macro()["exp_lines"].has("general_investment"), "no construction fund: no projects")
	var gb = _with("construction", 0.08)
	check(absf(gb.macro()["Bal"] - ref.macro()["Bal"]) < 1e-6, "an unused fund costs nothing: it stays in the budget (balance %.2f vs %.2f)" % [gb.macro()["Bal"], ref.macro()["Bal"]])
	var sc = _with("science", 0.05, 3)
	check(sc.macro()["growth_parts"]["policies"] > ref3.macro()["growth_parts"]["policies"], "more science: faster growth (%+.2f vs %+.2f points)" % [sc.macro()["growth_parts"]["policies"] * 100.0, ref3.macro()["growth_parts"]["policies"] * 100.0])
	# machine upkeep is automatic: domestic machines replace the worn ones first, technology holds
	var mm: Dictionary = ref.macro()["machines"]
	check(mm["coverage"] == 1.0 and mm["upkeep"] > 0.0 and mm["upkeep"] < mm["supply"] and absf(ref3.macro()["MG"] - 100.0) < 0.5,
		"upkeep %.1f of %.1f bn M domestic machines, technology holds (MG %.1f)" % [mm["upkeep"], mm["supply"], ref3.macro()["MG"]])
	check(not ref.state["budget"].has("modernisation") and ref.reg.setting("modernisation").is_empty(), "no budget line for modernisation any more")

	# --- settings are saved with the game ---
	var s1 = Game.new(); s1.execute({"type": "set_budget", "key": "levy", "value": 0.6}); s1.execute({"type": "set_budget", "key": "prices", "value": 1.0})
	s1.advance_year()
	var s2 = Game.new(); s2.load_game(s1.save_game())
	check(is_equal_approx(float(s2.state["budget"]["levy"]), 0.6) and int(s2.state["budget_state"]["price_level_prev"]) == 1, "budget settings survive save/load")
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
