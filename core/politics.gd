extends RefCounted
## Politbüro & law-making. Individual members with traits, factions with discontent and demands,
## a 150-seat Central Committee (ZK), and a bill process in stages:
##
##   1. Draft         – topic, target level and a *framing* (the argument you lead with). The framing
##                      wins over one faction and irritates its rival; it is weaker if it does not fit.
##   2. Consultation  – the bill waits for the next Politbüro session (every 4th Tuesday, ≥ 10 days
##                      ahead). Meanwhile you work on members: persuade, favours (Western goods),
##                      a call from Moscow, Stasi kompromat, or a deal with a faction leader (pledge).
##   3. Politbüro     – 21 votes. The Politbüro decides unanimously by tradition: a unanimous vote
##                      is carried by acclamation. A split vote exposes the dissenters (they lose
##                      loyalty) and sends the bill to a real vote in the Central Committee.
##   4. ZK plenum     – each faction's ZK block votes like its Politbüro members; your own cadres
##                      (the General Secretary's loyalists) always vote for you.
##   5. Volkskammer   – rubber stamp. The law is in force on 1 January.
##
## Power over time: the *climate of fear* (blackmail and purges raise it; persuasion gets harder),
## Stasi investigation capacity, cadre promotions in the ZK, retiring members "for health reasons",
## pledges that must be kept, and party congresses that re-elect the ZK.
##
## Data: data/politburo_members.json (members, factions, agendas, framings, ZK, tuning),
##       data/personality_traits.json, data/politburo.json (faction stance per policy kind).
## State: game.state["laws"] (JSON-safe; random rolls are seeded so save/load is exact).

const Registry := preload("res://core/registry.gd")
const Policies := preload("res://core/systems/policy_system.gd")
const Principles := preload("res://core/systems/principle_system.gd")
const PublicOpinion := preload("res://core/public_opinion.gd")
const Rival := preload("res://core/rival.gd")
const PlanSystem := preload("res://core/systems/plan_system.gd")

const VERSION := 2
const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const MONTH_DAYS := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
const ACTIONS := ["persuade", "favour", "moscow", "kompromat"]
const ACTION_NAMES := {"persuade": "Persuade", "favour": "Favours", "moscow": "Call from Moscow", "kompromat": "Kompromat"}
const LOYALISTS := "GS"      # the General Secretary's own cadres in the ZK
const UNDER_WAY := ["consultation", "zk", "volkskammer"]

var game
var cfg: Dictionary       # politburo_members.json
var traits: Dictionary    # trait id -> definition
var p: Dictionary         # tuning params
var news := []            # [title, text, kind] for the HUD, drained by take_news()
var bill_events: Dictionary   # data/bill_events.json
var opinion                   # PublicOpinion: grievances and how the people receive a bill
var rival                     # Rival: the comrade who wants your chair (core/rival.gd)
var ignore_opinion := false   # for the UI: votes as they would be without public opinion
var events_out := []      # law events due, drained by take_bill_events()
var ceremonies := []      # bills that just became law, drained by take_ceremonies()


func _init(g) -> void:
	game = g
	cfg = Registry.load_json("res://data/politburo_members.json")
	traits = Registry.load_json("res://data/personality_traits.json")["traits"]
	bill_events = Registry.load_json("res://data/bill_events.json")
	opinion = PublicOpinion.new(g)
	rival = Rival.new(self)
	p = cfg["params"]
	ensure_state()


func ensure_state() -> void:
	if game.state.has("laws") and int(game.state["laws"].get("v", 1)) == VERSION:
		return
	var old: Dictionary = game.state.get("laws", {})
	var members := {}
	for m in cfg["members"]:
		var loy: float = float(m["loyalty"])
		if old.has("members") and old["members"].has(m["id"]): loy = float(old["members"][m["id"]]["loyalty"])
		members[m["id"]] = {"loyalty": loy, "enemy": false, "file": false, "coerced": false}
	var factions := {}
	for f in cfg["factions"]:
		factions[f] = {"discontent": float(p["start_discontent"]), "demand": {}}
	var zk := {}
	for f in cfg["zk"]["seats"]: zk[f] = int(cfg["zk"]["seats"][f])
	game.state["laws"] = {"v": VERSION, "bills": [], "next_id": 1, "members": members, "factions": factions,
		"zk": zk, "stasi": float(p["stasi_start"]), "climate": float(p["climate_start"]), "pledges": [],
		"retired_year": 0, "promoted_year": {}, "seed": 1971, "rolls": 0, "log": []}


func st() -> Dictionary: return game.state["laws"]


func take_ceremonies() -> Array:
	var out := ceremonies; ceremonies = []
	return out


func take_news() -> Array:
	var out := news
	news = []
	return out


func _news(title: String, text: String, kind: String = "politburo") -> void:
	news.append([title, text, kind])
	note("%s – %s" % [title, text])


func note(t: String) -> void:
	st()["log"].append("%s: %s" % [date_text(now()), t])
	if st()["log"].size() > 200: st()["log"] = st()["log"].slice(-200)


# ======================= calendar =======================
## Absolute day: calendar year × 365 + day of the year (0-based). The year being played is game.year() + 1.
func now() -> int:
	return (game.year() + 1) * 365 + int(game.state.get("clock_day", 0))


func is_session_day(day_of_year: int) -> bool:
	return day_of_year % int(p["session_every"]) == int(p["session_offset"])


## First session day at least `lead` days after today.
func next_session(lead: int = -1) -> int:
	if lead < 0: lead = int(p["session_lead"])
	var t := now() + lead
	while not is_session_day(t % 365) or t % 365 >= 365 - 1: t += 1
	return t


func date_text(abs_day: int) -> String:
	var d := abs_day % 365
	var m := 0
	while m < 11 and d >= MONTH_DAYS[m]:
		d -= MONTH_DAYS[m]; m += 1
	return "%d %s %d" % [d + 1, MONTHS[m], abs_day / 365]


# ======================= members & traits =======================
func member_def(id: String) -> Dictionary:
	for m in cfg["members"]:
		if m["id"] == id:
			var ms: Dictionary = st()["members"].get(id, {})
			if ms.has("successor") or ms.has("persona"):
				var d: Dictionary = m.duplicate(); d.merge(ms.get("successor", {}), true); d.merge(ms.get("persona", {}), true)
				return d
			return m
	return {}


## Display name: placeholders show their office.
func member_name(id: String) -> String:
	return str(member_def(id)["name"]).replace("[Placeholder] ", "").replace(" (you)", "")


func initials(id: String) -> String:
	var n := member_name(id)
	if n.contains("("):                     # "Bezirk first secretary (Halle)" → "HA"
		return n.get_slice("(", 1).left(2).to_upper()
	var out := ""
	for w in n.split(" ", false):
		if w.left(1).to_upper() != w.left(1).to_lower(): out += w.left(1).to_upper()
		if out.length() >= 2: break
	return out


func faction_name(f: String) -> String:
	if f == LOYALISTS: return "General Secretary's cadres"
	for fd in game.reg.politburo["factions"]:
		if fd["id"] == f: return fd["name"]
	return "General Secretary"


func faction_leader(f: String) -> String:
	return cfg["factions"][f]["leader"] if cfg["factions"].has(f) else ""


func faction_members(f: String) -> Array:
	var out := []
	for m in cfg["members"]:
		if m["faction"] == f: out.append(m["id"])
	return out


func faction_backing(f: String) -> float:
	var s := 0.0
	var ids := faction_members(f)
	for id in ids: s += float(st()["members"][id]["loyalty"])
	return s / maxf(ids.size(), 1.0)


func mod(id: String, key: String, default = 0.0):
	var out = default
	for t in member_def(id)["traits"]:
		var mods: Dictionary = traits[t]["modifiers"]
		if not mods.has(key): continue
		if key in ["stance_scale", "backlash_mult", "grudge_mult", "faction_backlash_mult"]: out = float(out) * float(mods[key])
		elif key == "blackmailable": out = mods[key]
		else: out = float(out) + float(mods[key])
	return out


func stance(id: String, kind: String) -> float:
	var md := member_def(id)
	if md["faction"] == "LEADER": return 2.0
	var base := 0.0
	for fd in game.reg.politburo["factions"]:
		if fd["id"] == md["faction"]: base = float(fd["stance"].get(kind, 0))
	for t in md["traits"]:
		base += float(traits[t]["modifiers"].get("stance_shift", {}).get(kind, 0))
	return base * float(mod(id, "stance_scale", 1.0))


## Real people get no invented kompromat; keepers of files have none.
func can_investigate(id: String) -> bool:
	var md := member_def(id)
	return md["faction"] != "LEADER" and not bool(md["real"]) and bool(mod(id, "blackmailable", true))


func add_loyalty(id: String, v: float) -> void:
	st()["members"][id]["loyalty"] = clampf(float(st()["members"][id]["loyalty"]) + v, 0.0, 100.0)


func add_discontent(f: String, v: float) -> void:
	if st()["factions"].has(f):
		st()["factions"][f]["discontent"] = clampf(float(st()["factions"][f]["discontent"]) + v, 0.0, 100.0)


func add_climate(v: float) -> void:
	st()["climate"] = clampf(float(st()["climate"]) + v, 0.0, 100.0)


func roll() -> float:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d:%d" % [int(st()["seed"]), int(st()["rolls"])])
	st()["rolls"] = int(st()["rolls"]) + 1
	return r.randf()


# ======================= topics =======================
## A topic is a reform (policy or module, level 0–3) or a core law (key C_…, "level" = option index).
func is_core(key: String) -> bool:
	return not game.reg.principle(key).is_empty()


func level_of(key: String, is_module: bool) -> int:
	if is_core(key): return Principles.index_of(game.state, game.reg, key)
	return game.module_level(key) if is_module else maxi(game.policy_level(key), 0)


func kind_of(key: String, is_module: bool) -> String:
	if is_core(key): return core_option(key, level_of(key, false))["kind"]
	return (game.reg.module(key) if is_module else game.reg.policy(key))["kind"]


func topic_name(key: String, is_module: bool) -> String:
	if is_core(key): return game.reg.principle(key)["name"]
	return (game.reg.module(key) if is_module else game.reg.policy(key))["name"]


func level_name(key: String, is_module: bool, level: int) -> String:
	if is_core(key): return str(core_option(key, level)["name"])
	if is_module: return str(game.reg.module(key)["levels"][level])
	return str(game.reg.level_names[level])


func core_option(key: String, index: int) -> Dictionary:
	return game.reg.principle(key)["options"][index]


## The policy kind a bill is judged by (for a core law: the kind of the target option).
func bill_kind(b: Dictionary) -> String:
	if is_core(b["key"]): return core_option(b["key"], int(b["level"]))["kind"]
	return kind_of(b["key"], b["is_module"])


## Core-law bills: a jump of more than one step on the hardline–liberal axis costs support with everyone.
func break_penalty(b: Dictionary) -> float:
	if not is_core(b["key"]): return 0.0
	var dist := absf(float(core_option(b["key"], int(b["level"]))["pos"]) - float(core_option(b["key"], level_of(b["key"], false))["pos"]))
	return float(game.reg.principles["params"]["distance_penalty"]) * maxf(0.0, dist - 1.0)


## A faction's line on a bill: stance × step for reforms, support for the option for core laws.
func faction_line(f: String, b: Dictionary) -> float:
	if is_core(b["key"]):
		var o: Dictionary = core_option(b["key"], int(b["level"]))
		var sup := float(o["support"].get(f, 0))
		if f == "MOS" and game.year() >= int(game.reg.coldwar["intervention"]["gorbachev_year"]):   # Gorbachev's Moscow wants reform
			sup = minf(2.0, sup + float(o.get("reform", 0.0)) * float(game.reg.principles["params"]["gorbachev_mos_per_reform"]))
		return sup
	for x in game.reg.politburo["factions"]:
		if x["id"] == f: return float(x["stance"].get(kind_of(b["key"], b["is_module"]), 0)) * step_of(b)
	return 0.0


## A member's line on a bill, with his traits (before framing, loyalty and the break penalty).
func lean(id: String, b: Dictionary) -> float:
	if not is_core(b["key"]): return stance(id, kind_of(b["key"], b["is_module"])) * step_of(b)
	var md := member_def(id)
	if md["faction"] == "LEADER": return 2.0
	var base := faction_line(md["faction"], b)
	for t in md["traits"]:
		base += float(traits[t]["modifiers"].get("stance_shift", {}).get(bill_kind(b), 0))
	return base * float(mod(id, "stance_scale", 1.0))


func item_met(d: Dictionary) -> bool:
	var lvl := level_of(d["key"], d["module"])
	return lvl <= int(d["level"]) if d["op"] == "<=" else lvl >= int(d["level"])


func framing(id: String) -> Dictionary:
	for fr in cfg["framings"]:
		if fr["id"] == id: return fr
	return cfg["framings"][0]


## Score shift a framing gives a faction for a bill of this kind (weaker if the argument does not fit).
func framing_bonus(framing_id: String, f: String, kind: String) -> float:
	var fr := framing(framing_id)
	var a: float = float(fr["appeal"].get(f, 0.0))
	return a * (1.0 if kind in fr["fits"] else float(p["framing_misfit"]))


# ======================= bills =======================
func bill(id: int) -> Dictionary:
	for b in st()["bills"]:
		if int(b["id"]) == id: return b
	return {}


## Bills on their way through the phases: consultation → Central Committee → Volkskammer.
func bills_under_way() -> Array:
	return st()["bills"].filter(func(b): return b["stage"] in UNDER_WAY)


## The next phase of a bill under way and its date (absolute day).
func next_phase(b: Dictionary) -> Array:
	match b["stage"]:
		"consultation": return ["Politbüro session", int(b["session"])]
		"zk": return ["Central Committee plenum", int(b["zk_date"])]
		"volkskammer": return ["Volkskammer", int(b["vk_date"])]
	return ["", -1]


func active_bills() -> Array:
	return st()["bills"].filter(func(b): return b["stage"] == "consultation")


func bill_name(b: Dictionary) -> String:
	return "%s → %s" % [topic_name(b["key"], b["is_module"]), level_name(b["key"], b["is_module"], int(b["level"]))]


func draft(key: String, is_module: bool, level: int, framing_id: String = "none") -> Dictionary:
	if level == level_of(key, is_module): return {"ok": false, "error": "That is already the current level"}
	if not is_core(key) and level > game.law_cap(key):
		return {"ok": false, "error": "The core laws in force allow at most level %d" % game.law_cap(key)}
	for b in st()["bills"]:
		if b["key"] == key and b["stage"] in UNDER_WAY + ["passed"]: return {"ok": false, "error": "A bill on this topic is already pending"}
	if active_bills().size() >= int(p["max_open_bills"]): return {"ok": false, "error": "The agenda is full (%d bills in consultation)" % int(p["max_open_bills"])}
	var b := {"id": int(st()["next_id"]), "key": key, "is_module": is_module, "level": level, "from": level_of(key, is_module),
		"framing": framing_id, "stage": "consultation", "session": next_session(), "drafted": now(), "year": game.year(),
		"won": {}, "tried": {}, "deals": {}, "moscow_used": false, "postponed": 0, "result": {}, "momentum": 0.0, "events": [], "balks": 0,
		"log": ["%s: drafted, framed as \"%s\"" % [date_text(now()), framing(framing_id)["name"]]]}
	st()["next_id"] = int(st()["next_id"]) + 1
	st()["bills"].append(b)
	return {"ok": true, "bill": b}


func step_of(b: Dictionary) -> int:
	return int(b["level"]) - level_of(b["key"], b["is_module"])


## Why a member leans the way he does: list of [text, value].
func reasons(id: String, b: Dictionary) -> Array:
	var md := member_def(id)
	var kind := bill_kind(b)
	var out := []
	if is_core(b["key"]):
		out.append(["Stance on \"%s\"" % level_name(b["key"], false, int(b["level"])), lean(id, b)])
		if break_penalty(b) > 0.0 and md["faction"] != "LEADER": out.append(["Too big a break with the current line", -break_penalty(b)])
	else:
		out.append(["Stance on %s" % kind.to_lower(), lean(id, b)])
	var fb := framing_bonus(b["framing"], md["faction"], kind)
	if fb != 0.0: out.append(["Framing \"%s\"" % framing(b["framing"])["name"], fb])
	out.append(["Loyalty to you", (float(st()["members"][id]["loyalty"]) - 50.0) / 25.0])
	if st()["factions"].has(md["faction"]):
		out.append(["Faction discontent", -(float(st()["factions"][md["faction"]]["discontent"]) - 50.0) / 50.0])
	if b["deals"].has(md["faction"]): out.append(["Deal with the faction", float(p["deal_bonus"])])
	if absf(float(b.get("momentum", 0.0))) > 0.01: out.append(["Momentum of the bill", float(b["momentum"])])
	var po: float = 0.0 if ignore_opinion else opinion.member_shift(md["faction"], b, self)
	if absf(po) > 0.05:
		var rc: Dictionary = opinion.reception(b, self)
		var what: String = rc["why"][0][0].to_lower() if rc["why"].size() > 0 else ""
		out.append(["Public opinion (%s)" % what if what != "" else "Public opinion", po])
	if st()["members"][id]["enemy"]: out.append(["Your enemy", -3.0])
	var rv: Array = rival.vote_reason(id)
	if not rv.is_empty(): out.append(rv)
	return out


func score(id: String, b: Dictionary) -> float:
	var s := 0.0
	for r in reasons(id, b): s += float(r[1])
	return s


## Votes of all members: id -> true/false.
func votes(b: Dictionary) -> Dictionary:
	var out := {}
	var leader_vote := {}
	for f in cfg["factions"]:
		var lid: String = faction_leader(f)
		leader_vote[f] = b["won"].has(lid) or score(lid, b) > 0.0
	for m in cfg["members"]:
		var id: String = m["id"]
		if m["faction"] == "LEADER": out[id] = true; continue
		if b["won"].has(id): out[id] = true; continue
		if st()["members"][id]["enemy"]: out[id] = false; continue
		var sc := score(id, b)
		var disc := clampf(float(member_def(id)["discipline"]) + float(mod(id, "discipline")), 0.0, 1.0)
		if id != faction_leader(m["faction"]) and disc >= float(p["discipline_follow"]) and absf(sc) < float(p["follow_threshold"]):
			out[id] = leader_vote[m["faction"]]
		else:
			out[id] = sc > 0.0
	return out


func tally(v: Dictionary) -> int:
	var n := 0
	for id in v: if v[id]: n += 1
	return n


## ZK block votes: each faction's seats vote like its Politbüro members; your cadres vote for you.
## A unanimous Politbüro is carried by acclamation.
func zk_votes(v: Dictionary) -> Dictionary:
	var out := {}
	var unanimous := tally(v) == v.size()
	for f in st()["zk"]:
		var seats: int = int(st()["zk"][f])
		if f == LOYALISTS or unanimous: out[f] = seats; continue
		var ids := faction_members(f)
		var y := 0
		for id in ids: if v.get(id, false): y += 1
		out[f] = roundi(seats * float(y) / maxf(ids.size(), 1.0))
	return out


func zk_total() -> int:
	var n := 0
	for f in st()["zk"]: n += int(st()["zk"][f])
	return n


## Chance of each lobbying action on a member (−1 = not possible) and its cost text.
func chances(id: String, b: Dictionary) -> Dictionary:
	var md := member_def(id)
	var opp := maxf(0.0, -lean(id, b) + break_penalty(b))
	var loy: float = st()["members"][id]["loyalty"]
	var fear := float(st()["climate"]) / float(p["climate_persuade_div"])
	var c := {}
	c["persuade"] = clampf(float(p["persuade_base"]) + float(mod(id, "persuade")) + (loy - 50.0) / 200.0 - 0.12 * opp - fear, 0.05, 0.95)
	c["favour"] = clampf(float(p["favour_base"]) + float(mod(id, "patronage")) - 0.05 * opp, 0.05, 0.95)
	var mos: bool = md["faction"] == "MOS" or float(mod(id, "moscow")) > 0.0
	c["moscow"] = clampf(float(p["moscow_base"]) + (float(p["moscow_faction_bonus"]) if md["faction"] == "MOS" else 0.0) + float(mod(id, "moscow")) - 0.05 * opp, 0.05, 0.95) \
		if mos and not b["moscow_used"] else -1.0
	c["kompromat"] = float(p["kompromat_success"]) if st()["members"][id]["file"] else -1.0
	return c


func cost_text(id: String, action: String) -> String:
	match action:
		"persuade": return "%.0f backing" % float(p["persuade_cost_backing"])
		"favour": return "%.0f m VM Western goods" % (favour_cost(id) * 1000.0)
		"moscow": return "%.0f Moscow relations" % float(p["moscow_cost_relations"])
		"kompromat": return "the Stasi file"
	return ""


func favour_cost(id: String) -> float:
	return float(p["favour_cost_vm"]) * (1.5 if "ambitious" in member_def(id)["traits"] else 1.0)


func lobby(b: Dictionary, id: String, action: String) -> Dictionary:
	if b["stage"] != "consultation": return {"ok": false, "error": "Only bills in consultation can be lobbied"}
	if b["won"].has(id): return {"ok": false, "error": "Already won over"}
	var key: String = id + ":" + action
	if b["tried"].has(key) and action != "kompromat": return {"ok": false, "error": "Already tried this on this bill"}
	var ch: float = chances(id, b).get(action, -1.0)
	if ch < 0.0: return {"ok": false, "error": "Not possible"}
	var m: Dictionary = game.state["macro"]
	match action:
		"persuade":
			if float(m["PB"]) < float(p["persuade_cost_backing"]): return {"ok": false, "error": "Not enough backing"}
			m["PB"] = float(m["PB"]) - float(p["persuade_cost_backing"])
		"favour":
			_pay_vm(favour_cost(id))
		"moscow":
			m["MB"] = float(m["MB"]) - float(p["moscow_cost_relations"])
			b["moscow_used"] = true
		"kompromat":
			st()["members"][id]["file"] = false
	b["tried"][key] = true
	var name := member_name(id)
	var success := roll() < ch
	if success:
		b["won"][id] = action
		b["log"].append("%s: %s won over (%s)" % [date_text(now()), name, ACTION_NAMES[action].to_lower()])
	else:
		b["log"].append("%s: %s – %s failed" % [date_text(now()), name, ACTION_NAMES[action].to_lower()])
		if action == "persuade": add_loyalty(id, float(p["persuade_fail_loyalty"]))
	match action:
		"favour":
			if success and "ambitious" in member_def(id)["traits"]: add_loyalty(id, -1.0)
			elif success: add_loyalty(id, 1.0)
		"kompromat":
			st()["members"][id]["coerced"] = true
			add_loyalty(id, float(p["kompromat_loyalty"]))
			add_climate(float(p["kompromat_climate"]))
			var lid := faction_leader(member_def(id)["faction"])
			var risk: float = float(p["kompromat_backlash"]) * float(mod(id, "backlash_mult", 1.0)) * float(mod(lid, "faction_backlash_mult", 1.0))
			if roll() < risk:
				add_loyalty(id, float(p["backlash_loyalty"]) * float(mod(id, "grudge_mult", 1.0)))
				st()["members"][id]["enemy"] = true
				add_discontent(member_def(id)["faction"], float(p["backlash_discontent"]))
				rival.grudge(member_def(id)["faction"], float(rival.p["grudges"]["kompromat_backlash"]))
				m["PB"] = float(m["PB"]) + float(p["backlash_backing"])
				b["won"].erase(id)
				b["log"].append("%s: BACKLASH – %s goes to his faction with the file" % [date_text(now()), name])
				_news("Kompromat backfired", "%s is now your enemy" % name, "bad")
				return {"ok": true, "success": false, "backlash": true}
	return {"ok": true, "success": success}


func _pay_vm(cost: float) -> void:
	var acc: Dictionary = game.state["accounts"]
	var from_res := minf(float(acc["vm_reserves"]), cost)
	acc["vm_reserves"] = float(acc["vm_reserves"]) - from_res
	game.state["macro"]["D"] = float(game.state["macro"]["D"]) + cost - from_res


## Stasi investigation of a member: may find a file (kompromat). If Mielke dislikes you, he may warn the target.
func investigate(id: String) -> Dictionary:
	if not can_investigate(id): return {"ok": false, "error": "The Stasi has nothing on this person"}
	if st()["members"][id]["file"]: return {"ok": false, "error": "There is already a file"}
	if float(st()["stasi"]) < 1.0: return {"ok": false, "error": "No Stasi capacity left this year"}
	st()["stasi"] = float(st()["stasi"]) - 1.0
	var name := member_name(id)
	var warn: float = float(p["stasi_warn"]) * (2.0 if member_def(id)["faction"] == "SEC" else 1.0)
	if float(st()["members"]["MIELKE"]["loyalty"]) < float(p["stasi_warn_loyalty"]) and roll() < warn:
		add_loyalty(id, float(p["stasi_warn_penalty"]))
		_news("Stasi leak", "Mielke warned %s about the investigation" % name, "bad")
		return {"ok": true, "found": false, "leaked": true}
	var ch: float = float(p["stasi_find_secrets"]) if bool(mod(id, "blackmailable", false)) else float(p["stasi_find_other"])
	var found := roll() < ch
	if found: st()["members"][id]["file"] = true
	note("Stasi investigation of %s: %s" % [name, "file opened" if found else "nothing found"])
	return {"ok": true, "found": found}


## Deal with a faction leader: the faction backs the bill, you pledge one of its agenda items.
func deal_item(f: String) -> Dictionary:
	for pl in st()["pledges"]:
		if pl["faction"] == f: return {}
	for item in cfg["factions"][f]["agenda"]:
		if not item_met(item): return item
	return {}


func deal(b: Dictionary, f: String) -> Dictionary:
	if b["stage"] != "consultation": return {"ok": false, "error": "Only bills in consultation"}
	if b["deals"].has(f): return {"ok": false, "error": "Already agreed"}
	var item := deal_item(f)
	if item.is_empty(): return {"ok": false, "error": "%s has nothing to trade (or an open pledge)" % faction_name(f)}
	if item["key"] == b["key"]: return {"ok": false, "error": "The pledge would contradict the bill"}
	b["deals"][f] = true
	st()["pledges"].append({"faction": f, "item": item, "due": game.year() + 2, "bill": int(b["id"])})
	b["log"].append("%s: deal with %s – pledged \"%s\"" % [date_text(now()), member_name(faction_leader(f)), item["text"]])
	note("Pledge to %s: %s (by end of %d)" % [faction_name(f), item["text"], game.year() + 2])
	return {"ok": true}


func postpone(b: Dictionary) -> Dictionary:
	if b["stage"] != "consultation": return {"ok": false, "error": "Not in consultation"}
	var m: Dictionary = game.state["macro"]
	if float(m["PB"]) < float(p["postpone_cost"]): return {"ok": false, "error": "Not enough backing"}
	m["PB"] = float(m["PB"]) - float(p["postpone_cost"])
	b["session"] = next_session(int(b["session"]) - now() + 1)
	b["postponed"] = int(b["postponed"]) + 1
	b["log"].append("%s: postponed to %s" % [date_text(now()), date_text(int(b["session"]))])
	return {"ok": true}


func withdraw(b: Dictionary) -> Dictionary:
	if b["stage"] != "consultation": return {"ok": false, "error": "Not in consultation"}
	b["stage"] = "withdrawn"
	b["log"].append("%s: withdrawn" % date_text(now()))
	_release_deals(b)
	return {"ok": true}


## Deals made for a bill that never reached the vote are void.
func _release_deals(b: Dictionary) -> void:
	st()["pledges"] = st()["pledges"].filter(func(pl): return int(pl["bill"]) != int(b["id"]))


## Extraordinary session: vote now (costs backing).
func convene(b: Dictionary) -> Dictionary:
	if b["stage"] != "consultation": return {"ok": false, "error": "Not in consultation"}
	var m: Dictionary = game.state["macro"]
	if float(m["PB"]) < float(p["convene_cost"]): return {"ok": false, "error": "Not enough backing"}
	m["PB"] = float(m["PB"]) - float(p["convene_cost"])
	return vote(b)


func vote(b: Dictionary) -> Dictionary:
	var v := votes(b)
	var yes := tally(v)
	var n := v.size()
	var name := bill_name(b)
	var r := {"pb_yes": yes, "pb_total": n, "votes": v, "unanimous": yes == n, "date": now()}
	b["result"] = r
	b["year"] = game.year()
	var m: Dictionary = game.state["macro"]
	for id in b["won"]:
		if b["won"][id] == "kompromat": st()["members"][id]["coerced"] = false
	if yes * 2 <= n:
		b["stage"] = "rejected"; r["failed_stage"] = "politburo"
		b["log"].append("%s: Politbüro rejected %d:%d" % [date_text(now()), yes, n - yes])
		m["PB"] = float(m["PB"]) + float(p["defeat_backing"])
		rival.grudge("", float(rival.p["grudges"]["bill_defeat"]))
		_release_deals(b)
		_news("Politbüro rejects your bill", "%s – %d:%d" % [name, yes, n - yes], "bad")
		return {"ok": true, "passed": false, "stage": "politburo"}
	if yes < n:
		for id in v:
			if not v[id]: add_loyalty(id, float(p["dissent_loyalty"]))
	for id in v:
		if id != "HONECKER" and v[id]: add_loyalty(id, float(p["winner_loyalty"]))
	b["stage"] = "zk"
	b["zk_date"] = now() + int(p["zk_delay"])
	b["log"].append("%s: Politbüro %s%d:%d – to the Central Committee plenum on %s" % [date_text(now()), "unanimous " if yes == n else "", yes, n - yes, date_text(int(b["zk_date"]))])
	_news("Politbüro approves", "%s – %d:%d. Central Committee plenum on %s%s" % [name, yes, n - yes, date_text(int(b["zk_date"])), " (acclamation expected)" if yes == n else ""], "good")
	return {"ok": true, "passed": true, "stage": "politburo"}


## Central Committee plenum, weeks after the Politbüro: a fresh vote (lobbying results, deals and the bill's
## momentum count). A bill the Politbüro passed unanimously is carried by acclamation.
func zk_vote(b: Dictionary) -> Dictionary:
	var name := bill_name(b)
	var r: Dictionary = b["result"]
	var m: Dictionary = game.state["macro"]
	var v := votes(b)
	var zk := zk_votes(v)
	var zy := 0
	for f in zk: zy += int(zk[f])
	if bool(r.get("unanimous", false)): zy = zk_total()
	r["zk"] = zk; r["zk_yes"] = zy; r["zk_total"] = zk_total()
	if zy * 2 <= zk_total():
		b["stage"] = "rejected"; r["failed_stage"] = "zk"
		b["log"].append("%s: the Central Committee refused – %d of %d" % [date_text(now()), zy, zk_total()])
		m["PB"] = float(m["PB"]) + float(p["zk_defeat_backing"])
		rival.grudge("", float(rival.p["grudges"]["zk_defeat"]))
		_release_deals(b)
		_news("Central Committee revolt", "%s – only %d of %d ZK members for it" % [name, zy, zk_total()], "bad")
		return {"ok": true, "passed": false, "stage": "zk"}
	b["stage"] = "volkskammer"
	b["vk_date"] = now() + int(p["vk_delay"])
	b["log"].append("%s: Central Committee %s – to the Volkskammer on %s" % [date_text(now()), "by acclamation" if zy == zk_total() else "%d / %d" % [zy, zk_total()], date_text(int(b["vk_date"]))])
	_news("Central Committee approves", "%s – %s. Volkskammer on %s" % [name, "acclamation" if zy == zk_total() else "%d of %d" % [zy, zk_total()], date_text(int(b["vk_date"]))], "good")
	return {"ok": true, "passed": true, "stage": "zk"}


## Chance the Volkskammer adopts the bill: momentum and the people's reception (weighted by discontent) count.
## How many Politbüro votes public opinion moves on this bill (+ = it wins votes).
func opinion_votes(b: Dictionary) -> int:
	var with := tally(votes(b))
	ignore_opinion = true
	var without := tally(votes(b))
	ignore_opinion = false
	return with - without


func vk_chance(b: Dictionary) -> float:
	var pub: float = float(opinion.reception(b, self)["value"]) * opinion.pressure() * float(opinion.cfg["params"]["vk_per_opinion"])
	return clampf(float(p["vk_base"]) + float(p["vk_per_momentum"]) * float(b.get("momentum", 0.0)) + pub, 0.4, 1.0)


## Volkskammer: usually unanimous – but with little momentum the bloc parties' delegates may balk and delay it.
func vk_vote(b: Dictionary) -> Dictionary:
	var name := bill_name(b)
	var chance := vk_chance(b)
	if roll() > chance:
		b["balks"] = int(b.get("balks", 0)) + 1
		game.state["macro"]["PB"] = float(game.state["macro"]["PB"]) + float(p["vk_balk_backing"])
		if int(b["balks"]) > int(p["vk_max_balks"]):
			b["stage"] = "rejected"; b["result"]["failed_stage"] = "volkskammer"
			b["log"].append("%s: the Volkskammer refuses for the last time" % date_text(now()))
			_release_deals(b)
			_news("Volkskammer refuses", name + " – the bill is dead", "bad")
			return {"ok": true, "passed": false, "stage": "volkskammer"}
		b["vk_date"] = now() + int(p["vk_delay"])
		b["log"].append("%s: delegates of the bloc parties balk – new reading on %s" % [date_text(now()), date_text(int(b["vk_date"]))])
		_news("Volkskammer balks", "%s – new reading on %s. More momentum would help." % [name, date_text(int(b["vk_date"]))], "bad")
		return {"ok": true, "passed": false, "stage": "delayed"}
	b["stage"] = "passed"
	b["year"] = game.year()
	b["log"].append("%s: Volkskammer unanimous – in force 1 January %d" % [date_text(now()), game.year() + 2])
	for f in cfg["factions"]:
		var s := faction_line(f, b)
		if s < 0.0:
			add_discontent(f, float(p["law_against_line"]) * absf(s))
			rival.grudge(f, float(rival.p["grudges"]["law_against_line"]) * absf(s))
	_news("Law adopted", "%s – in force on 1 January %d" % [name, game.year() + 2], "good")
	return {"ok": true, "passed": true, "stage": "volkskammer"}


## Daily hook: hold the Politbüro session when it is due.
func on_day() -> Array:
	var out := []
	for b in bills_under_way():
		match b["stage"]:
			"consultation": if int(b["session"]) <= now(): out.append(vote(b))
			"zk": if int(b["zk_date"]) <= now(): out.append(zk_vote(b))
			"volkskammer": if int(b["vk_date"]) <= now(): out.append(vk_vote(b))
	if now() % 7 == 0:
		_maybe_bill_event()
	update_pledges(false)
	rival.on_day()
	return out


# ======================= law events =======================
## Which way a bill moves: liberal (towards reform, freedom, the market), hardline (back towards control).
func bill_direction(b: Dictionary) -> String:
	if is_core(b["key"]):
		var d := float(core_option(b["key"], int(b["level"]))["pos"]) - float(core_option(b["key"], level_of(b["key"], false))["pos"])
		return "liberal" if d > 0.0 else "hardline"
	var k := kind_of(b["key"], b["is_module"])
	var up: bool = step_of(b) > 0
	if k == "Hardline": return "hardline" if up else "liberal"
	return "liberal" if up else "hardline"


## Weekly: a bill under way may draw an event (at most max_per_bill per bill, each event once per bill).
func _maybe_bill_event() -> void:
	var bp: Dictionary = bill_events["params"]
	for b in bills_under_way():
		if b.get("events", []).size() >= int(bp["max_per_bill"]) or roll() > float(bp["chance_per_week"]): continue
		var dir := bill_direction(b)
		var kind := bill_kind(b)
		var pool := []
		for e in bill_events["events"]:
			if e["id"] in b.get("events", []): continue
			if not ("any" in e["for"] or dir in e["for"]): continue
			if e.has("kinds") and not kind in e["kinds"]: continue
			pool.append(e)
		if pool.is_empty(): continue
		var e: Dictionary = pool[mini(pool.size() - 1, int(roll() * pool.size()))].duplicate(true)
		if not b.has("events"): b["events"] = []
		b["events"].append(e["id"])
		var law := bill_name(b)
		e["text"] = e["text"].replace("{law}", law)
		e["bill_id"] = int(b["id"])
		events_out.append(e)
		return                                      # one event a week is enough


func take_bill_events() -> Array:
	var out := events_out; events_out = []
	return out


## Applies a law-event choice: the usual effects through Events, then momentum, climate and a chance roll.
## Returns the outcome text ("" if there was no roll).
func resolve_bill_event(e: Dictionary, idx: int, events) -> String:
	var o: Dictionary = e["options"][idx]
	var fx: Dictionary = o["effects"]
	events.choose(e, idx)
	_apply_bill_fx(e, fx)
	if not fx.has("chance"): return ""
	var ok: bool = roll() < float(fx["chance"]["p"])
	var sub: Dictionary = fx["chance"]["success" if ok else "failure"]
	events.choose({"title": e["title"], "options": [{"text": "success" if ok else "failure", "effects": sub}]}, 0)
	_apply_bill_fx(e, sub)
	var txt: String = o.get("outcomes", ["", ""])[0 if ok else 1] if o.get("outcomes", []).size() == 2 else ""
	_news("It worked" if ok else "It backfired", txt if txt != "" else e["title"], "good" if ok else "bad")
	return txt


func _apply_bill_fx(e: Dictionary, fx: Dictionary) -> void:
	if fx.has("climate"): add_climate(float(fx["climate"]))
	if fx.has("bill"):
		var b := bill(int(e.get("bill_id", -1)))
		if not b.is_empty():
			var cap := float(p["momentum_cap"])
			b["momentum"] = clampf(float(b.get("momentum", 0.0)) + float(fx["bill"]), -cap, cap)
			b["log"].append("%s: %s – momentum %+.1f" % [date_text(now()), e["title"], float(fx["bill"])])


# ======================= cadres =======================
func can_promote(f: String) -> String:
	if f == LOYALISTS or not st()["zk"].has(f): return "Not a faction"
	if int(st()["promoted_year"].get(f, 0)) == game.year(): return "Already promoted cadres against this faction this year"
	if int(st()["zk"][f]) - int(p["promote_seats"]) < int(p["zk_min_seats"]): return "Too few seats left"
	if float(game.state["macro"]["PB"]) < float(p["promote_cost"]): return "Not enough backing"
	return ""


## Promote your own cadres into the ZK at the expense of a faction.
func promote(f: String) -> Dictionary:
	var why := can_promote(f)
	if why != "": return {"ok": false, "error": why}
	game.state["macro"]["PB"] = float(game.state["macro"]["PB"]) - float(p["promote_cost"])
	st()["zk"][f] = int(st()["zk"][f]) - int(p["promote_seats"])
	st()["zk"][LOYALISTS] = int(st()["zk"][LOYALISTS]) + int(p["promote_seats"])
	st()["promoted_year"][f] = game.year()
	add_discontent(f, float(p["promote_discontent"]))
	rival.grudge(f, float(rival.p["grudges"]["promote"]))
	note("Cadre policy: %d ZK seats of %s go to your cadres" % [int(p["promote_seats"]), faction_name(f)])
	return {"ok": true}


func can_retire(id: String) -> String:
	var md := member_def(id)
	if md.is_empty() or md["faction"] == "LEADER": return "Not possible"
	if id == faction_leader(md["faction"]): return "Faction leaders cannot be retired"
	if id == rival.rival_id(): return "Your rival will not go quietly – see the Rival page"
	if int(st()["retired_year"]) == game.year(): return "Only one retirement per year"
	if float(game.state["macro"]["PB"]) < float(p["retire_cost"]): return "Not enough backing"
	return ""


## "Retired for health reasons": a loyal successor takes the seat.
func retire(id: String) -> Dictionary:
	var why := can_retire(id)
	if why != "": return {"ok": false, "error": why}
	var old := member_name(id)
	var office: String = str(member_def(id)["name"]).replace("[Placeholder] ", "")
	game.state["macro"]["PB"] = float(game.state["macro"]["PB"]) - float(p["retire_cost"])
	st()["retired_year"] = game.year()
	add_climate(float(p["retire_climate"]))
	add_discontent(member_def(id)["faction"], float(p["retire_discontent"]))
	rival.grudge(member_def(id)["faction"], float(rival.p["grudges"]["retire"]))
	rival.st()["supporters"].erase(id); rival.st()["known"].erase(id)
	st()["members"][id] = {"loyalty": float(p["successor_loyalty"]), "enemy": false, "file": false, "coerced": false,
		"successor": {"name": "[Placeholder] New " + office.to_lower(), "traits": ["loyal_follower"], "real": false}}
	_news("Retired for health reasons", "%s leaves the Politbüro; a loyal successor takes the seat" % old, "politburo")
	return {"ok": true}


## Party congress: the ZK is re-elected. Your cadres grow with your backing; restless factions mobilise.
func party_congress() -> void:
	var total := zk_total()
	var gs := clampi(roundi(total * float(game.state["macro"]["PB"]) / float(p["congress_pb_div"])), int(p["zk_min_seats"]), total / 2)
	var weights := {}
	var wsum := 0.0
	for f in cfg["factions"]:
		weights[f] = float(st()["zk"][f]) * (0.6 + float(st()["factions"][f]["discontent"]) / 125.0)
		wsum += weights[f]
	var left := total - gs
	var given := 0
	var fs: Array = cfg["factions"].keys()
	for i in fs.size():
		var f: String = fs[i]
		var n := left - given if i == fs.size() - 1 else maxi(int(p["zk_min_seats"]), roundi(left * weights[f] / wsum))
		st()["zk"][f] = n; given += n
	st()["zk"][LOYALISTS] = gs
	_news("Party congress", "The new Central Committee: %d of %d seats are your cadres" % [gs, total], "politburo")


# ======================= factions: discontent, demands, pledges =======================
func item_support(d: Dictionary) -> int:
	var step := int(d["level"]) - level_of(d["key"], d["module"])
	if step == 0: return 0
	var kind := kind_of(d["key"], d["module"])
	var n := 0
	for m in cfg["members"]:
		if m["faction"] != "LEADER" and stance(m["id"], kind) * step > 0.0: n += 1
	return n


func update_discontent() -> void:
	for f in cfg["factions"]:
		var fd: Dictionary = {}
		for x in game.reg.politburo["factions"]:
			if x["id"] == f: fd = x
		var g := 0.0
		for mdl in game.reg.modules:
			var s: float = fd["stance"].get(mdl["kind"], 0)
			g += (maxf(0.0, -s) * float(p["grievance_per_level"]) - maxf(0.0, s) * float(p["comfort_per_level"])) * game.module_level(mdl["key"])
		for pol in game.reg.policies:
			var s: float = fd["stance"].get(pol["kind"], 0)
			g += (maxf(0.0, -s) * float(p["grievance_per_level"]) - maxf(0.0, s) * float(p["comfort_per_level"])) * maxi(game.policy_level(pol["key"]), 0)
		for c in cfg["factions"][f]["conditions"]:
			var v: float = game.macro().get(c["stat"], 0.0)
			if (c["op"] == "<" and v < float(c["value"])) or (c["op"] == ">" and v > float(c["value"])):
				g += float(c["discontent"])
		var fs: Dictionary = st()["factions"][f]
		var mem := float(p["discontent_memory"])
		fs["discontent"] = clampf(mem * float(fs["discontent"]) + (1.0 - mem) * (float(p["discontent_base"]) + g), 0.0, 100.0)


func update_demands(new_year: bool) -> void:
	for f in cfg["factions"]:
		var fs: Dictionary = st()["factions"][f]
		var dem: Dictionary = fs["demand"]
		if not dem.is_empty():
			if item_met(dem["item"]):
				note("%s: demand fulfilled – %s" % [faction_name(f), dem["item"]["text"]])
				add_discontent(f, float(p["demand_fulfilled_discontent"]))
				for id in faction_members(f): add_loyalty(id, float(p["demand_fulfilled_loyalty"]))
				fs["demand"] = {}
			elif new_year and game.year() > int(dem["deadline"]):
				_news("Demand ignored", "%s: %s" % [faction_name(f), dem["item"]["text"]], "bad")
				add_discontent(f, float(p["demand_ignored_discontent"]))
				rival.grudge(f, float(rival.p["grudges"]["demand_ignored"]))
				for id in faction_members(f): add_loyalty(id, float(p["demand_ignored_loyalty"]))
				fs["demand"] = {}
			continue
		var disc: float = fs["discontent"]
		for item in cfg["factions"][f]["agenda"]:
			if item_met(item): continue
			var seats := item_support(item)
			var why := ""
			if disc >= float(p["demand_discontent"]): why = "high discontent"
			elif seats >= int(p["demand_majority_seats"]) and disc >= float(p["demand_majority_discontent"]): why = "%d members support it" % seats
			if why != "":
				fs["demand"] = {"item": item, "deadline": game.year() + 1, "reason": why}
				if new_year: _news("Politbüro demand", "%s: %s" % [faction_name(f), item["text"]])
				else: note("%s demands: %s (%s)" % [faction_name(f), item["text"], why])
				break


## Pledges from deals: kept when the item is in force; broken when the deadline passes.
func update_pledges(new_year: bool) -> void:
	var keep := []
	for pl in st()["pledges"]:
		var f: String = pl["faction"]
		if item_met(pl["item"]):
			add_discontent(f, float(p["pledge_kept_discontent"]))
			for id in faction_members(f): add_loyalty(id, float(p["pledge_kept_loyalty"]))
			_news("Pledge kept", "%s: %s" % [faction_name(f), pl["item"]["text"]], "good")
		elif new_year and game.year() >= int(pl["due"]):
			add_discontent(f, float(p["pledge_broken_discontent"]))
			rival.grudge(f, float(rival.p["grudges"]["pledge_broken"]))
			for id in faction_members(f): add_loyalty(id, float(p["pledge_broken_loyalty"]))
			_news("Pledge broken", "%s will not forget: %s" % [faction_name(f), pl["item"]["text"]], "bad")
		else:
			keep.append(pl)
	st()["pledges"] = keep


func coup_risk() -> bool:
	var n := 0
	for f in cfg["factions"]:
		if faction_backing(f) < float(p["coup_backing"]): n += 1
	return n >= int(p["coup_factions"])


## New year: enact passed bills, Stasi capacity, climate, discontent, demands, pledges, party congress.
func new_year() -> Array:
	ensure_state()
	var done := []
	for b in st()["bills"]:
		if b["stage"] == "passed" and game.year() > int(b["year"]):
			if is_core(b["key"]): Principles.set_option(game.state, game.reg, b["key"], core_option(b["key"], int(b["level"]))["id"])
			elif b["is_module"]: game.state["modules"]["level"][b["key"]] = int(b["level"])
			else: game.state["policies"]["intensity"][b["key"]] = Policies.level_to_intensity(game.reg, int(b["level"]))
			b["stage"] = "enacted"; b["log"].append("In force from 1 January %d" % (game.year() + 1))
			ceremonies.append(b)
			done.append(b)
	st()["stasi"] = minf(float(p["stasi_max"]), float(st()["stasi"]) + float(p["stasi_per_year"]) \
		+ round(float(p["stasi_per_repression"]) * float(game.state["policies"]["intensity"].get("REP", 0.0))))
	add_climate(-float(p["climate_decay"]))
	update_discontent()
	update_demands(true)
	update_pledges(true)
	rival.new_year()
	PlanSystem.apply_politics(self)
	if (game.year() + 1) in cfg["zk"]["congress_years"]: party_congress()
	return done


func next_congress() -> int:
	for y in cfg["zk"]["congress_years"]:
		if int(y) >= game.year() + 1: return int(y)
	return 0
