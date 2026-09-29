extends "res://core/modules/module_base.gd"
## Eigenerwirtschaftung der Mittel (NÖS 1963–70): enterprises keep part of their
## profit in their own funds and invest it themselves, mostly in machine upgrades.
## The state loses revenue and control over investment; coordination suffers.

func _init() -> void:
	key = "SELF"


func apply_buffs(st: Dictionary, reg, t: Dictionary) -> void:
	var l := level(st)
	if l == 0:
		return
	var b: Dictionary = t["buffs"]
	b["TFP"] += reg.mp(key, "TFP") * l
	b["MI"] += reg.mp(key, "MI") * l
	b["PB"] += reg.mp(key, "PB") * l
	b["MB"] += reg.mp(key, "MB") * l
	b["LOG"] += reg.mp(key, "LOG_from_level2") * maxi(0, l - 1)


func flows(st: Dictionary, reg, t: Dictionary) -> void:
	var ms: Dictionary = st["modules"]
	var retained: float = reg.mpl(key, "retain", level(st)) * reg.params["tau"] * t["NI"]
	ms["funds"] = float(ms["funds"]) + retained
	var budget: float = reg.mp(key, "spend_rate") * float(ms["funds"])
	ms["funds"] = float(ms["funds"]) - budget
	t["flows"]["retained"] += retained
	t["flows"]["firm_budget"] += budget
