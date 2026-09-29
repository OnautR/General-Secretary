extends "res://core/modules/module_base.gd"
## Exquisit & Delikat: scarce goods sold at premium prices soak up
## the purchasing-power overhang into the state budget. Feels unfair.

func _init() -> void:
	key = "EXQ"


func apply_buffs(st: Dictionary, reg, t: Dictionary) -> void:
	var share: float = reg.mpl(key, "share", level(st))
	t["buffs"]["SAT"] += share * reg.mp(key, "SAT_per_share")
	t["buffs"]["LOY"] += share * reg.mp(key, "LOY_per_share")


func flows(st: Dictionary, reg, t: Dictionary) -> void:
	var share: float = reg.mpl(key, "share", level(st))
	t["flows"]["absorbed"] += share * float(st["macro"]["C"]) * reg.mp(key, "price_premium")
