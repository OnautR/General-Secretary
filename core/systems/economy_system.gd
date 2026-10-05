extends RefCounted
## National economy (see docs/ECONOMY.md).
##   production  – works grow (enterprise investment, technology, wear, logistics, policies, Bezirk projects),
##                 resources are balanced, national income = gross output × (1 − material intensity).
##                 There is no growth for free: without investment the economy stands still and wears out.
##   allocation  – year-end settlement:
##                 1. Western machinery arrives (MachinerySystem), domestic machines are counted
##                 2. domestic machines replace worn ones in every works first (automatic upkeep of the
##                    production methods, MethodsSystem; the stockpile fills gaps), then the construction
##                    fund pays the building projects (ConstructionSystem); what they do not use stays in the budget
##                 3. state budget: revenue and expenditure lines → balance, purchasing-power overhang
##                 4. hard-currency (Valuta) account → Western debt, reserves, credit freeze
##                 5. what is left of national income is consumed (C)
##                 6. repairs change every works' wear; technology follows its machines (upkeep covered or not)
## All money in bn M, hard currency in bn VM. Settings: state["budget"] (BudgetSystem).

const Industry := preload("res://core/systems/industry_system.gd")
const Resources := preload("res://core/systems/resource_system.gd")
const Budget := preload("res://core/systems/budget_system.gd")
const Construction := preload("res://core/systems/construction_system.gd")
const Principles := preload("res://core/systems/principle_system.gd")
const Machinery := preload("res://core/systems/machinery_system.gd")
const Methods := preload("res://core/systems/methods_system.gd")
const Stock := preload("res://core/systems/stock_system.gd")


## Step 5: growth and national income. Needs t["buffs"].
static func production(st: Dictionary, reg, t: Dictionary) -> void:
	var p: Dictionary = reg.params
	var prev: Dictionary = t["prev"]
	var b: Dictionary = t["buffs"]
	var y: int = t["year"]
	t["parts"] = {
		"enterprise": reg.ep("ent_invest_growth") * float(prev.get("ent_share", 0.0)),
		"policies": b["TFP"],
		"happiness": p["aM"] * (prev["Z"] - 50.0) / 100.0,
		"loyalty": p["aL"] * (prev["Loy"] - 50.0) / 100.0,
		"events": reg.series_value("growth_shock", y) + float(st.get("event_growth", 0.0)),
	}
	var common := 0.0
	for k in t["parts"]:
		common += float(t["parts"][k])
	st["event_growth"] = 0.0             # one-off growth effect from events is used up
	Industry.grow(st, reg, t, common)   # capacities grow (+ modernisation, logistics, wear, Bezirk bonus)
	Resources.balance(st, reg, t)       # inputs vs. deposits and imports → actual output, t["GO"]
	var g := 0.0
	for k in t["parts"]:
		g += float(t["parts"][k])
	t["g"] = g
	t["MI"] = p["MI0"] + p["MI_drift"] * (y - 1970) + b["MI"]
	t["NI"] = float(t["GO"]) * (1.0 - float(t["MI"])) * (1.0 + b["UTIL"])


## Domestic machines available for investment this year (bn M): a share of the machine-building output.
static func machine_supply(st: Dictionary, reg) -> float:
	var s := 0.0
	for fd in Industry.works(st, reg):
		if fd["good"] == "MACH":
			s += float(st["factories"][fd["id"]]["actual"])
	return s * reg.ep("dom_machine_share")


## Step 7: year-end settlement. Needs t["flows"] (modules) and t["trade"] (released / exported goods).
static func allocation(st: Dictionary, reg, t: Dictionary) -> void:
	var p: Dictionary = reg.params
	var prev: Dictionary = t["prev"]
	var b: Dictionary = t["buffs"]
	var fl: Dictionary = t["flows"]
	var y: int = t["year"]
	var NI: float = t["NI"]
	var pl: Dictionary = reg.economy["price_levels"]
	var lvl := Budget.price_level(st)

	# 1. Western machinery: deliveries, payments due, spare parts, compensation goods
	var mach := Machinery.year_end(st, reg, t, float(prev["Rent"]))
	var d_mg: float = prev["MG"] - prev["MG_prev"]
	var Rent: float = prev["Rent"] - p["rent_decay"] + float(reg.machinery["params"]["kRentT_vm"]) * mach["delivered_vm"] / prev["NI"] \
		+ p["kRentMG"] * d_mg / 100.0 + (b["RENT"] - prev["RENTch"])

	# 2. domestic machines → upkeep of every works first (automatic), the stockpile fills gaps, then the projects
	var supply := machine_supply(st, reg)
	var upkeep_need := Methods.upkeep_need(st, reg)
	var upkeep: float = minf(supply, upkeep_need)
	var from_stock := 0.0
	if upkeep < upkeep_need - 1e-9 and Stock.machines_total(st) > 0.0:
		from_stock = minf(Stock.machines_total(st), upkeep_need - upkeep)
		Stock.take_machines(st, reg, from_stock, "best")
	var coverage: float = 1.0 if upkeep_need <= 0.0 else clampf((upkeep + from_stock) / upkeep_need, 0.0, 1.0)
	if coverage < 0.999:
		t["events"].append({"type": "machines", "text": "Not enough machines to replace the worn ones (%.1f of %.1f bn M) – technology ages." % [upkeep + from_stock, upkeep_need]})
	var fund: float = Budget.share(st, "construction") * NI
	var con := Construction.fund(st, reg, t, fund, supply - upkeep)

	# enterprises: profit, the state's levy, what they keep for their own repairs and upgrades
	var margin: float = maxf(0.05, reg.ep("margin0") + reg.ep("margin_tech") * (prev["MG"] - 100.0) / 100.0 - reg.ep("margin_wear") * (prev["VG"] - p["VG0"]) / 100.0)
	var profits: float = margin * NI
	var levy: float = Budget.setting(st, "levy")
	var retained: float = (1.0 - levy) * profits
	var ent_maint: float = retained * reg.ep("enterprise_maint_share")
	var ent_mod: float = retained - ent_maint + fl["firm_budget"]

	# 3a. state expenditure
	var Sub_need: float = float(prev.get("Sub_need", prev["Sub"])) * (1.0 + reg.ep("sub_drift"))
	var Sub: float = Sub_need * (1.0 - clampf(b["SUBCUT"] + float(pl["subsidy_cut"][lvl]), 0.0, 0.9))
	var cw: Dictionary = reg.coldwar["defence"]
	var defence_level: int = int(st.get("coldwar", {}).get("defence", 2))
	var ex := {
		"subsidies": Sub,
		"social": Budget.share(st, "social") * NI,
		"housing": Budget.share(st, "housing") * NI,
		"defence": float(cw["baseline_share"]) * float(cw["levels"][defence_level]["mult"]) * Principles.defence_mult(st, reg) * NI,
		"administration": maxf(0.0, (reg.ep("admin") + b["COST"]) * NI - reg.mp("SELF", "state_spending_relief") * fl["retained"]),
		"infrastructure": Budget.share(st, "infrastructure") * NI,
		"science": Budget.share(st, "science") * NI,
		"maintenance": Budget.share(st, "maintenance") * NI,
		"upkeep": upkeep,
		"construction": con["spent"],
	}
	var Exp := 0.0
	for k in ex: Exp += float(ex[k])

	# 4. hard-currency account (bn VM)
	var interest_rate: float = reg.series_value("interest_rate", y) + float(st.get("interest_extra", 0.0))
	var push: float = Budget.share(st, "export_push") * NI
	var vin := {
		"exports": p["s_ex"] * NI * Rent,
		"export_push": push * Rent * reg.ep("export_push_discount"),
		"deals": fl["hard_currency"],
		"market": float(st["trade"]["year_vm_sales"]),     # booked on the day of the sale
	}
	var vout := {
		"imports": reg.ep("import_share") * NI * (1.0 + reg.ep("import_drift") * (y - 1970)),
		"cons_imports": Budget.setting(st, "cons_imports"),
		"machinery": mach["credit_vm"],
		"spare_parts": mach["spare_vm"],
		"interest": float(prev["D"]) * interest_rate,
	}
	var net: float = vin["exports"] + vin["export_push"] + vin["deals"]
	for k in vout: net -= float(vout[k])
	var D: float = prev["D"]
	var acc: Dictionary = st["accounts"]
	var freeze: bool = float(prev["DQ"]) >= float(p["dq_krit"])
	if net >= 0.0:
		var repay := minf(D, net)
		D -= repay
		acc["vm_reserves"] = float(acc["vm_reserves"]) + net - repay
	else:
		var need := -net
		var from_res := minf(float(acc["vm_reserves"]), need)
		acc["vm_reserves"] = float(acc["vm_reserves"]) - from_res
		need -= from_res
		if freeze and need > 0.0:
			# no new credit: consumer imports go first, then spare parts, then plan imports
			var cut_cons := minf(float(vout["cons_imports"]), need); need -= cut_cons
			vout["cons_imports"] = float(vout["cons_imports"]) - cut_cons
			var cut_spare := minf(float(vout["spare_parts"]), need); need -= cut_spare
			if cut_spare > 0.0:
				Machinery.spare_parts_missing(st, reg, t, cut_spare / float(mach["spare_vm"]))
				vout["spare_parts"] = float(vout["spare_parts"]) - cut_spare
			if need > 0.0:
				vout["imports"] = float(vout["imports"]) - need
				st["event_growth"] = float(st.get("event_growth", 0.0)) - minf(0.03, 2.0 * need / (NI * Rent))
				t["events"].append({"type": "imports", "text": "Credit freeze: %.1f bn VM of Western imports cancelled – production will suffer." % need})
			need = 0.0
		D += need
	var vm_balance: float = vin["exports"] + vin["export_push"] + vin["deals"] + vin["market"]
	for k in vout: vm_balance -= float(vout[k])
	var Ex: float = vin["exports"] + vin["export_push"] + vin["deals"] + vin["market"]

	# 5. consumption: what is left of national income (+ imports and goods released from reserves)
	var released: float = t["trade"]["cons_released"]
	var cons_goods: float = float(vout["cons_imports"]) * reg.ep("cons_import_goods_per_vm")
	var real_use: float = ex["housing"] + ex["infrastructure"] + ex["science"] + ex["defence"] + ex["administration"] \
		+ ex["maintenance"] + upkeep + con["spent"] + ent_maint + ent_mod
	var C: float = NI - real_use - push - mach["comp_goods"] - fl["goods_to_west"] - t["trade"]["cons_exported"] + released + cons_goods

	# 3b. state revenue and balance
	var go_cap := 0.0
	for id in st["factories"]: go_cap += float(st["factories"][id]["output"])
	var rv := {
		"profits": levy * profits - fl["retained"],
		"turnover": (reg.ep("turnover0") + float(pl["turnover"][lvl])) * maxf(C, 0.0),
		"population": reg.ep("pop_tax") * NI,
		"fund_levy": reg.ep("fund_levy") * go_cap,
		"other": b["REV"] * NI + fl["absorbed"] + released,
	}
	var Rev := 0.0
	for k in rv: Rev += float(rv[k])
	var Bal: float = Rev - Exp
	var KU: float = maxf(0.0, prev["KU"] * (1.0 - p["ku_abs"] - float(pl["KU_absorb"][lvl])) - Bal)
	var bs: Dictionary = st["budget_state"]
	bs["internal_debt"] = maxf(0.0, float(bs["internal_debt"]) - Bal)

	# 6. wear and technology of every works
	var capital := Industry.update_capital(st, reg, ex["maintenance"] + ent_maint, NI, coverage, fl["knowhow"], Methods.targets(st, reg))

	var raw_boost: float = p["raw_supply_ls_per_pct"] * t["trade"]["raw_released"] / prev["NI"] * 100.0
	var LS: float = clampf(prev["LS"] + p["kj"] * (Budget.share(st, "infrastructure") - reg.ep("infra_ref")) * 100.0 - p["ls_decay"]
		- p["ls_wear"] * (prev["VG"] - p["VG0"]) / 10.0 + reg.series_value("logistics_shock", y) + b["LOG"] + raw_boost, 0.0, 100.0)

	var I: float = ex["maintenance"] + upkeep + con["spent"] + ent_maint + ent_mod
	var n := {"GO": t["GO"], "NI": NI, "MI": t["MI"], "Rent": Rent, "Sub": Sub, "Sub_need": Sub_need, "VG": capital["VG"], "iq": I / NI,
		"Tech": mach["delivered_vm"], "c": C / NI, "MG": capital["MG"], "MG_prev": prev["MG"], "LS": LS, "KU": KU, "RENTch": b["RENT"],
		"g": t["g"], "Bal": Bal, "Rev": Rev, "Exp": Exp, "C": C, "I": I, "H": ex["housing"], "Ex": Ex, "D": D, "DQ": D / maxf(Ex, 0.1),
		"hard_currency": fl["hard_currency"], "growth_parts": t["parts"], "rev_lines": rv, "exp_lines": ex, "vm_in": vin, "vm_out": vout,
		"vm_balance": vm_balance, "vm_reserves": acc["vm_reserves"], "internal_debt": bs["internal_debt"], "margin": margin,
		"machines": {"supply": supply, "upkeep_need": upkeep_need, "upkeep": upkeep, "from_stock": from_stock, "coverage": coverage, "construction": con["machines_used"]},
		"construction_spent": con["spent"], "ent_share": ent_mod / NI, "fund_unused": maxf(0.0, fund - con["spent"]), "flats_extra": float(t.get("flats_extra", 0.0)), "compensation_goods": mach["comp_goods"]}
	t["new"].merge(n, true)
