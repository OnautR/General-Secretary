extends "res://core/modules/module_base.gd"
## Gestattungsproduktion: part of industrial capacity produces for Western brands.
## Valutamark and know-how come in, goods leave the country.
## Level 3 includes prison labour and causes a scandal after a few years.

func _init() -> void:
	key = "GEST"


func apply_buffs(st: Dictionary, reg, _t: Dictionary) -> void:
	st["modules"]["scandal_VK"] = float(st["modules"]["scandal_VK"]) * reg.mp(key, "scandal_decay")


func flows(st: Dictionary, reg, t: Dictionary) -> void:
	var ms: Dictionary = st["modules"]
	var l := level(st)
	var cap: float = reg.mpl(key, "capacity", l)
	var goods: float = cap * t["NI"]
	var bonus: float = reg.mp(key, "prison_bonus") if l == 3 else 0.0
	t["flows"]["goods_to_west"] += goods
	t["flows"]["hard_currency"] += goods * reg.mp(key, "vm_per_mark") * (1.0 + bonus)
	t["flows"]["knowhow"] += cap * reg.mp(key, "knowhow_points_per_share")
	if l == 3:
		ms["exposure"] = float(ms["exposure"]) + 1.0
		if not ms["scandal"] and ms["exposure"] >= reg.mp(key, "scandal_after_years"):
			ms["scandal"] = true
			ms["scandal_VK"] = reg.mp(key, "scandal_VK")
			t["buffs"]["PB"] += reg.mp(key, "scandal_PB")
			t["buffs"]["LOY"] += reg.mp(key, "scandal_LOY")
			t["events"].append({"type": "scandal", "text": "Western press reports on prison labour in contract production."})
