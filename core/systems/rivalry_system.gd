extends RefCounted
## Competing with the West (data/rivalry.json). The Federal Republic is a ghost opponent on its
## historical curve. There is no prestige meter – every moment reaches the audience it really reached:
##   People      – the year's mood lifts with triumphs (Munich, Sparwasser, Jähn …) and sags with defeats.
##   West TV     – the consumption gap against the FRG scales the yearly pull of Western growth on
##                 expectations (SocietySystem); a triumph damps it for a year ("bread and circuses").
##   Bonn/West   – recognition 1971–75 (Basic Treaty, UN seat, USA, Helsinki) and doping scandals act on
##                 negotiating power.
##   Moscow      – Interkosmos, the megabit chip; the Moscow loyalists when Jähn is passed over.
##   Sport       – funding 0–3 (2 = historical) → athletes' strength (lags) → medals; doping 0–2
##                 (1 = State Plan 14.25), escalation risks a scandal (seeded RNG in state.rivalry).
##   Chips       – microelectronics 0–3 (1 = historical, from 1977) → milestones, never before the West.
## The year's results come as events (big moments with a ND / Bild front page) and as a Stasi mood
## report built from data/rivalry.json "reports". Switched off in calibration mode.

const Budget := preload("res://core/systems/budget_system.gd")
const KEYS := {"sport": 3, "doping": 2, "chips": 3}
const VALUES := ["Loy", "Z", "MB", "VK", "PB"]


static func init_state(st: Dictionary, reg) -> void:
	st["rivalry"] = {"sport": 2, "doping": 1, "chips": 1, "strength": 1.0, "progress": 0.0, "chips_done": {},
		"games": {}, "attend": {}, "worldcup": "", "space_year": 0, "rolls": 0, "seed": 1949, "tv_factor": 1.0, "circus": 0.0,
		"states": float(reg.rivalry["recognition"]["history"]["1970"]), "recognised": {}, "c_ratio": 0.0,
		"report": {}, "last_voices": []}


## Older saves: add missing rivalry fields and restore integers.
static func fill_missing(st: Dictionary, reg) -> void:
	var fresh := {}
	var tmp := {}
	init_state(tmp, reg); fresh = tmp["rivalry"]
	if not st.has("rivalry"): st["rivalry"] = fresh
	var s: Dictionary = st["rivalry"]
	for k in fresh:
		if not s.has(k): s[k] = fresh[k]
	for k in ["prestige", "offset"]: s.erase(k)
	for k in KEYS: s[k] = int(s[k])
	s["space_year"] = int(s["space_year"]); s["rolls"] = int(s["rolls"]); s["seed"] = int(s["seed"])
	for d in [s["chips_done"], s["recognised"]]:
		for k in d: d[k] = int(d[k])


static func _roll(st: Dictionary) -> float:
	var s: Dictionary = st["rivalry"]
	var r := RandomNumberGenerator.new()
	r.seed = hash("rivalry:%d:%d" % [int(s["seed"]), int(s["rolls"])])
	s["rolls"] = int(s["rolls"]) + 1
	return r.randf()


static func _series(d: Dictionary, y: int) -> float:
	var keys := d.keys(); keys.sort()
	if d.has(str(y)): return float(d[str(y)])
	return float(d[keys[-1]] if y > int(keys[-1]) else d[keys[0]])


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


## Adds an effect block to this year's values: Loy/Z/MB/VK/PB, faction discontent, climate of fear.
static func _apply(st: Dictionary, n: Dictionary, fx: Dictionary) -> void:
	for k in VALUES:
		if fx.has(k):
			var v: float = float(n.get(k, 0.0)) + float(fx[k])
			n[k] = v if k == "VK" else clampf(v, 0.0, 100.0)
	if not st.has("laws"): return
	for f in fx.get("faction", {}):
		var fs: Dictionary = st["laws"]["factions"].get(f, {})
		if not fs.is_empty(): fs["discontent"] = clampf(float(fs["discontent"]) + float(fx["faction"][f]), 0.0, 100.0)
	if fx.has("climate"): st["laws"]["climate"] = clampf(float(st["laws"]["climate"]) + float(fx["climate"]), 0.0, 100.0)


## Step 2 of the tick: programme costs and the recognition lead or lag act on this year's buffs.
static func apply_buffs(st: Dictionary, reg, t: Dictionary) -> void:
	var rv: Dictionary = reg.rivalry
	var s: Dictionary = st["rivalry"]
	var b: Dictionary = t["buffs"]
	var y: int = t["year"]
	var sp: Dictionary = rv["sport"]["levels"][int(s["sport"])]
	b["COST"] += float(sp["COST"]); b["SAT"] += float(sp["SAT"])
	if y >= int(rv["chips"]["start_year"]) or int(s["chips"]) != 1:
		b["COST"] += float(rv["chips"]["levels"][int(s["chips"])]["COST"])
	var rc: Dictionary = rv["recognition"]
	b["VK"] += (float(s["states"]) - _series(rc["history"], y - 1)) * float(rc["vk_per_state"])
	for m in rc["milestones"]:
		if not s["recognised"].has(m["id"]) and y > int(m["year"]): b["VK"] += float(m["late_vk"])


## After politics: athletes, Games, World Cup, space, chips, recognition, West TV, mood report.
static func end_year(st: Dictionary, reg, t: Dictionary) -> void:
	var rv: Dictionary = reg.rivalry
	var s: Dictionary = st["rivalry"]
	var y: int = t["year"]
	var n: Dictionary = t["new"]
	var ctx := {"year": y}
	# athletes need years: strength moves toward the funding target
	var sp: Dictionary = rv["sport"]["levels"][int(s["sport"])]
	s["strength"] = float(s["strength"]) + float(rv["sport"]["strength_adjust"]) * (float(sp["target"]) - float(s["strength"]))
	var circus := false
	circus = _olympics(st, reg, t, ctx) or circus
	circus = _worldcup(st, reg, t, ctx) or circus
	circus = _space(st, reg, t, ctx) or circus
	_chips(st, reg, t, ctx)
	_recognition(st, reg, t, ctx)
	# West German TV: the visible consumption gap scales next year's pull on expectations
	var cmp := comparison(reg, n, y)
	var c_prev: float = float(s["c_ratio"])
	s["c_ratio"] = cmp["c"]
	var tv: Dictionary = rv["tv"]
	var f: float = pow(float(tv["reference_share"]) / maxf(0.05, float(cmp["c"])), float(tv["exponent"]))
	s["circus"] = float(tv["circus_relief"]) if circus else 0.0
	s["tv_factor"] = clampf(f, 0.0, float(tv["max_factor"])) * (1.0 - float(s["circus"]))
	ctx["c_ratio"] = cmp["c"]
	ctx["c_ratio_falling"] = c_prev > 0.0 and float(cmp["c"]) < c_prev - 0.003
	ctx["c_ratio_rising"] = c_prev > 0.0 and float(cmp["c"]) > c_prev + 0.003
	_report(st, reg, t, ctx)
	n.merge({"ni_vs_frg": cmp["ni"], "c_vs_frg": cmp["c"], "states": s["states"]}, true)


static func _event(t: Dictionary, type: String, kind: String, text: String, papers: Array = []) -> void:
	var e := {"type": type, "kind": kind, "text": text}
	if papers.size() == 2: e["papers"] = {"nd": papers[0], "bild": papers[1]}
	t["events"].append(e)


## Returns true for a triumph over the West.
static func _olympics(st: Dictionary, reg, t: Dictionary, ctx: Dictionary) -> bool:
	var rv: Dictionary = reg.rivalry
	var s: Dictionary = st["rivalry"]
	var y: int = t["year"]
	var n: Dictionary = t["new"]
	var g := _games(reg, y)
	if g.is_empty(): return false
	var m := expected_medals(st, reg, y)
	var fx: Dictionary = rv["olympic_effects"]
	var frg: Dictionary = g["frg"]
	ctx["city"] = g["city"]; ctx["frg_gold"] = int(frg["gold"])
	var res := ""
	if not attends(st, reg, y):
		res = "stay_away"
		_event(t, "olympics", "info", "%s %d: the GDR stays away. The Federal Republic wins %d medals (%d gold)." % [g["city"], y, int(frg["total"]), int(frg["gold"])],
			_papers(rv, "stay_away", g, m))
	else:
		if bool(g.get("gdr_boycott", false)): ctx["olympics_defied"] = true
		# risks: escalated doping may be exposed, an overfunded elite may defect
		var dl: Dictionary = rv["doping"]["levels"][int(s["doping"])]
		var extra := ""
		if float(dl["risk"]) > 0.0 and _roll(st) < float(dl["risk"]):
			var sc: Dictionary = rv["doping"]["scandal"]
			m["gold"] = int(round(m["gold"] * (1.0 - float(sc["medals_lost"])))); m["total"] = int(round(m["total"] * (1.0 - float(sc["medals_lost"]))))
			_apply(st, n, sc["effects"])
			ctx["scandal"] = true
			extra = " Doping scandal: a positive test is leaked to the Western press – medals are stripped."
		if float(sp_level(st, reg)["defect"]) > 0.0 and _roll(st) < float(sp_level(st, reg)["defect"]):
			_apply(st, n, rv["doping"]["defection"]["effects"])
			ctx["defection"] = true
			extra += " A star of the team defects to the West."
		if bool(g.get("frg_boycott", false)): res = "frg_absent"
		elif int(m["total"]) > int(frg["total"]): res = "beat"
		else: res = "behind"
		_apply(st, n, fx[{"beat": "beat_frg", "behind": "behind_frg", "frg_absent": "frg_absent"}[res]])
		var frg_txt := "boycotts the Games" if res == "frg_absent" else "%d (%d gold)" % [int(frg["total"]), int(frg["gold"])]
		_event(t, "olympics", "bad" if res == "behind" or extra != "" else "good",
			"%s %d: GDR %d medals (%d gold) – Federal Republic %s.%s" % [g["city"], y, m["total"], m["gold"], frg_txt, extra],
			_papers(rv, "scandal" if ctx.has("scandal") else res, g, m))
	ctx["olympics"] = res; ctx["gold"] = m["gold"]
	s["games"][str(y)] = {"gold": m["gold"], "total": m["total"], "attended": attends(st, reg, y)}
	return res == "beat" and not ctx.has("scandal")


static func sp_level(st: Dictionary, reg) -> Dictionary:
	return reg.rivalry["sport"]["levels"][int(st["rivalry"]["sport"])]


static func _papers(rv: Dictionary, key: String, g: Dictionary, m: Dictionary) -> Array:
	var p: Array = rv["olympic_papers"].get(key, [])
	var out := []
	for h in p: out.append(str(h).format({"city": g["city"], "gold": m["gold"], "total": m["total"]}))
	return out


static func _worldcup(st: Dictionary, reg, t: Dictionary, ctx: Dictionary) -> bool:
	var wc: Dictionary = reg.rivalry["worldcup"]
	if int(t["year"]) != int(wc["year"]): return false
	var s: Dictionary = st["rivalry"]
	var strength: float = s["strength"]
	var res := "loss"
	if strength >= float(wc["great_strength"]): res = "great"
	elif strength >= float(wc["need_strength"]): res = "win"
	s["worldcup"] = res
	ctx["worldcup"] = "loss" if res == "loss" else "win"
	_apply(st, t["new"], wc["effects"][res])
	var txt: String = wc["loss"] if res == "loss" else wc["win"] + (" " + wc["great"] if res == "great" else "")
	_event(t, "world_cup", "bad" if res == "loss" else "good", txt, wc["papers"]["loss" if res == "loss" else "win"])
	return res != "loss"


static func _space(st: Dictionary, reg, t: Dictionary, ctx: Dictionary) -> bool:
	var sp: Dictionary = reg.rivalry["space"]
	var s: Dictionary = st["rivalry"]
	var y: int = t["year"]
	if int(s["space_year"]) > 0 or y < int(sp["year"]): return false
	# Moscow picks the Interkosmos cosmonaut by how much it trusts you
	if float(t["prev"]["MB"]) < float(sp["min_mb"]):
		if y == int(sp["year"]):
			_apply(st, t["new"], sp["effects"]["missed"])
			ctx["space"] = "missed"
			_event(t, "space", "bad", sp["missed"])
		return false
	s["space_year"] = y
	if y == int(sp["year"]):
		_apply(st, t["new"], sp["effects"]["first"])
		ctx["space"] = "first"
		_event(t, "space", "good", sp["first"], sp["papers"]["first"])
		return true
	_apply(st, t["new"], sp["effects"]["late"])
	ctx["space"] = "late"
	_event(t, "space", "good", sp["late"] if y < int(sp["frg_year"]) else sp["after_west"])
	return false


static func _chips(st: Dictionary, reg, t: Dictionary, ctx: Dictionary) -> void:
	var ch: Dictionary = reg.rivalry["chips"]
	var s: Dictionary = st["rivalry"]
	var y: int = t["year"]
	var lvl: int = s["chips"]
	if lvl == 1 and y < int(ch["start_year"]): return
	# the science budget speeds research up or slows it down
	var sci_ref: float = float(reg.setting("science")["default"])
	var sci: float = sqrt(maxf(0.0, Budget.share(st, "science")) / sci_ref) if sci_ref > 0.0 else 1.0
	s["progress"] = float(s["progress"]) + float(ch["levels"][lvl]["rate"]) * sci
	for m in ch["milestones"]:
		if s["chips_done"].has(m["id"]): continue
		# copying needs something to copy: never before the West has had it for `copy_lag` years
		if float(s["progress"]) < float(m["progress"]) or y < int(m["west_year"]) + int(ch["copy_lag"]): continue
		s["chips_done"][m["id"]] = y
		var hy: int = int(m["hist_year"])
		_apply(st, t["new"], ch["effects"])
		if m.has("effects"): _apply(st, t["new"], m["effects"])
		ctx["chip"] = m["name"]
		var lead := "on schedule" if y == hy else "%d year%s %s" % [absi(hy - y), "" if absi(hy - y) == 1 else "s", "ahead of history" if y < hy else "late"]
		_event(t, "microelectronics", "good" if y <= hy else "bad",
			"%s in production – %s; the West had it in %d." % [m["name"], lead, int(m["west_year"])] + (" " + m["text"] if m.has("text") else ""),
			m.get("papers", []))


## 1971–75: how fast the world recognises the GDR; milestones once their conditions hold.
static func _recognition(st: Dictionary, reg, t: Dictionary, ctx: Dictionary) -> void:
	var rc: Dictionary = reg.rivalry["recognition"]
	var s: Dictionary = st["rivalry"]
	var y: int = t["year"]
	var hist_new: float = _series(rc["history"], y) - _series(rc["history"], y - 1)
	if y <= int(rc["track_until"]):
		var pc: Dictionary = rc["pace"]
		var pace := 1.0 + float(pc["german_policy"].get(_ger(st), 0.0)) + float(pc["border"][int(st.get("coldwar", {}).get("border", 2))])
		if float(t["prev"]["MB"]) < float(pc["low_moscow"]["below"]): pace += float(pc["low_moscow"]["pace"])
		var munich: Dictionary = s["games"].get("1972", {})
		if not munich.is_empty():
			pace += (float(munich["total"]) - 66.0) / 66.0 * float(pc["munich_per_share"])
		s["states"] = float(s["states"]) + hist_new * maxf(0.0, pace)
	else:
		# the world gets used to the GDR: a lag closes slowly
		s["states"] = float(s["states"]) + hist_new
		s["states"] = float(s["states"]) + (_series(rc["history"], y) - float(s["states"])) * float(rc["catch_up"])
	for m in rc["milestones"]:
		if s["recognised"].has(m["id"]) or y < int(m["year"]): continue
		var rq: Dictionary = m["requires"]
		var ok := true
		if rq.has("not_german_policy") and _ger(st) == rq["not_german_policy"]: ok = false
		if rq.has("min_mb") and float(t["prev"]["MB"]) < float(rq["min_mb"]): ok = false
		if rq.has("done") and not s["recognised"].has(rq["done"]): ok = false
		if rq.has("min_states") and float(s["states"]) < float(rq["min_states"]): ok = false
		if ok:
			s["recognised"][m["id"]] = y
			_apply(st, t["new"], m["effects"])
			ctx["recognition"] = m["id"]
			_event(t, "recognition", "good", m["text"], m.get("papers", []))
		elif y == int(m["year"]) and m.has("waiting"):
			_event(t, "recognition", "bad", m["waiting"])


static func _ger(st: Dictionary) -> String:
	return str(st.get("principles", {}).get("current", {}).get("C_GER", "ABGR"))


## Stasi mood report: the voices whose conditions hold, highest priority first.
static func _report(st: Dictionary, reg, t: Dictionary, ctx: Dictionary) -> void:
	var cfg: Dictionary = reg.rivalry["reports"]
	var s: Dictionary = st["rivalry"]
	var n: Dictionary = t["new"]
	ctx["Z"] = float(n.get("Z", 50.0)); ctx["O"] = float(n.get("O", 0.0)); ctx["supply"] = float(n.get("LS", 60.0))
	ctx["housing_wait"] = float(n.get("WF", 0.0))
	var cands := []
	for tp in cfg["templates"]:
		# low-priority voices rest a year; a template without conditions is the fallback and always may speak
		if tp["id"] in s["last_voices"] and int(tp["priority"]) < 7 and not tp["when"].is_empty(): continue
		var ok := true
		for c in tp["when"]:
			var v = ctx.get(c["key"], null)
			if c.has("set"): ok = ok and _truthy(v) == bool(c["set"])
			elif c.has("is"): ok = ok and v != null and typeof(v) == typeof(c["is"]) and v == c["is"]
			elif c.has("lt"): ok = ok and v != null and float(v) < float(c["lt"])
			elif c.has("gt"): ok = ok and v != null and float(v) > float(c["gt"])
		if ok: cands.append([float(tp["priority"]) + _roll(st) * 0.5, tp])
	cands.sort_custom(func(a, b): return a[0] > b[0])
	var fmt := {"gold": ctx.get("gold", 0), "frg_gold": ctx.get("frg_gold", 0), "city": ctx.get("city", ""), "chip": ctx.get("chip", ""),
		"ratio": "%.0f %%" % (float(ctx.get("c_ratio", 0.0)) * 100.0), "year": t["year"]}
	var voices := []
	for i in mini(int(cfg["voices"]), cands.size()):
		var tp: Dictionary = cands[i][1]
		voices.append({"id": tp["id"], "who": tp["who"], "text": str(tp["text"]).format(fmt)})
	s["last_voices"] = voices.map(func(v): return v["id"])
	s["report"] = {"year": t["year"], "voices": voices}
	if not voices.is_empty():
		t["events"].append({"type": "mood_report", "kind": "info", "text": "%s: %s" % [voices[0]["who"], voices[0]["text"]]})


static func _truthy(v) -> bool:
	if v == null: return false
	if typeof(v) == TYPE_BOOL: return v
	if typeof(v) == TYPE_STRING: return v != ""
	return true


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


## Sport & science page: programmes, Games, chip milestones.
static func view(st: Dictionary, reg) -> Dictionary:
	var rv: Dictionary = reg.rivalry
	var s: Dictionary = st["rivalry"]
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
	return {"sport": s["sport"], "doping": s["doping"], "chips": s["chips"], "strength": s["strength"], "progress": s["progress"],
		"sport_levels": rv["sport"]["levels"], "doping_levels": rv["doping"]["levels"], "chip_levels": rv["chips"]["levels"],
		"chip_start": rv["chips"]["start_year"], "games": games, "gold_gdr": gdr_gold, "gold_frg": frg_gold, "milestones": chips,
		"worldcup": s["worldcup"], "worldcup_year": rv["worldcup"]["year"], "space_year": s["space_year"],
		"space_frg_year": rv["space"]["frg_year"], "tv_factor": s["tv_factor"]}


## The Federal Republic window (click on the FRG on the Europe map): comparison, government, relations, mood.
static func frg_view(st: Dictionary, reg) -> Dictionary:
	var rv: Dictionary = reg.rivalry
	var s: Dictionary = st["rivalry"]
	var y: int = int(st["year"]) + 1          # the year being played
	var m: Dictionary = st["macro"]
	var cmp := comparison(reg, m, y - 1)
	var gov := {}
	for g in rv["frg"]["governments"]:
		if y >= int(g["from"]): gov = g
	var rep := {}
	for r in rv["frg"]["representatives"]:
		if y >= int(r["from"]) and s["recognised"].has("basic_treaty"): rep = r
	var timeline := []
	for e in rv["frg"]["timeline"]:
		if int(e["year"]) <= y and (not e.has("requires") or s["recognised"].has(e["requires"])): timeline.append(e)
	var recog := []
	for mi in rv["recognition"]["milestones"]:
		recog.append({"id": mi["id"], "name": mi["name"], "year": mi["year"], "done": int(s["recognised"].get(mi["id"], 0))})
	var sv := view(st, reg)
	var chip := ""; var west_chip := ""
	for c in sv["milestones"]:
		if int(c["done"]) > 0: chip = "%s (%d)" % [c["name"], int(c["done"])]
		if int(c["west_year"]) < y: west_chip = "%s (%d)" % [c["name"], int(c["west_year"])]
	var last := {}
	for g in sv["games"]:
		if g["done"]: last = g
	return {"year": y, "pop_gdr": float(m.get("Pop", 17.068)), "pop_frg": _series(rv["frg"]["population"], y - 1),
		"ni_vs_frg": cmp["ni"], "c_vs_frg": cmp["c"], "g_gdr": float(m.get("g", 0.0)), "g_frg": reg.series_value("west_growth", y - 1),
		"emigration": float(m.get("O", 0.0)), "tv_factor": s["tv_factor"], "circus": s["circus"],
		"gold_gdr": sv["gold_gdr"], "gold_frg": sv["gold_frg"], "last_games": last, "worldcup": s["worldcup"],
		"space_year": s["space_year"], "space_frg_year": rv["space"]["frg_year"], "chip": chip, "west_chip": west_chip,
		"states": s["states"], "states_hist": _series(rv["recognition"]["history"], y - 1), "recognition": recog,
		"government": gov, "representatives": rep, "timeline": timeline, "german_policy": _ger(st),
		"tension": float(st.get("coldwar", {}).get("tension", 50.0)), "VK": float(m.get("VK", 0.0)), "debt": float(m.get("D", 0.0)),
		"report": s["report"]}
