extends RefCounted
## Simple reforms: builds up each policy toward its set intensity (after its lag)
## and sums the effects into buff channels for this year.


static func level_to_intensity(reg, level: int) -> float:
	return float(reg.level_intensity[clampi(level, 0, 3)])


static func level_of(reg, intensity: float) -> int:
	for i in reg.level_intensity.size():
		if is_equal_approx(intensity, float(reg.level_intensity[i])):
			return i
	return -1


## Returns the channel sums for year y and updates build-up state.
static func update(st: Dictionary, reg, y: int) -> Dictionary:
	var buffs := {}
	for ch in reg.channels:
		buffs[ch] = 0.0
	var ps: Dictionary = st["policies"]
	for pol in reg.policies:
		var k: String = pol["key"]
		ps["log"][k][str(y)] = ps["intensity"][k]
		var src: float = float(ps["log"][k].get(str(y - int(pol["lag"])), 0.0))
		ps["effective"][k] = float(ps["effective"][k]) + float(pol["speed"]) * (src - float(ps["effective"][k]))
		for ch in pol["effects"]:
			buffs[ch] += float(ps["effective"][k]) * float(pol["effects"][ch])
	return buffs
