extends SceneTree
## Western machinery imports: cash, credit and compensation deals, COCOM packages through KoKo
## (price, delay, heat, exposure), spare parts and what happens when they cannot be paid.
## Run:  godot --headless --path . -s tests/test_machinery.gd

const Game := preload("res://core/game.gd")
const Machinery := preload("res://core/systems/machinery_system.gd")
var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond: fails += 1

func _initialize() -> void:
	# --- quotes and conditions ---
	var g = Game.new()
	var q: Dictionary = g.machinery_quote("textile", "SAX_TEXTILE", "credit")
	check(q["ok"] and not q["koko"] and q["lead"] == 1 and q["price"] > 0.0, "Italian textile machinery for Saxony's textile works: %.3f bn VM, 1 year" % q["price"])
	check(not g.machinery_quote("cnc", "LEUNA", "credit")["ok"], "CNC tools do not fit a chemical works")
	check(not g.machinery_quote("textile", "SAX_TEXTILE", "cash")["ok"], "cash needs reserves (start: %.2f bn VM)" % g.state["accounts"]["vm_reserves"])
	check(not g.machinery_quote("micro", "ROBOTRON", "compensation")["ok"], "no compensation deal for embargoed chips")
	check(not g.machinery_quote("textile", "SAX_TEXTILE", "barter")["ok"], "unknown financing")
	var opts: Array = g.machinery_options("ZEISS")
	var ids := []
	for o in opts: ids.append(o["package"])
	check("micro" in ids and not "steel" in ids, "offers for Carl Zeiss: %s" % str(ids))

	# --- cash: paid from reserves at once, no debt ---
	var c = Game.new(); var ref = Game.new()
	c.state["accounts"]["vm_reserves"] = 5.0; ref.state["accounts"]["vm_reserves"] = 5.0
	var r: Dictionary = c.execute({"type": "order_machinery", "package": "textile", "factory": "SAX_TEXTILE", "financing": "cash"})
	var price: float = r["order"]["price"] if r["ok"] else 0.0
	check(r["ok"] and absf(c.state["accounts"]["vm_reserves"] - (5.0 - price)) < 1e-9, "cash: reserves %.2f → %.2f bn VM" % [5.0, c.state["accounts"]["vm_reserves"]])
	check(not c.execute({"type": "order_machinery", "package": "textile", "factory": "SAX_TEXTILE", "financing": "cash"})["ok"], "no second order of the same package for the same works")
	check(c.machinery_view()["orders"].size() == 1, "on order")
	var s: Dictionary = c.advance_year(); ref.advance_year()
	var f: Dictionary = c.state["factories"]["SAX_TEXTILE"]
	check(f["western"].size() == 1 and c.machinery_view()["orders"].is_empty(), "delivered at the end of 1971")
	check(f["tech"] > ref.state["factories"]["SAX_TEXTILE"]["tech"] + 10.0, "technology %.0f vs %.0f without" % [f["tech"], ref.state["factories"]["SAX_TEXTILE"]["tech"]])
	check(f["wear"] < ref.state["factories"]["SAX_TEXTILE"]["wear"], "less wear")
	check(float(s["vm_out"]["machinery"]) == 0.0 and float(s["Tech"]) > 0.0, "cash deals are not paid again on delivery (delivered %.3f VM)" % s["Tech"])
	var s2: Dictionary = c.advance_year()
	check(absf(float(s2["vm_out"]["spare_parts"]) - price * float(c.reg.machinery["params"]["spare_share"])) < 1e-9, "spare parts every year: %.4f bn VM" % s2["vm_out"]["spare_parts"])

	# --- credit: paid on delivery with new debt ---
	var k = Game.new(); var kref = Game.new()
	r = k.execute({"type": "order_machinery", "package": "textile", "factory": "SAX_TEXTILE", "financing": "credit"})
	check(r["ok"] and k.macro()["D"] == kref.macro()["D"], "credit: nothing paid on ordering")
	var sk: Dictionary = k.advance_year(); var sr: Dictionary = kref.advance_year()
	check(absf(float(sk["vm_out"]["machinery"]) - float(r["order"]["price"])) < 1e-9, "paid on delivery (%.3f bn VM)" % sk["vm_out"]["machinery"])
	var net_k: float = sk["D"] - sk["vm_reserves"]; var net_r: float = sr["D"] - sr["vm_reserves"]
	# the new machines already raise exports a little in the delivery year, so most – not all – of the price is new debt
	check(net_k > net_r + 0.8 * float(r["order"]["price"]), "net Western debt %.2f vs %.2f without (price %.2f)" % [net_k, net_r, r["order"]["price"]])
	var fz = Game.new()
	fz.state["macro"]["DQ"] = float(fz.reg.params["dq_krit"]) + 0.5
	check(not fz.execute({"type": "order_machinery", "package": "textile", "factory": "SAX_TEXTILE", "financing": "credit"})["ok"], "no credit during a credit freeze")
	check(fz.execute({"type": "order_machinery", "package": "textile", "factory": "SAX_TEXTILE", "financing": "compensation"})["ok"], "…but a compensation deal still works")

	# --- compensation: the works pays back in goods ---
	var p = Game.new(); var pref = Game.new()
	r = p.execute({"type": "order_machinery", "package": "chemical", "factory": "LEUNA", "financing": "compensation"})
	check(r["ok"] and r["order"]["arrive_year"] == 1973, "West German chemical plant for Leuna, arrives end of 1973")
	for i in 3: p.advance_year(); pref.advance_year()
	var sp: Dictionary = p.history()[-1]
	var comp: Array = p.machinery_view()["compensation"]
	check(comp.size() == 1 and int(comp[0]["years_left"]) == int(p.reg.machinery["params"]["compensation_years"]) - 1, "compensation deal running (%d more years)" % (comp[0]["years_left"] if comp.size() > 0 else -1))
	check(float(sp["vm_out"]["machinery"]) == 0.0 and float(sp["compensation_goods"]) > 0.0, "no hard currency, goods worth %.2f bn M leave the country" % sp["compensation_goods"])
	check(p.state["factories"]["LEUNA"]["tech"] > pref.state["factories"]["LEUNA"]["tech"] + 10.0, "Leuna modernised")
	for i in 4: p.advance_year()
	check(p.machinery_view()["compensation"].is_empty(), "paid off after %d years" % int(p.reg.machinery["params"]["compensation_years"]))

	# --- COCOM: KoKo is dearer, slower and adds heat ---
	var e = Game.new()
	var qm: Dictionary = e.machinery_quote("micro", "ROBOTRON", "credit")
	var pkg: Dictionary = e.reg.package("micro")
	var base_price: float = float(pkg["base_vm"]) + float(pkg["vm_per_output"]) * float(e.state["factories"]["ROBOTRON"]["output"])
	check(qm["ok"] and qm["koko"] and qm["price"] > base_price * 1.2, "microelectronics via KoKo: %.3f instead of %.3f bn VM" % [qm["price"], base_price])
	check(qm["lead"] == int(pkg["lead"]) + 1, "one year slower (%d years)" % qm["lead"])
	r = e.execute({"type": "order_machinery", "package": "micro", "factory": "ROBOTRON", "financing": "credit"})
	var heat: float = e.state["machinery"]["heat"]
	check(r["ok"] and not r["exposed"] and absf(heat - qm["risk"]) < 1e-9, "heat after one deal: %.0f %%" % (heat * 100.0))
	e.advance_year()
	check(float(e.state["machinery"]["heat"]) < heat, "heat cools down (%.0f %%)" % (float(e.state["machinery"]["heat"]) * 100.0))
	# exposure
	var x = Game.new(); var xref = Game.new()
	x.state["machinery"]["heat"] = 0.95
	var t0: float = x.state["coldwar"]["tension"]
	r = x.execute({"type": "order_machinery", "package": "computer", "factory": "LEUNA", "financing": "credit"})
	check(r["ok"] and r["exposed"], "a deal at 95 %% heat is exposed")
	check(x.state["machinery"]["exposures"] == 1 and x.state["machinery"]["heat"] == 0.0 and x.state["coldwar"]["tension"] > t0, "tension %.0f → %.0f, heat reset" % [t0, x.state["coldwar"]["tension"]])
	# KoKo adds a year to the lead time, the exposure another one
	check(int(x.state["machinery"]["orders"][0]["arrive_year"]) == 1970 + int(x.reg.package("computer")["lead"]) + 2, "pending KoKo deliveries slip a year")
	x.advance_year(); xref.advance_year()
	var news := false
	for ev in x.state["events"]:
		news = news or ev["type"] == "cocom"
	check(news and x.macro()["VK"] < xref.macro()["VK"], "exposure in the news, negotiating power %.1f vs %.1f" % [x.macro()["VK"], xref.macro()["VK"]])

	# --- spare parts that cannot be paid: installed machines decay ---
	var m = Game.new()
	m.state["accounts"]["vm_reserves"] = 5.0
	m.execute({"type": "order_machinery", "package": "textile", "factory": "SAX_TEXTILE", "financing": "cash"})
	m.advance_year()
	var w: Dictionary = m.state["factories"]["SAX_TEXTILE"]["western"][0]
	var tech0: float = w["tech"]
	# a credit freeze with no reserves left and a huge interest bill: no hard currency for spare parts
	m.state["accounts"]["vm_reserves"] = 0.0
	m.state["macro"]["D"] = 200.0
	m.state["macro"]["DQ"] = 50.0
	m.advance_year()
	var missing := false
	for ev in m.state["events"]:
		missing = missing or (ev["type"] == "machinery" and ev["text"].begins_with("No hard currency for spare parts"))
	check(missing and float(m.history()[-1]["vm_out"]["spare_parts"]) < 1e-9, "credit freeze: spare parts not paid")
	check(float(w["tech"]) < tech0, "the installation loses technology (%.1f → %.1f)" % [tech0, w["tech"]])
	var t := {"events": []}
	var f2: float = m.state["factories"]["SAX_TEXTILE"]["tech"]
	Machinery.spare_parts_missing(m.state, m.reg, t, 0.5)
	check(absf(m.state["factories"]["SAX_TEXTILE"]["tech"] - (f2 - 0.5 * float(m.reg.machinery["params"]["unpaid_tech_decay"]))) < 1e-9, "half the parts missing: half the decay")

	# --- save / load keeps orders, heat and installations ---
	var a = Game.new()
	a.execute({"type": "order_machinery", "package": "micro", "factory": "ROBOTRON", "financing": "credit"})
	a.execute({"type": "order_machinery", "package": "chemical", "factory": "LEUNA", "financing": "compensation"})
	a.advance_year()
	var b = Game.new(); b.load_game(a.save_game())
	for i in 4: a.advance_year(); b.advance_year()
	check(absf(a.macro()["NI"] - b.macro()["NI"]) < 1e-9 and absf(a.macro()["D"] - b.macro()["D"]) < 1e-9 and b.machinery_view()["installed"].size() == 2,
		"save/load: same results, %d installations" % b.machinery_view()["installed"].size())
	print("RESULT: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
