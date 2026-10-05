extends RefCounted
## Plan fulfilment, Politbüro backing, Moscow relations, negotiating power, status.

const Plan := preload("res://core/systems/plan_system.gd")

const FAIL_STATES := ["Credit freeze", "Unrest", "Ousted", "Soviet intervention", "German unification"]


static func update(st: Dictionary, reg, t: Dictionary) -> void:
	var p: Dictionary = reg.params
	var prev: Dictionary = t["prev"]
	var b: Dictionary = t["buffs"]
	var n: Dictionary = t["new"]
	var y: int = t["year"]
	var DQ: float = n["DQ"]
	var PE: float = n["NI"] / (109.47 * Plan.factor(st, reg, float(y)))
	var PB: float = clampf(prev["PB"] + p["pb_plan"] * (PE - 1.0) * 100.0 + p["pb_Z"] * (n["Z"] - 50.0) / 10.0
		- p["pb_D"] * maxf(0.0, DQ - 1.0) + b["PB"] + p["pb_mean"] * (p["pb_base"] - prev["PB"]), 0.0, 100.0)
	var rgw_deficit: float = maxf(0.0, -float(st["accounts"]["rgw_balance"]) - p["rgw_tolerance"])
	var MB: float = prev["MB"] + p["mb_mean"] * (p["mb_base"] - prev["MB"]) - p["mb_D"] * maxf(0.0, DQ - p["mb_dq"]) + b["MB"] - p["mb_rgw"] * rgw_deficit
	var VK: float = p["vk_base"] + p["vk_LL"] * (n["LL"] - n["E"]) + p["vk_g"] * (n["g"] - p["vk_gref"]) * 100.0 \
		- p["vk_O"] * (n["O"] - p["vk_Oref"]) / 1000.0 - p["vk_D"] * maxf(0.0, DQ - 1.0) + b["VK"] + float(st["modules"]["scandal_VK"])
	var zk: float = p["zkrit"] + b["THR"]
	var status := "OK"
	if DQ >= p["dq_krit"]: status = "Credit freeze"
	elif n["Z"] < zk: status = "Unrest"
	elif PB < p["pbkrit"]: status = "Ousted"
	elif DQ >= p["dq_warn"] or n["Z"] < zk + p["warn_m"] or PB < p["pbkrit"] + p["warn_m"]: status = "Warning"
	if str(st.get("laws", {}).get("rival", {}).get("outcome", "")) == "ousted": status = "Ousted"   # the rival's motion passed
	n.merge({"PE": PE, "PB": PB, "MB": MB, "VK": VK, "unrest_threshold": zk, "status": status}, true)
