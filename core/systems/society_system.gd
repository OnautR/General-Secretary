extends RefCounted
## Population, housing, living conditions, expectations, satisfaction, loyalty, emigration.


static func update(st: Dictionary, reg, t: Dictionary) -> void:
	var p: Dictionary = reg.params
	var prev: Dictionary = t["prev"]
	var b: Dictionary = t["buffs"]
	var n: Dictionary = t["new"]
	var y: int = t["year"]
	var Pp: float = prev["Pop"] + reg.series_value("natural_pop_change_k", y) / 1000.0
	var W: float = n["H"] * p["w_share"] * p["w_eff0"] * pow(1.0 + p["learn"], y - 1971) + float(n.get("flats_extra", 0.0))
	var WF: float = maxf(0.0, prev["WF"] + p["need"] - W)
	var KI: float = (n["C"] * (1.0 + b["SUPPLY"]) / Pp) / prev["C70_per_head"] * 100.0
	var WI: float = 100.0 + 100.0 * (p["WF0"] - WF) / p["WF0"]
	var LL: float = p["wK"] * KI + (1.0 - p["wK"]) * WI
	# West German TV: Western growth pulls expectations up, more so the wider the visible gap (RivalrySystem)
	var tv: float = p["tv"] * float(st.get("rivalry", {}).get("tv_factor", 1.0))
	var E: float = prev["E"] + p["lam"] * (prev["LL"] - prev["E"]) + prev["E"] * reg.series_value("west_growth", y) * tv + p["e_prom"] + b["EXP"]
	# a fall in consumption per head is felt at once (beyond the slow living-conditions index)
	var cph_prev: float = float(prev["C"]) / float(prev["Pop"])
	var cut: float = maxf(0.0, cph_prev - n["C"] / Pp) / maxf(cph_prev, 1e-9)
	var Z: float = clampf(50.0 + p["kZ"] * (LL - E) - reg.ep("zCut") * cut * 100.0
		- p["zLS"] * maxf(0.0, p["LS_thr"] - n["LS"]) / 10.0 - p["zKU"] * n["KU"] / n["NI"] * 100.0
		- p["zENV"] * maxf(0.0, 50.0 - float(st["modules"]["environment"])) / 10.0 + b["SAT"], 0.0, 100.0)
	var Loy: float = clampf(prev["Loy"] + p["loy_adj"] * (Z - prev["Loy"]) + b["LOY"], 0.0, 100.0)
	var O: float = p["O0"] * exp(-p["kO"] * (Z - 50.0) / 10.0) * (1.0 + b["EMIG"])
	n.merge({"Pop": Pp - O / 1e6, "W": W, "WF": WF, "LL": LL, "E": E, "Z": Z, "Loy": Loy, "O": O,
		"C70_per_head": prev["C70_per_head"]}, true)
