extends "res://core/modules/module_base.gd"
## Re-export of Soviet oil: refine cheap Soviet oil and sell products in the West.
## Earnings follow the world price gap; lignite replaces oil at home.
## If Moscow relations fall too low, Moscow cuts deliveries for good.

func _init() -> void:
	key = "OIL"


func apply_buffs(st: Dictionary, reg, t: Dictionary) -> void:
	var ms: Dictionary = st["modules"]
	var share: float = reg.mpl(key, "share", level(st))
	var b: Dictionary = t["buffs"]
	if share > 0.0:
		b["MI"] += share * reg.mp(key, "MI_per_share")
		b["LOG"] += share * reg.mp(key, "LOG_per_share")
		b["MB"] += share * reg.mp(key, "MB_per_share")
		ms["environment"] = maxf(0.0, float(ms["environment"]) + share * reg.mp(key, "env_per_share"))
	if ms["oil_cut"]:
		b["MI"] += reg.mp(key, "cut_MI")


func flows(st: Dictionary, reg, t: Dictionary) -> void:
	var ms: Dictionary = st["modules"]
	var share: float = reg.mpl(key, "share", level(st))
	if share > 0.0 and not ms["oil_cut"] and float(st["macro"]["MB"]) < reg.mp(key, "moscow_cut_below"):
		ms["oil_cut"] = true
		t["buffs"]["LOG"] += reg.mp(key, "cut_LOG")
		t["events"].append({"type": "oil_cut", "text": "Moscow cuts oil deliveries – the re-export margin is gone."})
	var margin: float = reg.series_value("oil_margin", t["year"]) * (reg.mp(key, "cut_margin_factor") if ms["oil_cut"] else 1.0)
	t["flows"]["hard_currency"] += share * reg.mp(key, "vm_full_export") * margin
