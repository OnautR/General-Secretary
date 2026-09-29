extends RefCounted
## Base class for structural decisions (modules).
## A module changes how the economy works, not just a number.
## At level 0 a module must have NO effect (keeps the historical calibration intact).
##
## Hooks, called by the game every year in this order:
##   apply_buffs(st, reg, t)  – before production: add to t["buffs"], update own state
##   flows(st, reg, t)        – after national income is known: add money/goods flows to t["flows"]
## Own state lives in st["modules"] (JSON-serialisable values only).

var key: String = ""


func level(st: Dictionary) -> int:
	return int(st["modules"]["level"][key])


func apply_buffs(_st: Dictionary, _reg, _t: Dictionary) -> void:
	pass


func flows(_st: Dictionary, _reg, _t: Dictionary) -> void:
	pass
