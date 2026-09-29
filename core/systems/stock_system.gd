extends RefCounted
## State stockpiles: machines (by origin), raw materials, consumer goods.
## All amounts in bn M of domestic value.


static func machines_total(st: Dictionary) -> float:
	var s := 0.0
	for o in st["stock"]["MACH"]:
		s += float(st["stock"]["MACH"][o])
	return s


## Order in which origins are used. "best" = highest quality first.
static func machine_order(reg, origin: String) -> Array:
	var origins: Dictionary = reg.goods["MACH"]["origins"]
	if origins.has(origin):
		return [origin]
	var keys := origins.keys()
	keys.sort_custom(func(a, b): return float(origins[a]["quality"]) > float(origins[b]["quality"]))
	if origin == "cheapest":
		keys.reverse()
	return keys


## Quality-weighted amount available for `amount` machines from `origin`, or -1 if not enough.
static func can_take_machines(st: Dictionary, reg, amount: float, origin: String) -> bool:
	var avail := 0.0
	for o in machine_order(reg, origin):
		avail += float(st["stock"]["MACH"][o])
	return avail + 1e-9 >= amount


## Removes machines and returns the quality-weighted amount (for upgrade effects).
static func take_machines(st: Dictionary, reg, amount: float, origin: String) -> float:
	var need := amount
	var weighted := 0.0
	for o in machine_order(reg, origin):
		var have: float = st["stock"]["MACH"][o]
		var used := minf(have, need)
		st["stock"]["MACH"][o] = have - used
		weighted += used * float(reg.goods["MACH"]["origins"][o]["quality"])
		need -= used
		if need <= 1e-12:
			break
	return weighted


static func add(st: Dictionary, good: String, amount: float, origin: String = "DOM") -> void:
	if good == "MACH":
		st["stock"]["MACH"][origin] = float(st["stock"]["MACH"][origin]) + amount
	else:
		st["stock"][good] = float(st["stock"][good]) + amount


static func has(st: Dictionary, good: String, amount: float) -> bool:
	if good == "MACH":
		return machines_total(st) + 1e-9 >= amount
	return float(st["stock"][good]) + 1e-9 >= amount


static func take(st: Dictionary, good: String, amount: float) -> void:
	if good == "MACH":
		var need := amount
		for o in st["stock"]["MACH"]:
			var used := minf(float(st["stock"]["MACH"][o]), need)
			st["stock"]["MACH"][o] = float(st["stock"]["MACH"][o]) - used
			need -= used
	else:
		st["stock"][good] = float(st["stock"][good]) - amount
