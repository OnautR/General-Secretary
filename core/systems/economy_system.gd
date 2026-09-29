extends RefCounted
## National economy: growth, production, resources, investment, budget, foreign debt.
## Formulas mirror DDR_Core_Loop_Model.xlsx (v3). Keep both in sync or retire the sheet.

const Industry := preload("res://core/systems/industry_system.gd")
const Resources := preload("res://core/systems/resource_system.gd")


## Step 1: growth and national income. Needs t["buffs"].
static func production(st: Dictionary, reg, t: Dictionary) -> void:
	var p: Dictionary = reg.params
	var prev: Dictionary = t["prev"]
	var b: Dictionary = t["buffs"]
	var y: int = t["year"]
	t["parts"] = {
		"base": p["g0"],
		"capital": p["aI"] * (prev["iq"] - p["iq_ref"]),
		"modernisation": 0.0,
		"policies": b["TFP"],
		"wear": -p["aV"] * (prev["VG"] - p["VG0"]) / 100.0,
		"logistics": 0.0,
		"happiness": p["aM"] * (prev["Z"] - 50.0) / 100.0,
		"loyalty": p["aL"] * (prev["Loy"] - 50.0) / 100.0,
		"events": reg.series_value("growth_shock", y) + float(st.get("event_growth", 0.0)),
	}
	var common := 0.0
	for k in t["parts"]:
		common += float(t["parts"][k])
	st["event_growth"] = 0.0             # one-off growth effect from events is used up
	Industry.grow(st, reg, t, common)   # capacities grow (factory-specific modernisation and logistics)
	Resources.balance(st, reg, t)       # inputs vs. deposits and imports → actual output, t["GO"]
	var g := 0.0
	for k in t["parts"]:
		g += float(t["parts"][k])
	t["g"] = g
	t["MI"] = p["MI0"] + p["MI_drift"] * (y - 1970) + b["MI"]
	t["NI"] = float(t["GO"]) * (1.0 - float(t["MI"])) * (1.0 + b["UTIL"])


## Step 2: use of resources, modernisation, logistics, budget, foreign debt.
## Needs t["flows"] (modules) and t["trade"] (released / exported goods).
static func allocation(st: Dictionary, reg, t: Dictionary) -> void:
	var p: Dictionary = reg.params
	var prev: Dictionary = t["prev"]
	var b: Dictionary = t["buffs"]
	var fl: Dictionary = t["flows"]
	var L: Dictionary = st["levers"]
	var y: int = t["year"]
	var NI: float = t["NI"]

	var d_mg: float = prev["MG"] - prev["MG_prev"]
	var Rent: float = prev["Rent"] - p["rent_decay"] + p["kRentT"] * prev["Tech"] / prev["NI"] + p["kRentMG"] * d_mg / 100.0 + (b["RENT"] - prev["RENTch"])
	var KM: float = L["X"] / Rent
	var Vf: float = NI + (1.0 - L["q"]) * KM
	var V: float = NI + KM
	var S0: float = prev["Sub"] * (1.0 + p["sub_g"])
	var Sub: float = S0 * (1.0 - b["SUBCUT"])
	var ES: float = S0 - Sub
	var PC: float = b["COST"] * NI
	var released: float = t["trade"]["cons_released"]
	var C: float = L["c"] * Vf - ES - fl["goods_to_west"] - t["trade"]["cons_exported"] + released
	var H: float = L["h"] * Vf
	var Tech: float = L["q"] * KM
	var I: float = Vf * (1.0 - L["c"] - L["h"] - L["j"] - p["o"]) + ES - PC + Tech
	var iq: float = I / V
	var EI: float = minf(fl["firm_budget"], reg.mp("SELF", "max_share_of_investment") * maxf(0.0, I - Tech))
	st["modules"]["funds"] = float(st["modules"]["funds"]) + fl["firm_budget"] - EI
	var VG: float = prev["VG"] + p["vk"] * (p["iq_ref"] - iq) * 100.0 + p["v_drift"] - p["vMod"] * L["m"] * iq * 100.0

	# machines: domestic upgrades are installed centrally, or put into the reserve (lever r_mach)
	var Mod_all: float = L["m"] * (I - Tech - EI)
	var to_reserve: float = float(L.get("r_mach", 0.0)) * Mod_all
	var Mod: float = Mod_all - to_reserve
	st["stock"]["MACH"]["DOM"] = float(st["stock"]["MACH"]["DOM"]) + to_reserve
	var firm_upgrades: float = reg.mp("SELF", "upgrade_share") * EI * reg.mp("SELF", "upgrade_efficiency")
	var points: float = (p["kDom"] * (Mod + firm_upgrades) / NI * 100.0 + p["kWest"] * Tech / NI * 100.0) * (1.0 + b["MODEFF"]) + fl["knowhow"]
	var MG: float = Industry.install_modernisation(st, reg, points)

	var raw_boost: float = p["raw_supply_ls_per_pct"] * t["trade"]["raw_released"] / prev["NI"] * 100.0
	var LS: float = clampf(prev["LS"] + p["kj"] * (L["j"] - p["j_ref"]) * 100.0 - p["ls_decay"]
		- p["ls_wear"] * (prev["VG"] - p["VG0"]) / 10.0 - p["ls_imp"] * maxf(0.0, -L["X"])
		+ reg.series_value("logistics_shock", y) + b["LOG"] + raw_boost, 0.0, 100.0)

	# state budget
	var Rev: float = (p["tau"] + b["REV"]) * NI - fl["retained"] + fl["absorbed"] + released
	var Exp: float = Sub + p["sigma"] * NI + PC - reg.mp("SELF", "state_spending_relief") * fl["retained"]
	var Bal: float = Rev - Exp
	var KU: float = maxf(0.0, prev["KU"] * (1.0 - p["ku_abs"]) - Bal)

	# foreign debt (hard currency from deals repays debt; surplus goes to reserves)
	var hc: float = fl["hard_currency"]
	var Ex: float = p["s_ex"] * NI * Rent + hc + st["trade"]["year_vm_sales"]
	var D: float = prev["D"] * (1.0 + reg.series_value("interest_rate", y) + float(st.get("interest_extra", 0.0))) + L["X"] - hc
	if D < 0.0:
		st["accounts"]["vm_reserves"] = float(st["accounts"]["vm_reserves"]) - D
		D = 0.0

	var n := {"GO": t["GO"], "NI": NI, "MI": t["MI"], "Rent": Rent, "Sub": Sub, "VG": VG, "iq": iq, "Tech": Tech,
		"c": L["c"], "MG": MG, "MG_prev": prev["MG"], "LS": LS, "KU": KU, "RENTch": b["RENT"], "g": t["g"],
		"Bal": Bal, "Rev": Rev, "Exp": Exp, "C": C, "I": I, "H": H, "Ex": Ex, "D": D, "DQ": D / Ex,
		"hard_currency": hc, "firm_investment": EI, "machines_to_reserve": to_reserve, "growth_parts": t["parts"]}
	t["new"].merge(n, true)
