extends RefCounted
## Competing with the West (data/rivalry.json). The Federal Republic is a ghost opponent on its
## historical curve, and the GDR is always compared with it:
##   Scoreboard = national income and consumption per head as a share of the FRG, Olympic medals,
##                first German in space, the 1974 World Cup, the chip race.
##   Prestige   = historical curve + your offset (decays yearly, like Cold War tension). Only the
##                offset acts: satisfaction, negotiating power, Politbüro backing.
##   Sport      = funding level 0–3 (2 = historical) → athletes' strength (lags) → medals;
##                doping 0–2 (1 = State Plan 14.25) multiplies medals, escalation risks a scandal.
##   Olympics   = 1972, 1976, 1980 (Bonn boycotts), 1984 (the bloc boycotts unless you defy Moscow), 1988.
##   Chips      = microelectronics programme 0–3 (1 = historical, from 1977): progress → milestones;
##                earlier than history = prestige, later = loss; never before the West + copy_lag.
## Every effect is a deviation from the historical path, so default settings change nothing.

const Budget := preload("res://core/systems/budget_system.gd")
const KEYS := {"sport": 3, "doping": 2, "chips": 3}


static func init_state(st: Dictionary, reg) -> void:
	st["rivalry"] = {"sport": 2, "doping": 1, "chips": 1, "strength": 1.0, "offset": 0.0,
		"prestige": float(reg.rivalry["prestige_history"]["1971"]), "progress": 0.0, "chips_done": {},
		"games": {}, "attend": {}, "worldcup": "", "space_year": 0, "rolls": 0, "seed": 1949}


## Older saves: add the rivalry state and restore its integers.
static func fill_missing(st: Dictionary, reg) -> void:
	if not st.has("rivalry"): init_state(st, reg)
	var s: Dictionary = st["rivalry"]
	for k in KEYS: s[k] = int(s[k])
	s["space_year"] = int(s["space_year"]); s["rolls"] = int(s["rolls"]); s["seed"] = int(s["seed"])
	for y in s["chips_done"]: s["chips_done"][y] = int(s["chips_done"][y])


static func hist_prestige(reg, y: int) -> float:
	var h: Dictionary = reg.rivalry["prestige_history"]
	return float(h.get(str(y), h["1989"] if y > 1989 else h["1971"]))


static func _roll(st: Dictionary) -> float:
	var s: Dictionary = st["rivalry"]
	var r := RandomNumberGenerator.new()
	r.seed = hash("rivalry:%d:%d" % [int(s["seed"]), int(s["rolls"])])
	s["rolls"] = int(s["rolls"]) + 1
	return r.randf()


static func _games(reg, y: int) -> Dictionary:
	for g in reg.rivalry["olympics"]:
		if int(g["year"]) == y: return g
	return {}


## Does the GDR take part in the Games of year `y`? (1984: the bloc boycott, unless overridden)
static func attends(st: Dictionary, reg, y: int) -> bool:
	var g := _games(reg, y)
	if g.is_empty(): return false
	return bool(st["rivalry"]["attend"].get(str(y), not bool(g.get("gdr_boycott", false))))


## Medals the GDR can expect at the Games of year `y` with today's strength and doping.
static func expected_medals(st: Dictionary, reg, y: int) -> Dictionary:
	var g := _games(reg, y)
	if g.is_empty() or not attends(st, reg, y): return {"gold": 0, "total": 0}
	var base: Dictionary = g.get("potential", g["gdr"]) if bool(g.get("gdr_boycott", false)) else g["gdr"]
	var s: Dictionary = st["rivalry"]
	var f: float = float(s["strength"]) * float(reg.rivalry["doping"]["levels"][int(s["doping"])]["medals"])
	# gold medals react more strongly than the total: the margin at the top is thin
	return {"gold": int(round(float(base["gold"]) * pow(f, 1.6))), "total": int(round(float(base["total"]) * f))}


## Step 2 of the tick: programme costs and the prestige offset act on this year's buffs.
static func apply_buffs(st: Dictionary, reg, t: Dictionary) -> void:
	var rv: Dictionary = reg.rivalry
	var s: Dictionary = st["rivalry"]
	var b: Dictionary = t["buffs"]
	var sp: Dictionary = rv["sport"]["levels"][int(s["sport"])]
	b["COST"] += float(sp["COST"]); b["SAT"] += float(sp["SAT"])
	if int(t["year"]) >= int(rv["chips"]["start_year"]) or int(s["chips"]) != 1:
		b["COST"] += float(rv["chips"]["levels"][int(s["chips"])]["COST"])
	var off: float = s["offset"]
	var pr: Dictionary = rv["prestige"]
	b["SAT"] += off * float(pr["SAT_per_point"]); b["VK"] += off * float(pr["VK_per_point"]); b["PB"] += off * float(pr["PB_per_point"])


## After politics: athletes, Games, one-off moments, chip race, prestige, comparison with the FRG.
static func end_year(st: Dictionary, reg, t: Dictionary) -> void:
	var rv: Dictionary = reg.rivalry
	var s: Dictionary = st["rivalry"]
	var y: int = t["year"]
	var n: Dictionary = t["new"]
	var off: float = float(s["offset"]) * float(rv["prestige"]["offset_decay"])
	# athletes need years: strength moves toward the funding target
	var sp: Dictionary = rv["sport"]["levels"][int(s["sport"])]
	s["strength"] = float(s["strength"]) + float(rv["sport"]["strength_adjust"]) * (float(sp["target"]) - float(s["strength"]))
	off += _olympics(st, reg, t)
	off += _worldcup(st, reg, t)
	off += _space(st, reg, t)
	off += _chips(st, reg, t)
	s["offset"] = off
	s["prestige"] = clampf(hist_prestige(reg, y) + off, 0.0, 100.0)
	var cmp := comparison(reg, n, y)
	n.merge({"prestige": s["prestige"], "ni_vs_frg": cmp["ni"], "c_vs_frg": cmp["c"]}, true)


static func _olympics(st: Dictionary, reg, t: Dictionary) -> float:
	var rv: Dictionary = reg.rivalry
	var s: Dictionary = st["rivalry"]
	var y: int = t["year"]
	var g := _games(reg, y)
	if g.is_empty(): return 0.0
	var m := expected_medals(st, reg, y)
	var hist: Dictionary = g["gdr"]
	var off := 0.0
	var text := ""
	var kind := "good"
	if not attends(st, reg, y):
		text = "%s %d: the GDR stays away. The Federal Republic wins %d medals." % [g["city"], y, int(g["frg"]["total"])]
		kind = "info"
	else:
		if bool(g.get("gdr_boycott", false)): off += float(g.get("attend_offset", 0.0))
		# risks: escalated doping may be exposed, an overfunded elite may defect
		var dl: Dictionary = rv["doping"]["levels"][int(s["doping"])]
		var scandal := ""
		if float(dl["risk"]) > 0.0 and _roll(st) < float(dl["risk"]):
			var sc: Dictionary = rv["doping"]["scandal"]
			m["gold"] = int(round(m["gold"] * (1.0 - float(sc["medals_lost"])))); m["total"] = int(round(m["total"] * (1.0 - float(sc["medals_lost"]))))
			off += float(sc["offset"])
			t["buffs"]["VK"] += float(sc["VK"])
			scandal = " Doping scandal: a positive test is leaked to the Western press – medals are stripped."
		var sp: Dictionary = rv["sport"]["levels"][int(s["sport"])]
		if float(sp["defect"]) > 0.0 and _roll(st) < float(sp["defect"]):
			off += float(rv["doping"]["defection"]["offset"])
			scandal += " A star of the team defects to the West."
		# medals against what the GDR historically won (or could have won in a boycott year)
		var ref: float = maxf(1.0, float((g["potential"] if bool(g.get("gdr_boycott", false)) else hist)["total"]))
		off += (float(m["total"]) - ref) / ref * float(rv["medal_offset_per_share"])
		var frg: int = int(g["frg"]["total"])
		text = "%s %d: GDR %d medals (%d gold) – Federal Republic %s.%s" % [g["city"], y, m["total"], m["gold"],
			"boycotts the Games" if bool(g.get("frg_boycott", false)) else "%d (%d gold)" % [frg, int(g["frg"]["gold"])], scandal]
		if scandal != "" or (frg > 0 and int(m["total"]) < frg): kind = "bad"
	s["games"][str(y)] = {"gold": m["gold"], "total": m["total"], "attended": attends(st, reg, y)}
	t["events"].append({"type": "olympics", "kind": kind, "text": text})
	return off


static func _worldcup(st: Dictionary, reg, t: Dictionary) -> float:
	var wc: Dictionary = reg.rivalry["worldcup"]
	if int(t["year"]) != int(wc["year"]): return 0.0
	var s: Dictionary = st["rivalry"]
	var str_: float = s["strength"]
	if str_ < float(wc["need_strength"]):
		s["worldcup"] = "loss"
		t["events"].append({"type": "world_cup", "kind": "bad", "text": wc["loss"]})
		return float(wc["loss_offset"])
	s["worldcup"] = "great" if str_ >= float(wc["great_strength"]) else "win"
	t["events"].append({"type": "world_cup", "kind": "good", "text": wc["win"] + (" " + wc["great"] if s["worldcup"] == "great" else "")})
	return float(wc["great_offset"]) if s["worldcup"] == "great" else 0.0


static func _space(st: Dictionary, reg, t: Dictionary) -> float:
	var sp: Dictionary = reg.rivalry["space"]
	var s: Dictionary = st["rivalry"]
	var y: int = t["year"]
	if int(s["space_year"]) > 0 or y < int(sp["year"]): return 0.0
	# Moscow picks the Interkosmos cosmonaut by how much it trusts you
	if float(t["prev"]["MB"]) < float(sp["min_mb"]):
		if y == int(sp["year"]):
			t["events"].append({"type": "space", "kind": "bad", "text": sp["missed"]})
			return float(sp["miss_offset"])
		return 0.0
	s["space_year"] = y
	if y == int(sp["year"]):
		t["events"].append({"type": "space", "kind": "good", "text": sp["first"]})
		return 0.0
	t["events"].append({"type": "space", "kind": "good", "text": sp["late"] if y < int(sp["frg_year"]) else sp["after_west"]})
	return float(sp["late_offset"]) if y < int(sp["frg_year"]) else float(sp["late_offset"]) * 0.5


static func _chips(st: Dictionary, reg, t: Dictionary) -> float:
	var ch: Dictionary = reg.rivalry["chips"]
	var s: Dictionary = st["rivalry"]
	var y: int = t["year"]
	var lvl: int = s["chips"]
	if lvl == 1 and y < int(ch["start_year"]): return 0.0
	# the science budget speeds research up or slows it down
	var sci_ref: float = float(reg.setting("science")["default"])
	var sci: float = sqrt(maxf(0.0, Budget.share(st, "science")) / sci_ref) if sci_ref > 0.0 else 1.0
	s["progress"] = float(s["progress"]) + float(ch["levels"][lvl]["rate"]) * sci
	var off := 0.0
	for m in ch["milestones"]:
		var hy: int = int(m["hist_year"])
		if s["chips_done"].has(m["id"]):
			continue
		# copying needs something to copy: never before the West has had it for `copy_lag` years
		if float(s["progress"]) >= float(m["progress"]) and y >= int(m["west_year"]) + int(ch["copy_lag"]):
			s["chips_done"][m["id"]] = y
			var d: float = float(hy - y) * float(ch["offset_per_year"]) * float(m["weight"])
			off += d
			var lead := "on schedule" if y == hy else "%d year%s %s" % [absi(hy - y), "" if absi(hy - y) == 1 else "s", "ahead of history" if y < hy else "late"]
			t["events"].append({"type": "microelectronics", "kind": "good" if y <= hy else "bad",
				"text": "%s in production – %s; the West had it in %d." % [m["name"], lead, int(m["west_year"])] + (" " + m["text"] if m.has("text") else "")})
		elif y > hy:
			# every year behind the historical date hurts
			off -= float(ch["offset_per_year"]) * float(m["weight"]) * 0.5
	return off


## National income and consumption per head as a share of the Federal Republic.
static func comparison(reg, m: Dictionary, y: int) -> Dictionary:
	var c: Dictionary = reg.rivalry["comparison"]
	var frg := 1.0
	for yr in range(1971, y + 1): frg *= 1.0 + reg.series_value("west_growth", yr)
	var pop: float = maxf(0.1, float(m.get("Pop", 17.068)))
	var ni_idx: float = float(m.get("NI", 109.47)) / pop / (109.47 / 17.068)
	var c_idx: float = float(m.get("C", 0.0)) / pop / (reg.ep("c_ref") * 109.47 / 17.068)
	return {"ni": float(c["ni_per_head_1970"]) * ni_idx / frg, "c": float(c["consumption_per_head_1970"]) * c_idx / frg, "frg_index": frg}


static func set_level(st: Dictionary, key: String, level: int) -> Dictionary:
	if not KEYS.has(key): return {"ok": false, "error": "Unknown programme " + key}
	st["rivalry"][key] = clampi(level, 0, int(KEYS[key]))
	return {"ok": true}


static func set_attendance(st: Dictionary, reg, y: int, attend: bool) -> Dictionary:
	if _games(reg, y).is_empty(): return {"ok": false, "error": "No Olympic Games in %d" % y}
	if y <= int(st["year"]): return {"ok": false, "error": "These Games are over"}
	st["rivalry"]["attend"][str(y)] = attend
	return {"ok": true}


static func view(st: Dictionary, reg) -> Dictionary:
	var rv: Dictionary = reg.rivalry
	var s: Dictionary = st["rivalry"]
	var y: int = st["year"]
	var games := []
	var gdr_gold := 0; var frg_gold := 0
	for g in rv["olympics"]:
		var gy: int = int(g["year"])
		var res: Dictionary = s["games"].get(str(gy), {})
		var done := not res.is_empty()
		var gdr: Dictionary = {"gold": int(res["gold"]), "total": int(res["total"])} if done else expected_medals(st, reg, gy)
		if done: gdr_gold += int(gdr["gold"]); frg_gold += int(g["frg"]["gold"])
		games.append({"year": gy, "city": g["city"], "note": g["note"], "done": done, "attend": attends(st, reg, gy),
			"gdr": gdr, "frg": g["frg"], "frg_boycott": bool(g.get("frg_boycott", false)), "hist": g["gdr"],
			"bloc_boycott": bool(g.get("gdr_boycott", false))})
	var chips := []
	for m in rv["chips"]["milestones"]:
		chips.append({"id": m["id"], "name": m["name"], "progress": m["progress"], "hist_year": m["hist_year"], "west_year": m["west_year"],
			"done": int(s["chips_done"].get(m["id"], 0))})
	var last: Dictionary = st["macro"]
	var cmp := comparison(reg, last, y)
	return {"prestige": s["prestige"], "offset": s["offset"], "hist_prestige": hist_prestige(reg, y), "per_point": rv["prestige"], "sport": s["sport"], "doping": s["doping"],
		"chips": s["chips"], "strength": s["strength"], "progress": s["progress"], "sport_levels": rv["sport"]["levels"],
		"doping_levels": rv["doping"]["levels"], "chip_levels": rv["chips"]["levels"], "chip_start": rv["chips"]["start_year"],
		"games": games, "gold_gdr": gdr_gold, "gold_frg": frg_gold, "milestones": chips, "worldcup": s["worldcup"],
		"worldcup_year": rv["worldcup"]["year"], "space_year": s["space_year"], "space_frg_year": rv["space"]["frg_year"],
		"ni_vs_frg": cmp["ni"], "c_vs_frg": cmp["c"], "frg_index": cmp["frg_index"]}
