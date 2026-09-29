extends "res://core/modules/module_base.gd"
## Private & semi-state firms (1972 decision). The sector's share of output is a state:
## level 0 nationalises it (historical), 1 tolerates it (slow decline),
## 2–3 let it grow with licences (Hungarian model).

func _init() -> void:
	key = "MIT"


func apply_buffs(st: Dictionary, reg, t: Dictionary) -> void:
	var ms: Dictionary = st["modules"]
	var l := level(st)
	var share: float = ms["private_share"]
	if l == 0:
		share = 0.0
	elif l == 1:
		share *= reg.mp(key, "tolerate_decay")
	else:
		share = minf(reg.mpl(key, "cap", l), share + reg.mpl(key, "growth", l))
	ms["private_share"] = share
	var b: Dictionary = t["buffs"]
	b["UTIL"] += share * reg.mp(key, "productivity_premium")
	b["SUPPLY"] += share * reg.mp(key, "supply_per_share")
	b["LOG"] += share * reg.mp(key, "log_per_share")
	b["REV"] += share * reg.mp(key, "revenue_per_share")
	b["SAT"] += share * reg.mp(key, "sat_per_share")
	b["PB"] += share * reg.mp(key, "PB_per_share")
	b["MB"] += share * reg.mp(key, "MB_per_share")
