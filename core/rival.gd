extends RefCounted
## The rival in the Politbüro: a comrade who wants your chair. Owned by Politics (core/politics.gd).
##
## Who rises depends on what you do. Four archetypes (data/rival.json) feed on different failures:
##   Guardian    (security, ideologues) – reforms, Western debt, unrest
##   Modernizer  (economists)           – a plan behind, slow growth, shortages
##   Moscow's Man (Moscow loyalists)    – cool Moscow relations, Western credit; Moscow protects him
##   Tribune     (ideologues, young)    – grumbling, living standard below expectations
## Grudges (defeated bills, broken pledges, ignored demands, laws against a faction's line, purges)
## fill each faction's pool; from 1973 the archetype with the most pressure behind it produces a rival
## (by 1975 at the latest). A fallen rival can be followed by another one after a few years.
##
## Monthly: his power (0–100) grows with what feeds him and his conspirators, shrinks with your backing;
## he recruits members (low loyalty, enemies, his faction); he makes moves (events). Conspirators vote
## against your bills. At 100 he moves for your "retirement for health reasons" at the next session:
## a Politbüro vote – lose it and you are ousted, win it and he falls.
##
## Counter-moves: Stasi watch (exact picture, maybe a file), kompromat, win back a conspirator,
## send him abroad (while weak), name him your heir (stops the plot, costs backing every year),
## strike first (a vote to expel him), rally your cadres (when he moves).
##
## State: game.state["laws"]["rival"] (JSON-safe; rolls go through Politics.roll()).

const Registry := preload("res://core/registry.gd")
const Principles := preload("res://core/systems/principle_system.gd")
const ACTIONS := ["watch", "kompromat", "send_abroad", "heir", "purge", "rally"]
const ACTION_NAMES := {"watch": "Stasi watch", "kompromat": "Kompromat", "win_back": "Win back", "send_abroad": "Send him abroad",
	"heir": "Name him your heir", "purge": "Strike first", "rally": "Rally your cadres"}
const ACTION_TEXT := {
	"watch": "Mielke's men follow him for a year: his exact power, every conspirator – and perhaps a file.",
	"kompromat": "Put the file on the table. His power collapses and his circle scatters – unless his faction closes ranks.",
	"send_abroad": "A post far away – an embassy, a Party school. Only while he is still weak, and not if Moscow protects him.",
	"heir": "Name him your designated successor. The plotting stops and his men stop voting against you – but the court turns to him, and if you weaken he stops waiting.",
	"purge": "A motion in the Politbüro to expel him. Members who are loyal to you (and not his) vote with you. If it fails, everyone knows where they stand – and he grows stronger.",
	"rally": "When he moves against you: wavering members are reminded who signs their dacha leases."}

var pol                 # Politics
var cfg: Dictionary     # data/rival.json
var p: Dictionary       # tuning


func _init(politics) -> void:
	pol = politics
	cfg = Registry.load_json("res://data/rival.json")
	p = cfg["params"]


func st() -> Dictionary:
	var laws: Dictionary = pol.st()
	if not laws.has("rival"): laws["rival"] = _fresh()
	return laws["rival"]


func _fresh() -> Dictionary:
	var pools := {}
	for f in pol.cfg["factions"]: pools[f] = 0.0
	return {"active": false, "id": "", "arch": "", "name": "", "office": "", "power": 0.0, "supporters": [], "known": [],
		"watch_until": -1, "since": 0, "pools": pools, "moves": [], "showdown": -1, "heir": false, "fallen": [],
		"cooldown_until": 0, "outcome": "", "seen": [], "quiet": 0, "tried": {}, "rallied": false, "names_used": []}


func active() -> bool: return bool(st()["active"])
func ousted() -> bool: return st()["outcome"] == "ousted"
func rival_id() -> String: return str(st()["id"]) if active() else ""
func power() -> float: return float(st()["power"])
func watched() -> bool: return int(st()["watch_until"]) > pol.now()
func showdown_pending() -> bool: return active() and int(st()["showdown"]) >= 0
func year() -> int: return pol.game.year() + 1


func arch(id: String = "") -> Dictionary:
	if id == "": id = str(st()["arch"])
	for a in cfg["archetypes"]:
		if a["id"] == id: return a
	return {}


## "Youth & FDJ chief" → "youth & FDJ chief" (for running text).
func office_text() -> String:
	var o: String = st()["office"]
	return o.left(1).to_lower() + o.substr(1)


func is_supporter(id: String) -> bool: return active() and id in st()["supporters"]
func is_known(id: String) -> bool: return active() and id in st()["known"]
func loyalty(id: String) -> float: return float(pol.st()["members"][id]["loyalty"])


func _move(text: String) -> void:
	var s := st()
	s["moves"].append("%s: %s" % [pol.date_text(pol.now()), text])
	if s["moves"].size() > 60: s["moves"] = s["moves"].slice(-60)


func _news(title: String, text: String, kind: String = "bad") -> void:
	pol.news.append([title, text, kind, "rival"])
	pol.note("%s – %s" % [title, text])


# ======================= what feeds him =======================
## Latest weekly estimate (or last year-end); backing and Moscow are live values.
func _stat(k: String) -> float:
	if k in ["PB", "MB"]: return float(pol.game.macro().get(k, 0.0))
	var w: Array = pol.game.weekly()
	if w.size() > 0 and w[-1].has(k): return float(w[-1][k])
	return float(pol.game.macro().get(k, 0.0))


## Reforms in force: reform policies at level ≥ 1 and liberal core-law options.
func reforms() -> int:
	var n := 0
	for k in pol.game.reg.coldwar["intervention"]["reform_policies"]:
		if pol.game.policy_level(k) >= 1: n += 1
	for c in pol.game.reg.principles["categories"]:
		if c["id"] in p.get("liberal_categories", []) and float(pol.core_option(c["id"], Principles.index_of(pol.game.state, pol.game.reg, c["id"]))["pos"]) > 0.0:
			n += 1
	return n


func _feed(f: Dictionary) -> float:
	var pw := float(f["power"])
	if f.has("stat"):
		var v := _stat(f["stat"])
		return pw if (v < float(f["value"]) if f["op"] == "<" else v > float(f["value"])) else 0.0
	match str(f.get("special", "")):
		"warning": return pw if str(pol.game.macro()["status"]) != "OK" else 0.0
		"reforms": return pw * reforms()
		"reforms_pre_gorbachev":
			return pw * reforms() if year() < int(pol.game.reg.coldwar["intervention"]["gorbachev_year"]) else 0.0
		"climate_below": return pw if float(pol.st()["climate"]) < float(f["value"]) else 0.0
		"shortage":
			for r in pol.game.state["resources"]["last"].values():
				if float(r.get("shortage", 0.0)) > 1e-9: return pw
			return 0.0
		"promises": return pw if _stat("LL") < _stat("E") else 0.0
	return 0.0


func _feed_text(f: Dictionary) -> String:
	var t: String = f["text"]
	return t % reforms() if t.contains("%d") else t


## Active feeds of an archetype (with the common ones): [[text, power per month]].
func feeds(a: Dictionary) -> Array:
	var out := []
	for f in cfg["common_feeds"] + a["feeds"]:
		var v := _feed(f)
		if v > 0.0: out.append([_feed_text(f), v])
	return out


## Everything that moves his power this month: [[text, value]].
func breakdown() -> Array:
	var s := st()
	var out := [["Ambition", float(p["ambition"])]]
	out.append_array(feeds(arch()))
	if s["supporters"].size() > 0:
		out.append(["%d conspirator%s" % [s["supporters"].size(), "" if s["supporters"].size() == 1 else "s"], float(p["supporter_power"]) * s["supporters"].size()])
	var pb := _stat("PB")
	if pb > float(p["backing_defence_from"]):
		out.append(["Your backing holds him down", -(pb - float(p["backing_defence_from"])) * float(p["backing_defence"])])
	return out


func monthly_delta() -> float:
	var d := 0.0
	for r in breakdown(): d += float(r[1])
	return d


## How much pressure stands behind an archetype before anyone has risen: feeds (half a year) + grudges.
func emerge_score(a: Dictionary) -> float:
	var sc := 0.0
	for f in feeds(a): sc += float(f[1]) * 6.0
	for f in a["factions"]: sc += float(st()["pools"].get(f, 0.0))
	return sc


## A grudge against you (a defeated bill, a broken pledge …). Faction "" = general weakness.
func grudge(f: String, amount: float) -> void:
	var s := st()
	if f == "":
		for k in s["pools"]: s["pools"][k] = float(s["pools"][k]) + amount * 0.5
	elif s["pools"].has(f):
		s["pools"][f] = float(s["pools"][f]) + amount
	if not active() or s["heir"]: return
	var share := 1.0 if f == "" or f in arch()["factions"] else float(p["other_faction_share"])
	_add_power(amount * share)


func _add_power(v: float) -> void:
	var s := st()
	s["power"] = clampf(float(s["power"]) + v, 0.0, 100.0)
	if float(s["power"]) >= float(p["showdown_power"]) and int(s["showdown"]) < 0 and not s["heir"] and active():
		_schedule_showdown()


# ======================= daily / monthly / yearly =======================
func on_day() -> void:
	var s := st()
	if ousted(): return
	if active() and int(s["showdown"]) >= 0 and pol.now() >= int(s["showdown"]):
		_showdown(); return
	if pol.now() % int(p["check_every"]) != 0: return
	if active(): _month()
	else: _maybe_emerge()


func new_year() -> void:
	var s := st()
	for f in s["pools"]: s["pools"][f] = float(s["pools"][f]) * float(p["pool_decay"])
	if active() and s["heir"]:
		pol.game.state["macro"]["PB"] = float(pol.game.state["macro"]["PB"]) - float(p["heir_backing_per_year"])


func _maybe_emerge() -> void:
	var s := st()
	if year() < int(p["emerge_year"]) or year() < int(s["cooldown_until"]): return
	var best := {}
	var best_sc := -1.0
	for a in cfg["archetypes"]:
		var sc: float = emerge_score(a) + pol.roll() * float(p["emerge_noise"])
		if sc > best_sc: best_sc = sc; best = a
	var forced: bool = s["fallen"].is_empty() and year() >= int(p["force_year"])
	if best_sc < float(p["emerge_score"]) and not forced: return
	var id := _candidate(best)
	if id != "": _emerge(best, id, best_sc)


## The most ambitious member of the archetype's factions (never a real person, never a fresh successor).
func _candidate(a: Dictionary) -> String:
	var pick := ""
	var top := -1e9
	for m in pol.cfg["members"]:
		var id: String = m["id"]
		var ms: Dictionary = pol.st()["members"][id]
		if not m["faction"] in a["factions"] or bool(m["real"]) or ms.has("successor") or ms.has("persona"): continue
		var sc: float = 60.0 - float(ms["loyalty"]) + (40.0 if ms["enemy"] else 0.0) + pol.roll() * 20.0
		for t in pol.member_def(id)["traits"]:
			if t in a.get("prefer_traits", []): sc += 12.0
		if sc > top: top = sc; pick = id
	return pick


func _emerge(a: Dictionary, id: String, score: float) -> void:
	var s := st()
	var office: String = pol.member_name(id)
	var name := _pick_name()
	s.merge({"active": true, "id": id, "arch": a["id"], "name": name, "office": office, "since": year(), "supporters": [], "known": [],
		"power": clampf(float(p["power_start"]) + score * 0.5, 0.0, float(p["power_start_max"])), "showdown": -1, "heir": false,
		"seen": [], "quiet": 0, "tried": {}, "rallied": false, "appealed": false, "watch_until": -1, "outcome": ""}, true)
	s["names_used"].append(name)
	pol.st()["members"][id]["persona"] = {"name": name}
	_move("%s, %s, rises – %s" % [name, office_text(), a["epithet"]])
	_news("A rival rises", "%s (%s) – %s" % [name, office, a["name"]])
	_push(_event("rival_rises"))


func _pick_name() -> String:
	var free := []
	for n in cfg["names"]:
		if not n in st()["names_used"]: free.append(n)
	if free.is_empty(): free = cfg["names"].duplicate()
	return free[mini(free.size() - 1, int(pol.roll() * free.size()))]


func _month() -> void:
	var s := st()
	if s["heir"]:
		if _stat("PB") < float(p["heir_break_backing"]) or loyalty(s["id"]) < float(p["heir_break_loyalty"]):
			s["heir"] = false
			s["power"] = maxf(float(s["power"]), float(p["heir_break_power"]))
			_move("the heir stops waiting")
			_news("Your heir turns on you", "%s no longer wants to wait for your retirement" % s["name"])
		elif pol.roll() < float(p["event_chance"]) * 0.25:
			_maybe_event()
		return
	_add_power(monthly_delta())
	if not active() or int(s["showdown"]) >= 0: return
	_recruit()
	_defections()
	if float(s["power"]) <= 0.0:
		s["quiet"] = int(s["quiet"]) + 1
		if int(s["quiet"]) >= int(p["give_up_months"]):
			_news("Your rival gives up", "%s has stopped gathering supporters" % s["name"], "good")
			_end("gave up", false)
			return
	else:
		s["quiet"] = 0
	if pol.roll() < float(p["event_chance"]): _maybe_event()


func _recruit_weight(id: String) -> float:
	var s := st()
	var ms: Dictionary = pol.st()["members"][id]
	var md: Dictionary = pol.member_def(id)
	var w := float(p["recruit_loyalty_max"]) - float(ms["loyalty"])
	if ms["enemy"]: w += 25.0
	if md["faction"] == pol.member_def(s["id"])["faction"]: w += 15.0
	if pol.faction_leader(md["faction"]) in s["supporters"]: w += 10.0
	for t in md["traits"]:
		if t in ["ambitious", "vindictive", "independent"]: w += 8.0
		if t == "loyal_follower": w -= 15.0
	return w


func _recruit() -> void:
	var s := st()
	var ch := float(p["recruit_base"]) + float(p["recruit_per_power"]) * float(s["power"]) + float(p["recruit_per_climate"]) * float(pol.st()["climate"])
	if pol.roll() >= ch: return
	_recruit_one()


func _recruit_one() -> void:
	var s := st()
	var pick := ""
	var top := 0.0
	for m in pol.cfg["members"]:
		var id: String = m["id"]
		if m["faction"] == "LEADER" or id == s["id"] or id in s["supporters"]: continue
		var w := _recruit_weight(id)
		if w <= 0.0: continue
		w *= 0.5 + pol.roll()
		if w > top: top = w; pick = id
	if pick == "": return
	s["supporters"].append(pick)
	if watched():
		s["known"].append(pick)
		_move("%s joins the conspiracy" % pol.member_name(pick))
		_news("A new conspirator", "%s has joined %s" % [pol.member_name(pick), s["name"]])


func _drop(id: String) -> void:
	var s := st()
	s["supporters"].erase(id)
	s["known"].erase(id)


## Conspirators who have grown loyal to you leave him.
func _defections() -> void:
	var s := st()
	for id in s["supporters"].duplicate():
		if loyalty(id) >= float(p["defect_loyalty"]):
			if id in s["known"]: _news("A conspirator leaves", "%s distances himself from %s" % [pol.member_name(id), s["name"]], "good")
			_drop(id)


## The rival leaves the stage. `replace`: his seat goes to a loyal successor.
func _end(outcome: String, replace: bool, detail: String = "") -> void:
	var s := st()
	var id: String = s["id"]
	s["fallen"].append({"name": s["name"], "office": s["office"], "arch": s["arch"], "since": int(s["since"]), "year": year(),
		"outcome": outcome, "detail": detail})
	_move("%s – %s" % [s["name"], outcome + ("" if detail == "" else " (%s)" % detail)])
	if replace:
		pol.st()["members"][id] = {"loyalty": float(pol.p["successor_loyalty"]), "enemy": false, "file": false, "coerced": false,
			"successor": {"name": "[Placeholder] New " + office_text(), "traits": ["loyal_follower"], "real": false}}
	for f in s["pools"]: s["pools"][f] = float(s["pools"][f]) * 0.3
	s.merge({"active": false, "supporters": [], "known": [], "showdown": -1, "heir": false, "power": 0.0,
		"cooldown_until": year() + int(p["cooldown_years"])}, true)


# ======================= the showdown =======================
func _schedule_showdown() -> void:
	var s := st()
	s["showdown"] = pol.next_session(int(p["showdown_lead"]))
	s["rallied"] = false
	_move("he moves against you – session on %s" % pol.date_text(int(s["showdown"])))
	_news("A plot against you", "%s will move for your retirement at the session on %s" % [s["name"], pol.date_text(int(s["showdown"]))])
	_push(_event("showdown_warning"))


## Does a member follow a faction leader who conspires?
func _follows_plotter(id: String) -> bool:
	var md: Dictionary = pol.member_def(id)
	var lid: String = pol.faction_leader(md["faction"])
	if lid == "" or lid == id or not lid in st()["supporters"]: return false
	return clampf(float(md["discipline"]) + float(pol.mod(id, "discipline")), 0.0, 1.0) >= float(pol.p["discipline_follow"])


## The motion to retire you: id -> true (stands by you).
func showdown_votes() -> Dictionary:
	var s := st()
	var out := {}
	for m in pol.cfg["members"]:
		var id: String = m["id"]
		if m["faction"] == "LEADER": out[id] = true; continue
		var against: bool = id == s["id"] or id in s["supporters"] or pol.st()["members"][id]["enemy"] \
			or loyalty(id) < float(p["showdown_loyalty"]) or _follows_plotter(id)
		out[id] = not against
	return out


## Your motion to expel him: id -> true (votes with you). Harder than surviving his motion.
func purge_votes() -> Dictionary:
	var s := st()
	var out := {}
	for m in pol.cfg["members"]:
		var id: String = m["id"]
		if m["faction"] == "LEADER": out[id] = true; continue
		out[id] = not (id == s["id"] or id in s["supporters"] or pol.st()["members"][id]["enemy"]
			or loyalty(id) < float(p["purge_loyalty"]) or _follows_plotter(id))
	return out


func _showdown() -> void:
	var s := st()
	var v := showdown_votes()
	var yes: int = pol.tally(v)
	s["showdown"] = -1
	if yes * 2 <= v.size():
		s["outcome"] = "ousted"
		pol.game.state["macro"]["status"] = "Ousted"
		_move("the Politbüro retires you %d:%d" % [v.size() - yes, yes])
		_news("You have been ousted", "The Politbüro accepted %s's motion %d:%d" % [s["name"], v.size() - yes, yes])
		_push({"id": "rival_ousted", "rival": true, "title": "Retired for health reasons", "icon": "politburo",
			"text": "The session lasts eleven minutes. %s reads the motion; hands go up one after another. \"For health reasons\", Neues Deutschland will write tomorrow. %s is the new General Secretary.\n\n%d of %d voted against you." % [s["name"], s["name"], v.size() - yes, v.size()],
			"options": [{"text": "Clear your desk", "effects": {}}]})
		return
	for id in s["supporters"]: pol.add_loyalty(id, float(p["punished_loyalty"]))
	pol.game.state["macro"]["PB"] = float(pol.game.state["macro"]["PB"]) + float(p["crushed_backing"])
	pol.add_climate(float(p["crushed_climate"]))
	_news("The plot fails", "The Politbüro stands by you %d:%d. %s is finished." % [yes, v.size() - yes, s["name"]], "good")
	_end("crushed", true, "%d:%d" % [yes, v.size() - yes])


# ======================= your counter-moves =======================


func cost_text(action: String) -> String:
	match action:
		"watch": return "1 Stasi capacity"
		"kompromat": return "the Stasi file"
		"win_back": return "%.0f backing" % float(p["win_back_cost"])
		"send_abroad": return "%.0f backing" % float(p["send_abroad_cost"])
		"heir": return "%.0f backing, then %.0f a year" % [float(p["heir_cost"]), float(p["heir_backing_per_year"])]
		"purge": return "%.0f backing" % float(p["purge_cost"])
		"rally": return "%.0f backing" % float(p["rally_cost"])
	return ""


## "" if possible, else why not.
func can(action: String, target: String = "") -> String:
	var s := st()
	if ousted(): return "You have been ousted"
	if not active(): return "There is no rival"
	var pb := float(pol.game.macro()["PB"])
	match action:
		"watch":
			if watched(): return "Already watched until %s" % pol.date_text(int(s["watch_until"]))
			if float(pol.st()["stasi"]) < 1.0: return "No Stasi capacity left this year"
		"kompromat":
			if not pol.st()["members"][s["id"]]["file"]: return "No file on him – have the Stasi watch him first"
		"win_back":
			if not target in s["known"]: return "Not a known conspirator"
			if int(s["tried"].get(target, 0)) == year(): return "Already tried this year"
			if pb < float(p["win_back_cost"]): return "Not enough backing"
		"send_abroad":
			if showdown_pending(): return "Too late – he is moving against you"
			if power() >= float(p["send_abroad_max_power"]): return "He is too strong to be sent away"
			if arch().get("moscow_backed", false) and float(pol.game.macro()["MB"]) < float(p["moscow_protects_below"]):
				return "Moscow protects him (Moscow relations below %d)" % int(p["moscow_protects_below"])
			if pb < float(p["send_abroad_cost"]): return "Not enough backing"
		"heir":
			if s["heir"]: return "He already is your heir"
			if showdown_pending(): return "Too late – he is moving against you"
			if power() < float(p["heir_min_power"]): return "He is not strong enough to need buying off"
			if pb < float(p["heir_cost"]): return "Not enough backing"
		"purge":
			if pb < float(p["purge_cost"]): return "Not enough backing"
		"rally":
			if not showdown_pending(): return "Only when he moves against you"
			if s["rallied"]: return "Your cadres are already rallied"
			if pb < float(p["rally_cost"]): return "Not enough backing"
		_: return "Unknown action"
	return ""


func win_back_chance(id: String) -> float:
	return clampf(float(p["win_back_base"]) + float(pol.mod(id, "persuade")) + (loyalty(id) - 30.0) / 150.0 - power() / 400.0, 0.05, 0.9)


func act(action: String, target: String = "") -> Dictionary:
	var why := can(action, target)
	if why != "": return {"ok": false, "error": why}
	var s := st()
	var m: Dictionary = pol.game.state["macro"]
	var id: String = s["id"]
	match action:
		"watch": return _watch()
		"kompromat":
			pol.st()["members"][id]["file"] = false
			pol.add_climate(float(pol.p["kompromat_climate"]))
			pol.add_loyalty(id, float(pol.p["kompromat_loyalty"]))
			if pol.roll() < float(pol.p["kompromat_backlash"]) * float(pol.mod(id, "backlash_mult", 1.0)):
				_add_power(float(p["kompromat_backlash_power"]))
				pol.add_discontent(pol.member_def(id)["faction"], float(pol.p["backlash_discontent"]))
				_move("kompromat backfired – his faction closes ranks")
				_news("Kompromat backfired", "%s's faction closes ranks around him" % s["name"])
				return {"ok": true, "success": false, "backlash": true}
			_add_power(float(p["kompromat_power"]))
			for sid in s["supporters"].duplicate():
				if pol.roll() < 0.5: _drop(sid)
			_move("the file is on the table – his conspirators scatter")
			_news("Kompromat", "%s is badly damaged; several conspirators drop him" % s["name"], "good")
			return {"ok": true, "success": true}
		"win_back":
			m["PB"] = float(m["PB"]) - float(p["win_back_cost"])
			s["tried"][target] = year()
			if pol.roll() < win_back_chance(target):
				_drop(target)
				pol.add_loyalty(target, float(p["win_back_loyalty"]))
				_add_power(float(p["win_back_power"]))
				_move("%s returns to your side" % pol.member_name(target))
				return {"ok": true, "success": true}
			pol.add_loyalty(target, -2.0)
			return {"ok": true, "success": false}
		"send_abroad":
			m["PB"] = float(m["PB"]) - float(p["send_abroad_cost"])
			var post: String = cfg["posts"][mini(cfg["posts"].size() - 1, int(pol.roll() * cfg["posts"].size()))]
			pol.add_discontent(pol.member_def(id)["faction"], float(p["send_abroad_discontent"]))
			_news("Sent abroad", "%s becomes %s" % [s["name"], post], "good")
			_end("sent abroad", true, post)
			return {"ok": true, "success": true}
		"heir":
			m["PB"] = float(m["PB"]) - float(p["heir_cost"])
			s["heir"] = true
			s["power"] = float(s["power"]) * float(p["heir_power_mult"])
			pol.add_loyalty(id, float(p["heir_loyalty"]))
			_move("named your designated successor")
			_news("Your heir", "%s is now your designated successor – the plotting stops, for now" % s["name"], "politburo")
			return {"ok": true, "success": true}
		"purge": return _purge()
		"rally":
			m["PB"] = float(m["PB"]) - float(p["rally_cost"])
			_rally()
			return {"ok": true, "success": true}
	return {"ok": false, "error": "Unknown action"}


func _watch() -> Dictionary:
	var s := st()
	var id: String = s["id"]
	pol.st()["stasi"] = float(pol.st()["stasi"]) - 1.0
	var mielke := loyalty("MIELKE")
	if pol.member_def(id)["faction"] == "SEC" and mielke < float(pol.p["stasi_warn_loyalty"]) and pol.roll() < float(pol.p["stasi_warn"]) * 2.0:
		_add_power(float(p["watch_warn_power"]))
		_news("Stasi leak", "Mielke warned %s about the surveillance" % s["name"])
		return {"ok": true, "found": false, "leaked": true}
	s["watch_until"] = pol.now() + int(p["watch_days"])
	s["known"] = s["supporters"].duplicate()
	var found := false
	if not pol.st()["members"][id]["file"]:
		var ch: float = float(pol.p["stasi_find_secrets"]) if bool(pol.mod(id, "blackmailable", false)) else float(pol.p["stasi_find_other"])
		found = pol.roll() < ch
		if found: pol.st()["members"][id]["file"] = true
	_move("the Stasi watches him%s" % (" – and opens a file" if found else ""))
	return {"ok": true, "found": found}


func _purge() -> Dictionary:
	var s := st()
	var m: Dictionary = pol.game.state["macro"]
	m["PB"] = float(m["PB"]) - float(p["purge_cost"])
	pol.add_climate(float(p["purge_climate"]))
	var v := purge_votes()
	var yes: int = pol.tally(v)
	if yes * 2 > v.size():
		for id in s["supporters"]: pol.add_loyalty(id, float(p["punished_loyalty"]))
		m["PB"] = float(m["PB"]) + float(p["purge_win_backing"])
		_news("Expelled", "The Politbüro expels %s %d:%d" % [s["name"], yes, v.size() - yes], "good")
		_end("expelled", true, "%d:%d" % [yes, v.size() - yes])
		return {"ok": true, "success": true, "yes": yes, "total": v.size()}
	m["PB"] = float(m["PB"]) + float(p["purge_fail_backing"])
	s["known"] = s["supporters"].duplicate()
	_move("your motion to expel him fails %d:%d" % [yes, v.size() - yes])
	_news("The purge fails", "Only %d of %d voted to expel %s – now everyone knows where they stand" % [yes, v.size(), s["name"]])
	_add_power(float(p["purge_fail_power"]))
	return {"ok": true, "success": false, "yes": yes, "total": v.size()}


func _rally() -> void:
	var s := st()
	s["rallied"] = true
	for mm in pol.cfg["members"]:
		var id: String = mm["id"]
		if mm["faction"] == "LEADER" or id == s["id"] or id in s["supporters"]: continue
		if loyalty(id) < float(p["rally_below"]): pol.add_loyalty(id, float(p["rally_loyalty"]))
	_move("your cadres close ranks")


# ======================= what you can see =======================
## Power as you see it: [low, high, exact]. A Stasi watch shows it exactly; a loyal Mielke narrows the guess.
func power_view() -> Array:
	if watched(): return [power(), power(), true]
	var band := float(p["estimate_band_mielke"]) if loyalty("MIELKE") >= float(p["mielke_intel_loyalty"]) else float(p["estimate_band"])
	var c := roundf(power() / band) * band
	return [maxf(0.0, c - band * 0.5), minf(100.0, c + band * 0.5), false]


## Reason line for a member's vote on a bill (empty if none): conspirators work against you.
func vote_reason(id: String) -> Array:
	var s := st()
	if not active() or s["heir"]: return []
	if id == s["id"]: return ["Your rival", float(p["rival_vote"])]
	if id in s["supporters"]:
		return ["Conspires with %s" % s["name"] if id in s["known"] else "Something has cooled him (?)", float(p["supporter_vote"])]
	return []


# ======================= events =======================
func _event(id: String) -> Dictionary:
	for e in cfg["events"]:
		if e["id"] == id: return e
	return {}


func _req_ok(r: Dictionary) -> bool:
	var s := st()
	if r.has("stasi") and float(pol.st()["stasi"]) < float(r["stasi"]): return false
	if r.has("mielke") and loyalty("MIELKE") < float(r["mielke"]): return false
	if r.has("mb") and float(pol.game.macro()["MB"]) < float(r["mb"]): return false
	if r.has("pb") and float(pol.game.macro()["PB"]) < float(r["pb"]): return false
	if r.get("not_moscow_backed", false) and arch().get("moscow_backed", false): return false
	if r.get("first_appeal", false) and s.get("appealed", false): return false
	if r.get("bill", false) and pol.bills_under_way().is_empty(): return false
	if r.has("supporters") and s["supporters"].size() < int(r["supporters"]): return false
	if r.get("warning", false) and str(pol.game.macro()["status"]) == "OK": return false
	return true


func _maybe_event() -> void:
	var s := st()
	var pool := []
	for e in cfg["events"]:
		if e.get("intro", false) or e.get("showdown", false) or e["id"] in s["seen"]: continue
		var fr: Array = e.get("for", ["any"])
		if s["heir"] != ("heir" in fr): continue
		if not s["heir"] and not ("any" in fr or s["arch"] in fr): continue
		if not _req_ok(e.get("requires", {})): continue
		pool.append(e)
	if pool.is_empty(): return
	_push(pool[mini(pool.size() - 1, int(pol.roll() * pool.size()))])


## Chance of a "chance" effect: a number, or "mielke" / "moscow" (from loyalty / relations).
func _chance(v) -> float:
	if v is String:
		match v:
			"mielke": return clampf(loyalty("MIELKE") / 100.0, 0.1, 0.9)
			"moscow": return clampf((float(pol.game.macro()["MB"]) - 30.0) / 60.0, 0.1, 0.9)
	return float(v)


## Fills in the event (names, bill, chances, options you can take) and queues it for the popup.
func _push(src: Dictionary) -> void:
	if src.is_empty(): return
	var s := st()
	var e: Dictionary = src.duplicate(true)
	e["rival"] = true
	var a := arch()
	var sub := {"{rival}": s["name"], "{office}": office_text(), "{epithet}": a.get("epithet", ""), "{why}": a.get("why", ""),
		"{date}": pol.date_text(int(s["showdown"])) if int(s["showdown"]) >= 0 else ""}
	var bills: Array = pol.bills_under_way()
	if not bills.is_empty():
		e["rival_bill"] = int(bills[0]["id"]); sub["{law}"] = pol.bill_name(bills[0])
	if not s["supporters"].is_empty():
		e["member"] = s["supporters"][mini(s["supporters"].size() - 1, int(pol.roll() * s["supporters"].size()))]
		sub["{member}"] = pol.member_name(e["member"])
	var opts := []
	for o in e["options"]:
		if not _req_ok(o.get("requires", {})): continue
		var ch: Dictionary = o["effects"].get("chance", {})
		if not ch.is_empty(): ch["p"] = _chance(ch["p"])
		opts.append(o)
	e["options"] = opts
	for k in ["title", "text"]:
		for ph in sub: e[k] = str(e[k]).replace(ph, str(sub[ph]))
	if not e.get("intro", false) and not e.get("showdown", false) and e["id"] != "rival_ousted": s["seen"].append(src["id"])
	pol.events_out.append(e)


## Applies a rival-event choice: the usual effects through Events, then the rival's own; a chance rolls.
## Returns the outcome text ("" if there was no roll).
func resolve(e: Dictionary, idx: int, events) -> String:
	var o: Dictionary = e["options"][idx]
	var fx: Dictionary = o["effects"]
	events.choose(e, idx)
	_apply(e, fx)
	if not fx.has("chance"): return ""
	var ok: bool = pol.roll() < float(fx["chance"]["p"])
	var sub: Dictionary = fx["chance"]["success" if ok else "failure"]
	events.choose({"title": e["title"], "options": [{"text": "success" if ok else "failure", "effects": sub}]}, 0)
	_apply(e, sub)
	var txt: String = o.get("outcomes", ["", ""])[0 if ok else 1] if o.get("outcomes", []).size() == 2 else ""
	_news("It worked" if ok else "It backfired", txt if txt != "" else e["title"], "good" if ok else "bad")
	return txt


func _apply(e: Dictionary, fx: Dictionary) -> void:
	if fx.has("climate"): pol.add_climate(float(fx["climate"]))
	if fx.has("bill"):
		var b: Dictionary = pol.bill(int(e.get("rival_bill", -1)))
		if not b.is_empty():
			var cap := float(pol.p["momentum_cap"])
			b["momentum"] = clampf(float(b.get("momentum", 0.0)) + float(fx["bill"]), -cap, cap)
			b["log"].append("%s: %s – momentum %+.1f" % [pol.date_text(pol.now()), e["title"], float(fx["bill"])])
	var r: Dictionary = fx.get("rival", {})
	if r.is_empty() or not active(): return
	var s := st()
	var id: String = s["id"]
	if r.has("stasi"): pol.st()["stasi"] = maxf(0.0, float(pol.st()["stasi"]) + float(r["stasi"]))
	if r.has("loyalty"): pol.add_loyalty(id, float(r["loyalty"]))
	if r.has("faction_discontent"): pol.add_discontent(pol.member_def(id)["faction"], float(r["faction_discontent"]))
	if r.get("watch", false):
		s["watch_until"] = pol.now() + int(p["watch_days"]); s["known"] = s["supporters"].duplicate()
	if r.get("reveal", false): s["known"] = s["supporters"].duplicate()
	for i in int(r.get("defect", 0)):
		var who: String = e.get("member", "")
		if not who in s["supporters"]: who = s["supporters"][0] if s["supporters"].size() > 0 else ""
		if who == "": break
		_drop(who); pol.add_loyalty(who, float(p["win_back_loyalty"]))
		_move("%s comes back to your side" % pol.member_name(who))
		e["member"] = ""
	for i in int(r.get("recruit", 0)): _recruit_one()
	if r.get("cancel_showdown", false):
		s["showdown"] = -1; s["appealed"] = true; _move("Moscow calls off the plot")
	if r.get("rally", false): _rally()
	if r.get("arrest", false):
		for sid in s["supporters"]: pol.add_loyalty(sid, float(p["punished_loyalty"]))
		_news("Arrested", "The Stasi has taken %s and his circle into custody" % s["name"], "good")
		_end("arrested", true)
		return
	if r.has("power"): _add_power(float(r["power"]))
