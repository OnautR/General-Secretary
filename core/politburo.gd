extends RefCounted
## Politbüro: factions vote on policy changes.
## Current use: shows expected support in the UI. With params.politburo_gate = true
## a change only passes with a majority of seats.
## Extension point for the later Politbüro feature: add faction relations, personnel,
## deals and sessions here; the Game only calls support() and passes().


static func support(st: Dictionary, reg, kind: String, from_level: int, to_level: int) -> Dictionary:
	var pb: Dictionary = reg.politburo
	var step := to_level - from_level
	var mood: float = (float(st["macro"]["PB"]) - 50.0) * float(pb["backing_weight"])
	var seats_for := 0
	var seats_total := 0
	var factions := []
	for f in pb["factions"]:
		var stance: float = float(f["stance"].get(kind, 0))
		var score: float = stance * step + mood
		if f["id"] == "MOS":
			score += (float(st["macro"]["MB"]) - 50.0) * float(pb["moscow_weight"])
		var yes := score > 0.0 or step == 0
		seats_total += int(f["seats"])
		if yes:
			seats_for += int(f["seats"])
		factions.append({"id": f["id"], "name": f["name"], "seats": f["seats"], "for": yes, "score": score})
	return {"for": seats_for, "total": seats_total, "share": float(seats_for) / seats_total, "factions": factions}


static func passes(st: Dictionary, reg, kind: String, from_level: int, to_level: int) -> bool:
	if not bool(reg.params.get("politburo_gate", false)):
		return true
	return support(st, reg, kind, from_level, to_level)["share"] >= 0.5
