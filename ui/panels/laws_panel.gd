extends VBoxContainer
## Legislation with individual Politbüro members, faction backing/discontent,
## pressure-driven faction demands, and lobbying with visible odds.
##
## Data:  data/politburo_members.json  (members, factions, agendas, tuning)
##        data/personality_traits.json (trait effects)
##        data/politburo.json          (faction stance per policy kind)
## State: game.state["laws"] (JSON-safe, so save/load works; random rolls are seeded).
##
## Bill flow: draft (limited sessions per year) → lobby members → vote (majority of 21)
##            → in force on 1 January. Losers lose loyalty; laws against a faction's
##            line raise its discontent.
## Demands:   raised when a faction's discontent is very high, or when an agenda item
##            has a Politbüro majority and the faction is dissatisfied. Fulfil before
##            the deadline (end of next year) or face discontent and lost loyalty.
## The inner class Politics can later move to core/ unchanged.

const U := preload("res://ui/ui_util.gd")
const Registry := preload("res://core/registry.gd")
const Policies := preload("res://core/systems/policy_system.gd")


class Politics:
	var game
	var cfg: Dictionary       # politburo_members.json
	var traits: Dictionary    # trait id -> definition
	var p: Dictionary         # tuning params

	func _init(g) -> void:
		game = g
		cfg = Registry.load_json("res://data/politburo_members.json")
		traits = Registry.load_json("res://data/personality_traits.json")["traits"]
		p = cfg["params"]
		ensure_state()

	func ensure_state() -> void:
		if game.state.has("laws") and game.state["laws"].has("members"):
			return
		var members := {}
		for m in cfg["members"]:
			members[m["id"]] = {"loyalty": float(m["loyalty"]), "enemy": false}
		var factions := {}
		for f in cfg["factions"]:
			factions[f] = {"discontent": float(p["start_discontent"]), "demand": {}}
		game.state["laws"] = {"bills": [], "sessions": {}, "next_id": 1, "members": members, "factions": factions,
			"files": float(p["files_start"]), "seed": 1971, "rolls": 0, "log": []}

	func st() -> Dictionary: return game.state["laws"]
	func member_def(id: String) -> Dictionary:
		for m in cfg["members"]:
			if m["id"] == id: return m
		return {}
	func faction_name(f: String) -> String:
		for fd in game.reg.politburo["factions"]:
			if fd["id"] == f: return fd["name"]
		return "General Secretary"
	func note(t: String) -> void:
		st()["log"].append("%d: %s" % [game.year(), t])

	# ---------- traits ----------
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

	# ---------- factions ----------
	func faction_members(f: String) -> Array:
		var out := []
		for m in cfg["members"]:
			if m["faction"] == f: out.append(m["id"])
		return out

	func faction_backing(f: String) -> float:
		var s := 0.0
		var ids := faction_members(f)
		for id in ids: s += float(st()["members"][id]["loyalty"])
		return s / ids.size()

	func level_of(key: String, is_module: bool) -> int:
		return game.module_level(key) if is_module else maxi(game.policy_level(key), 0)

	func kind_of(key: String, is_module: bool) -> String:
		return (game.reg.module(key) if is_module else game.reg.policy(key))["kind"]

	func item_met(d: Dictionary) -> bool:
		var lvl := level_of(d["key"], d["module"])
		return lvl <= int(d["level"]) if d["op"] == "<=" else lvl >= int(d["level"])

	## Yearly: discontent from policies against the faction line and from the state of the country.
	func update_discontent() -> void:
		for f in cfg["factions"]:
			var fd: Dictionary = {}
			for x in game.reg.politburo["factions"]:
				if x["id"] == f: fd = x
			var g := 0.0
			for m in game.reg.modules:
				var s: float = fd["stance"].get(m["kind"], 0)
				g += (maxf(0.0, -s) * p["grievance_per_level"] - maxf(0.0, s) * p["comfort_per_level"]) * game.module_level(m["key"])
			for pol in game.reg.policies:
				var s: float = fd["stance"].get(pol["kind"], 0)
				g += (maxf(0.0, -s) * p["grievance_per_level"] - maxf(0.0, s) * p["comfort_per_level"]) * maxi(game.policy_level(pol["key"]), 0)
			for c in cfg["factions"][f]["conditions"]:
				var v: float = game.macro().get(c["stat"], 0.0)
				if (c["op"] == "<" and v < float(c["value"])) or (c["op"] == ">" and v > float(c["value"])):
					g += float(c["discontent"])
			var fs: Dictionary = st()["factions"][f]
			fs["discontent"] = clampf(p["discontent_memory"] * float(fs["discontent"]) + (1.0 - p["discontent_memory"]) * (p["discontent_base"] + g), 0.0, 100.0)

	func add_discontent(f: String, v: float) -> void:
		if st()["factions"].has(f):
			st()["factions"][f]["discontent"] = clampf(float(st()["factions"][f]["discontent"]) + v, 0.0, 100.0)

	func add_loyalty(id: String, v: float) -> void:
		st()["members"][id]["loyalty"] = clampf(float(st()["members"][id]["loyalty"]) + v, 0.0, 100.0)

	## Seats that would vote for an agenda item if it were a bill now.
	func item_support(d: Dictionary) -> int:
		var from := level_of(d["key"], d["module"])
		var step := int(d["level"]) - from
		if step == 0: return 0
		var kind := kind_of(d["key"], d["module"])
		var n := 0
		for m in cfg["members"]:
			if m["faction"] != "LEADER" and stance(m["id"], kind) * step > 0.0: n += 1
		return n

	## Raises, fulfils or expires demands. Called on refresh and at each new year.
	func update_demands(new_year: bool) -> void:
		for f in cfg["factions"]:
			var fs: Dictionary = st()["factions"][f]
			var dem: Dictionary = fs["demand"]
			if not dem.is_empty():
				if item_met(dem["item"]):
					note("%s: demand fulfilled – %s" % [faction_name(f), dem["item"]["text"]])
					add_discontent(f, p["demand_fulfilled_discontent"])
					for id in faction_members(f): add_loyalty(id, p["demand_fulfilled_loyalty"])
					fs["demand"] = {}
				elif new_year and game.year() > int(dem["deadline"]):
					note("%s: demand ignored – %s" % [faction_name(f), dem["item"]["text"]])
					add_discontent(f, p["demand_ignored_discontent"])
					for id in faction_members(f): add_loyalty(id, p["demand_ignored_loyalty"])
					fs["demand"] = {}
				continue
			var disc: float = fs["discontent"]
			for item in cfg["factions"][f]["agenda"]:
				if item_met(item): continue
				var seats := item_support(item)
				var why := ""
				if disc >= p["demand_discontent"]: why = "high discontent"
				elif seats >= int(p["demand_majority_seats"]) and disc >= p["demand_majority_discontent"]: why = "%d members support it" % seats
				if why != "":
					fs["demand"] = {"item": item, "deadline": game.year() + 1, "reason": why}
					note("%s demands: %s (%s)" % [faction_name(f), item["text"], why])
					break

	func coup_risk() -> bool:
		var n := 0
		for f in cfg["factions"]:
			if faction_backing(f) < p["coup_backing"]: n += 1
		return n >= int(p["coup_factions"])

	# ---------- bills ----------
	func sessions_left() -> int:
		return int(p["sessions_per_year"]) - int(st()["sessions"].get(str(game.year()), 0))

	func draft(key: String, is_module: bool, level: int) -> Dictionary:
		if sessions_left() <= 0: return {"ok": false, "error": "No Politbüro session left this year"}
		if level == level_of(key, is_module): return {"ok": false, "error": "That is already the current level"}
		for b in st()["bills"]:
			if b["key"] == key and b["stage"] in ["draft", "passed"]: return {"ok": false, "error": "A bill on this topic is already pending"}
		var bill := {"id": int(st()["next_id"]), "key": key, "is_module": is_module, "level": level, "stage": "draft",
			"year": game.year(), "won": {}, "tried": {}, "log": ["Drafted %d" % game.year()]}
		st()["next_id"] = int(st()["next_id"]) + 1
		st()["sessions"][str(game.year())] = int(st()["sessions"].get(str(game.year()), 0)) + 1
		st()["bills"].append(bill)
		return {"ok": true}

	func score(id: String, bill: Dictionary) -> float:
		var step := int(bill["level"]) - level_of(bill["key"], bill["is_module"])
		var md := member_def(id)
		var disc: float = st()["factions"][md["faction"]]["discontent"] if st()["factions"].has(md["faction"]) else 0.0
		return stance(id, kind_of(bill["key"], bill["is_module"])) * step + (float(st()["members"][id]["loyalty"]) - 50.0) / 25.0 - (disc - 50.0) / 50.0

	## Votes of all members: id -> true/false.
	func votes(bill: Dictionary) -> Dictionary:
		var out := {}
		var leader_vote := {}
		for f in cfg["factions"]:
			var lid: String = cfg["factions"][f]["leader"]
			leader_vote[f] = bill["won"].has(lid) or score(lid, bill) > 0.0
		for m in cfg["members"]:
			var id: String = m["id"]
			if m["faction"] == "LEADER": out[id] = true; continue
			if bill["won"].has(id): out[id] = true; continue
			if st()["members"][id]["enemy"]: out[id] = false; continue
			var sc := score(id, bill)
			var disc := clampf(float(m["discipline"]) + float(mod(id, "discipline")), 0.0, 1.0)
			if id != cfg["factions"][m["faction"]]["leader"] and disc >= p["discipline_follow"] and absf(sc) < p["follow_threshold"]:
				out[id] = leader_vote[m["faction"]]
			else:
				out[id] = sc > 0.0
		return out

	## Chance of each lobbying action on a member (−1 = not possible).
	func chances(id: String, bill: Dictionary) -> Dictionary:
		var md := member_def(id)
		var opp := maxf(0.0, -stance(id, kind_of(bill["key"], bill["is_module"])) * (int(bill["level"]) - level_of(bill["key"], bill["is_module"])))
		var loy: float = st()["members"][id]["loyalty"]
		var c := {}
		c["persuade"] = clampf(p["persuade_base"] + float(mod(id, "persuade")) + (loy - 50.0) / 200.0 - 0.12 * opp, 0.05, 0.95)
		c["patronage"] = clampf(p["patronage_base"] + float(mod(id, "patronage")) - 0.05 * opp, 0.05, 0.95)
		c["blackmail"] = clampf(p["blackmail_base"], 0.05, 0.95) if mod(id, "blackmailable", false) and not md["real"] else -1.0
		c["moscow"] = clampf(p["moscow_base"] + (p["moscow_faction_bonus"] if md["faction"] == "MOS" else 0.0) + float(mod(id, "moscow")) - 0.05 * opp, 0.05, 0.95)
		return c

	func roll() -> float:
		var r := RandomNumberGenerator.new()
		r.seed = hash("%d:%d" % [int(st()["seed"]), int(st()["rolls"])])
		st()["rolls"] = int(st()["rolls"]) + 1
		return r.randf()

	func lobby(bill: Dictionary, id: String, action: String) -> Dictionary:
		if bill["stage"] != "draft": return {"ok": false, "error": "Only drafts can be lobbied"}
		var key: String = id + ":" + action
		if bill["tried"].has(key): return {"ok": false, "error": "Already tried this on this bill"}
		var ch: float = chances(id, bill)[action]
		if ch < 0.0: return {"ok": false, "error": "Not possible"}
		var m: Dictionary = game.state["macro"]
		match action:
			"persuade":
				if float(m["PB"]) < p["persuade_cost_backing"]: return {"ok": false, "error": "Not enough backing"}
				m["PB"] = float(m["PB"]) - p["persuade_cost_backing"]
			"patronage":
				if float(game.state["stock"]["RAW"]) < p["patronage_cost_raw"]: return {"ok": false, "error": "Not enough raw materials for favours"}
				game.state["stock"]["RAW"] = float(game.state["stock"]["RAW"]) - p["patronage_cost_raw"]
			"blackmail":
				if float(st()["files"]) < 1.0: return {"ok": false, "error": "No Stasi file available"}
				st()["files"] = float(st()["files"]) - 1.0
			"moscow":
				m["MB"] = float(m["MB"]) - p["moscow_cost_relations"]
		bill["tried"][key] = true
		var name: String = member_def(id)["name"]
		var success := roll() < ch
		if success:
			bill["won"][id] = true
			bill["log"].append("%s won over by %s" % [name, action])
		else:
			bill["log"].append("%s: %s failed" % [name, action])
			if action == "persuade": add_loyalty(id, p["persuade_fail_loyalty"])
		if action == "blackmail" and roll() < p["blackmail_backlash"] * float(mod(id, "backlash_mult", 1.0)) * _faction_backlash(id):
			add_loyalty(id, p["backlash_loyalty"] * float(mod(id, "grudge_mult", 1.0)))
			st()["members"][id]["enemy"] = true
			add_discontent(member_def(id)["faction"], p["backlash_discontent"])
			m["PB"] = float(m["PB"]) + p["backlash_backing"]
			bill["won"].erase(id)
			bill["log"].append("BACKLASH: %s turns against you" % name)
			note("Blackmail backfired: %s is now an enemy" % name)
		elif action == "patronage" and success and member_def(id)["traits"].has("ambitious"):
			add_loyalty(id, -1.0)
		return {"ok": true, "success": success}

	func _faction_backlash(id: String) -> float:
		var lid: String = cfg["factions"][member_def(id)["faction"]]["leader"]
		return float(mod(lid, "faction_backlash_mult", 1.0))

	func vote(bill: Dictionary) -> Dictionary:
		var v := votes(bill)
		var yes := 0
		for id in v: if v[id]: yes += 1
		var passed := yes * 2 > v.size()
		bill["stage"] = "passed" if passed else "rejected"
		bill["year"] = game.year()
		bill["log"].append("Politbüro %d/%d – %s" % [yes, v.size(), "passed, Volkskammer unanimous, in force 1 Jan %d" % (game.year() + 1) if passed else "rejected"])
		var kind := kind_of(bill["key"], bill["is_module"])
		var step := int(bill["level"]) - level_of(bill["key"], bill["is_module"])
		for id in v:
			if id == "HONECKER": continue
			add_loyalty(id, p["winner_loyalty"] if v[id] == passed else p["loser_loyalty"])
		if passed:
			for f in cfg["factions"]:
				var s: float = 0.0
				for x in game.reg.politburo["factions"]:
					if x["id"] == f: s = float(x["stance"].get(kind, 0))
				if s * step < 0.0: add_discontent(f, 5.0 * absf(s * step))
		return {"ok": true, "passed": passed}

	## New year: enact passed bills, Stasi files, discontent, demands.
	func new_year() -> Array:
		ensure_state()
		var done := []
		for b in st()["bills"]:
			if b["stage"] == "passed" and game.year() > int(b["year"]):
				if b["is_module"]: game.state["modules"]["level"][b["key"]] = int(b["level"])
				else: game.state["policies"]["intensity"][b["key"]] = Policies.level_to_intensity(game.reg, int(b["level"]))
				b["stage"] = "enacted"; b["log"].append("In force from %d" % (game.year() + 1))
				done.append(b)
		st()["files"] = float(st()["files"]) + p["files_per_year"] + round(p["files_per_repression"] * float(game.state["policies"]["intensity"].get("REP", 0.0)))
		update_discontent()
		update_demands(true)
		return done


# ======================= UI =======================

var game
var pol: Politics
var topics := []
var topic_pick: OptionButton
var level_pick: OptionButton
var head: RichTextLabel
var factions_box: VBoxContainer
var message: Label
var bills_box: VBoxContainer
var log_label: RichTextLabel
const ACTION_NAMES := {"persuade": "Persuade", "patronage": "Favours", "blackmail": "Blackmail", "moscow": "Moscow"}


func setup(g) -> void:
	game = g
	pol = Politics.new(game)
	game.year_advanced.connect(func(_s): _new_year())
	head = U.rich(1300, 14); add_child(head)
	add_child(U.label("Factions", 16))
	factions_box = VBoxContainer.new(); add_child(factions_box)
	add_child(HSeparator.new())
	var bar := HBoxContainer.new(); add_child(bar)
	bar.add_child(U.label("New bill: "))
	topic_pick = OptionButton.new(); bar.add_child(topic_pick)
	for m in game.reg.modules: topics.append([m["key"], true, m["name"]])
	for x in game.reg.policies: topics.append([x["key"], false, x["name"]])
	for t in topics: topic_pick.add_item(t[2])
	level_pick = OptionButton.new()
	for l in ["→ Off / 0", "→ Level 1", "→ Level 2", "→ Level 3"]: level_pick.add_item(l)
	level_pick.select(1); bar.add_child(level_pick)
	bar.add_child(U.button("Draft bill", func(): var t: Array = topics[topic_pick.selected]; _show(pol.draft(t[0], t[1], level_pick.selected))))
	message = U.label("", 13); add_child(message)
	bills_box = VBoxContainer.new(); add_child(bills_box)
	add_child(U.label("Politbüro log", 16))
	log_label = U.rich(1300, 12); add_child(log_label)


func _new_year() -> void:
	pol.ensure_state()
	for b in pol.new_year():
		message.text = "Law in force: %s → level %d" % [topic_name(b), b["level"]]
		U.set_color(message, Color(0, 0.5, 0))


func topic_name(b: Dictionary) -> String:
	return (game.reg.module(b["key"]) if b["is_module"] else game.reg.policy(b["key"]))["name"]


func _show(r: Dictionary) -> void:
	if r.has("success"):
		message.text = "Success." if r["success"] else "Failed."
		U.set_color(message, Color(0, 0.5, 0) if r["success"] else Color(0.75, 0, 0))
	else:
		message.text = "Done." if r["ok"] else r["error"]
		U.set_color(message, Color(0, 0.5, 0) if r["ok"] else Color(0.75, 0, 0))
	game.state_changed.emit()


func _demand_bill(f: String) -> void:
	var it: Dictionary = pol.st()["factions"][f]["demand"]["item"]
	_show(pol.draft(it["key"], it["module"], int(it["level"])))


func refresh() -> void:
	pol.ensure_state()
	pol.update_demands(false)
	var s: Dictionary = pol.st()
	head.text = "[b]Politbüro[/b] – your backing (political capital) [b]%.0f[/b] · sessions left in %d: [b]%d[/b] · Stasi files [b]%.0f[/b] · raw materials for favours %.1f · Moscow relations %.0f%s" % [
		game.macro()["PB"], game.year(), pol.sessions_left(), s["files"], game.state["stock"]["RAW"], game.macro()["MB"],
		"   [color=#%s][b]COUP RISK: several factions have turned against you[/b][/color]" % U.BAD if pol.coup_risk() else ""]
	for c in factions_box.get_children(): c.queue_free()
	for f in pol.cfg["factions"]:
		var row := HBoxContainer.new(); factions_box.add_child(row)
		var fs: Dictionary = s["factions"][f]
		var t := U.rich(900, 13)
		var disc: float = fs["discontent"]
		var dcol := U.BAD if disc >= 60 else ("b26a00" if disc >= 40 else U.GOOD)
		var txt := "[b]%s[/b] (leader %s, %d members) · backing %.0f · discontent [color=#%s][b]%.0f[/b][/color]" % [
			pol.faction_name(f), pol.member_def(pol.cfg["factions"][f]["leader"])["name"], pol.faction_members(f).size(), pol.faction_backing(f), dcol, disc]
		if not fs["demand"].is_empty():
			txt += "\n    [color=#%s]DEMAND: %s – deadline end of %d (%s)[/color]" % [U.BAD, fs["demand"]["item"]["text"], fs["demand"]["deadline"], fs["demand"]["reason"]]
		t.text = txt; row.add_child(t)
		if not fs["demand"].is_empty():
			row.add_child(U.button("Put demand on the agenda", _demand_bill.bind(f)))
	for c in bills_box.get_children(): c.queue_free()
	var bills: Array = s["bills"].duplicate(); bills.reverse()
	for b in bills:
		var box := VBoxContainer.new(); bills_box.add_child(box)
		var col: String = {"draft": "1565c0", "passed": U.GOOD, "enacted": U.GOOD, "rejected": U.BAD}[b["stage"]]
		var title := U.rich(1300, 14)
		title.text = "[b]Bill %d: %s → level %d[/b]  [color=#%s][b]%s[/b][/color]\n[color=#%s]%s[/color]" % [b["id"], topic_name(b), b["level"], col, b["stage"].to_upper(), U.MUTED, " · ".join(b["log"])]
		box.add_child(title)
		if b["stage"] != "draft":
			box.add_child(HSeparator.new()); continue
		var v: Dictionary = pol.votes(b)
		var yes := 0
		for id in v: if v[id]: yes += 1
		var sum := U.rich(1300, 13)
		sum.text = "Expected: [b]%d/%d[/b] for – needs %d" % [yes, v.size(), v.size() / 2 + 1]
		box.add_child(sum)
		var grid := GridContainer.new(); grid.columns = 2; box.add_child(grid)
		for m in pol.cfg["members"]:
			var id: String = m["id"]
			var ml := U.rich(560, 12)
			var tr := []
			for t in m["traits"]: tr.append(pol.traits[t]["name"])
			ml.text = "[color=#%s]%s[/color] %s [color=#%s](%s · loyalty %.0f%s%s)[/color]" % [U.GOOD if v[id] else U.BAD, "✔" if v[id] else "✘", m["name"], U.MUTED,
				m["faction"], s["members"][id]["loyalty"], (" · " + ", ".join(tr)) if tr.size() > 0 else "", " · ENEMY" if s["members"][id]["enemy"] else ""]
			grid.add_child(ml)
			var acts := HBoxContainer.new(); grid.add_child(acts)
			if not v[id] and not s["members"][id]["enemy"]:
				var ch: Dictionary = pol.chances(id, b)
				for a in ["persuade", "patronage", "blackmail", "moscow"]:
					if ch[a] < 0.0 or b["tried"].has(id + ":" + a): continue
					var btn := U.button("%s %d%%" % [ACTION_NAMES[a], roundi(ch[a] * 100.0)], func(): _show(pol.lobby(b, id, a)))
					btn.add_theme_font_size_override("font_size", 11); acts.add_child(btn)
		var row := HBoxContainer.new(); box.add_child(row)
		row.add_child(U.button("Put to vote", func(): _show(pol.vote(b))))
		row.add_child(U.button("Withdraw", func(): b["stage"] = "rejected"; b["log"].append("Withdrawn"); _show({"ok": true})))
		box.add_child(HSeparator.new())
	var lg: Array = s["log"].slice(maxi(0, s["log"].size() - 12))
	lg.reverse()
	log_label.text = "\n".join(lg)
