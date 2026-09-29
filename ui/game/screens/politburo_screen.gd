extends "res://ui/game/screens/screen_base.gd"
## Politbüro & policy screen. Submenus keep each view small:
##   Overview  – your standing, factions (backing, discontent, demands)
##   Bills     – bill list (left) + selected bill (right): vote by faction, lobby per faction
##   New bill  – category → policy → target level → draft
##   Policies  – what is in force now
##   Members   – all members, filter by faction, detail with traits
##   Demands   – open faction demands
## Logic lives in the Politics class (ui/panels/laws_panel.gd) and core/game.gd.

const ACTION_NAMES := {"persuade": "Persuade", "patronage": "Favours", "blackmail": "Blackmail", "moscow": "Moscow"}
const KIND_ORDER := ["Structural reform", "Ownership", "Hard currency", "Purchasing power", "Economic reform", "Programme", "Social policy", "Hardline"]

var sel_bill := -1
var open_faction := ""
var sel_kind := ""
var sel_topic := []        # [key, is_module]
var sel_level := 1
var member_filter := ""
var sel_member := ""
var msg := ""


func build() -> void:
	title = "Politbüro"; icon_name = "politburo"; subtitle = "Central Committee of the SED – bills, factions and members"
	add_page("overview", "Overview", _overview)
	add_page("bills", "Bills", _bills)
	add_page("new", "New bill", _new_bill)
	add_page("policies", "Policies in force", _policies)
	add_page("members", "Members", _members)
	add_page("demands", "Demands", _demands)


func _act(r: Dictionary) -> void:
	if r.has("success"): msg = "Success." if r["success"] else "Failed."
	else: msg = "" if r["ok"] else r["error"]
	game.state_changed.emit()


func _draft(key: String, is_module: bool, level: int) -> void:
	var r: Dictionary = pol.draft(key, is_module, level)
	if r["ok"]:
		sel_bill = int(pol.st()["bills"][-1]["id"])
		show_page("bills")
		game.state_changed.emit()
	else:
		_act(r)


func _message(parent: Control) -> void:
	if msg != "":
		parent.add_child(T.label(msg, 14, T.BAD if msg != "Success." else T.GOOD))
		msg = ""


func _topic_def(key: String, is_module: bool) -> Dictionary:
	return game.reg.module(key) if is_module else game.reg.policy(key)


# ---------------- Overview ----------------
func _overview(c: Control) -> void:
	var s: Dictionary = pol.st()
	var head := T.rich("Your backing (political capital): [b]%.0f[/b]    Sessions left in %d: [b]%d[/b]    Stasi files: [b]%.0f[/b]    Moscow relations: [b]%.0f[/b]" % [
		game.macro()["PB"], game.year() + 1, pol.sessions_left(), s["files"], game.macro()["MB"]], 15)
	c.add_child(head)
	if pol.coup_risk():
		c.add_child(T.label("Coup risk: several factions have turned against you.", 16, T.BAD))
	section(c, "Factions")
	var grid := GridContainer.new(); grid.columns = 2; grid.add_theme_constant_override("h_separation", 16); c.add_child(grid)
	for f in pol.cfg["factions"]:
		var card := PanelContainer.new(); card.custom_minimum_size = Vector2(420, 150); grid.add_child(card)
		var v := VBoxContainer.new(); card.add_child(v)
		v.add_child(T.label(pol.faction_name(f), 17))
		v.add_child(T.label("Leader: %s · %d members" % [pol.member_def(pol.cfg["factions"][f]["leader"])["name"], pol.faction_members(f).size()], 13, T.MUTED))
		var fs: Dictionary = s["factions"][f]
		for row in [["Backing", pol.faction_backing(f), T.GOOD], ["Discontent", float(fs["discontent"]), T.BAD]]:
			var h := HBoxContainer.new(); v.add_child(h)
			var l := T.label("%s %.0f" % [row[0], row[1]], 13); l.custom_minimum_size.x = 120; h.add_child(l)
			h.add_child(T.bar(row[1], 100.0, row[2], 240))
		if not fs["demand"].is_empty():
			v.add_child(T.label("Demand: " + fs["demand"]["item"]["text"], 13, T.BAD))
		var b := HBoxContainer.new(); v.add_child(b)
		b.add_child(T.button("Members", func(): member_filter = f; show_page("members")))
		if not fs["demand"].is_empty():
			b.add_child(T.button("Demands", func(): show_page("demands")))


# ---------------- Bills ----------------
func _bills(c: Control) -> void:
	_message(c)
	var bills: Array = pol.st()["bills"]
	if bills.is_empty():
		c.add_child(T.label("No bills yet.", 14, T.MUTED))
		c.add_child(T.button("Draft a new bill", func(): show_page("new")))
		return
	if sel_bill == -1 or not bills.any(func(b): return int(b["id"]) == sel_bill):
		sel_bill = int(bills[-1]["id"])
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 16); c.add_child(row)
	var list := VBoxContainer.new(); list.custom_minimum_size.x = 260; row.add_child(list)
	var rev := bills.duplicate(); rev.reverse()
	for b in rev:
		var name: String = _topic_def(b["key"], b["is_module"])["name"]
		var btn := T.button("#%d %s\n→ level %d · %s" % [b["id"], name.left(26), b["level"], b["stage"]], func(): sel_bill = int(b["id"]); open_faction = ""; refresh())
		btn.toggle_mode = true; btn.set_pressed_no_signal(int(b["id"]) == sel_bill); btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		list.add_child(btn)
	var detail := VBoxContainer.new(); detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(detail)
	for b in bills:
		if int(b["id"]) == sel_bill: _bill_detail(detail, b)


func _bill_detail(c: Control, b: Dictionary) -> void:
	var d := _topic_def(b["key"], b["is_module"])
	c.add_child(T.label("%s → level %d" % [d["name"], b["level"]], 18))
	c.add_child(T.rich("[color=#%s]%s[/color]" % [T.hex(T.MUTED), d["description"]], 13))
	c.add_child(T.label("Stage: " + b["stage"].to_upper(), 14, T.ACCENT))
	if b["stage"] != "draft":
		c.add_child(T.rich(" · ".join(b["log"]), 13))
		return
	var v: Dictionary = pol.votes(b)
	var yes := 0
	for id in v: if v[id]: yes += 1
	c.add_child(T.rich("Expected vote: [b]%d / %d[/b] (needs %d)" % [yes, v.size(), v.size() / 2 + 1], 15))
	c.add_child(T.bar(yes, v.size(), T.GOOD if yes * 2 > v.size() else T.BAD, 420))
	for f in pol.cfg["factions"]:
		var ids: Array = pol.faction_members(f)
		var fy := 0
		for id in ids: if v[id]: fy += 1
		var h := HBoxContainer.new(); c.add_child(h)
		var l := T.label("%s: %d / %d for" % [pol.faction_name(f), fy, ids.size()], 14, T.GOOD if fy * 2 > ids.size() else T.BAD)
		l.custom_minimum_size.x = 300; h.add_child(l)
		if fy < ids.size():
			h.add_child(T.button("Hide lobbying" if open_faction == f else "Lobby this faction", func(): open_faction = "" if open_faction == f else f; refresh()))
		if open_faction == f:
			for id in ids:
				if v[id] or pol.st()["members"][id]["enemy"]: continue
				var mrow := HBoxContainer.new(); c.add_child(mrow)
				var ml := T.label("      %s (loyalty %.0f)" % [pol.member_def(id)["name"], pol.st()["members"][id]["loyalty"]], 13); ml.custom_minimum_size.x = 380; mrow.add_child(ml)
				var ch: Dictionary = pol.chances(id, b)
				for a in ["persuade", "patronage", "blackmail", "moscow"]:
					if ch[a] < 0.0 or b["tried"].has(id + ":" + a): continue
					mrow.add_child(T.button("%s %d%%" % [ACTION_NAMES[a], roundi(ch[a] * 100.0)], func(): _act(pol.lobby(b, id, a))))
	var actions := HBoxContainer.new(); c.add_child(actions)
	actions.add_child(T.button("Put to vote", func(): _act(pol.vote(b)), 160))
	actions.add_child(T.button("Withdraw", func(): b["stage"] = "rejected"; b["log"].append("Withdrawn"); _act({"ok": true})))
	c.add_child(T.rich("[color=#%s]%s[/color]" % [T.hex(T.MUTED), " · ".join(b["log"])], 12))


# ---------------- New bill ----------------
func _new_bill(c: Control) -> void:
	_message(c)
	c.add_child(T.label("Sessions left in %d: %d" % [game.year() + 1, pol.sessions_left()], 14, T.MUTED))
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 16); c.add_child(row)
	var kinds := VBoxContainer.new(); kinds.custom_minimum_size.x = 180; row.add_child(kinds)
	for k in KIND_ORDER:
		var b := T.button(k, func(): sel_kind = k; sel_topic = []; refresh()); b.toggle_mode = true
		b.set_pressed_no_signal(k == sel_kind); b.alignment = HORIZONTAL_ALIGNMENT_LEFT; kinds.add_child(b)
	var topics := VBoxContainer.new(); topics.custom_minimum_size.x = 300; row.add_child(topics)
	if sel_kind == "":
		topics.add_child(T.label("Choose a category.", 14, T.MUTED))
	for m in game.reg.modules + game.reg.policies:
		if m["kind"] != sel_kind: continue
		var is_mod: bool = m.has("levels")
		var key: String = m["key"]
		var b := T.button("%s  (now %d)" % [m["name"], pol.level_of(key, is_mod)], func(): sel_topic = [key, is_mod]; sel_level = mini(pol.level_of(key, is_mod) + 1, 3); refresh())
		b.toggle_mode = true; b.set_pressed_no_signal(sel_topic.size() > 0 and sel_topic[0] == key)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.clip_text = true; topics.add_child(b)
	var detail := VBoxContainer.new(); detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(detail)
	if sel_topic.is_empty():
		return
	var d := _topic_def(sel_topic[0], sel_topic[1])
	var cur: int = pol.level_of(sel_topic[0], sel_topic[1])
	detail.add_child(T.label(d["name"], 17))
	detail.add_child(T.rich(d["description"], 13))
	if sel_topic[1]:
		for i in 4:
			detail.add_child(T.rich("%s%d: %s" % ["[b]" if i == sel_level else "", i, d["levels"][i] + ("[/b]" if i == sel_level else "")], 12))
	var lv := HBoxContainer.new(); detail.add_child(lv)
	lv.add_child(T.label("Target level: ", 14))
	for i in 4:
		var b := T.button(str(i), func(): sel_level = i; refresh(), 44); b.toggle_mode = true
		b.set_pressed_no_signal(i == sel_level); b.disabled = i == cur; lv.add_child(b)
	var preview := {"key": sel_topic[0], "is_module": sel_topic[1], "level": sel_level, "won": {}, "tried": {}}
	var v: Dictionary = pol.votes(preview)
	var yes := 0
	for id in v: if v[id]: yes += 1
	detail.add_child(T.rich("Expected support today: [b]%d / %d[/b]" % [yes, v.size()], 14))
	detail.add_child(T.bar(yes, v.size(), T.GOOD if yes * 2 > v.size() else T.BAD, 300))
	detail.add_child(T.button("Draft bill", _draft.bind(sel_topic[0], sel_topic[1], sel_level), 200))


# ---------------- Policies in force ----------------
func _policies(c: Control) -> void:
	for k in KIND_ORDER:
		var rows := []
		for m in game.reg.modules + game.reg.policies:
			if m["kind"] == k: rows.append(m)
		if rows.is_empty(): continue
		section(c, k)
		for m in rows:
			var is_mod: bool = m.has("levels")
			var lvl: int = pol.level_of(m["key"], is_mod)
			var h := HBoxContainer.new(); c.add_child(h)
			var l := T.label(m["name"], 14, T.INK if lvl > 0 else T.MUTED); l.custom_minimum_size.x = 420; h.add_child(l)
			h.add_child(T.bar(lvl, 3.0, T.ACCENT, 120))
			h.add_child(T.label("  " + (m["levels"][lvl] if is_mod else game.reg.level_names[lvl]), 12, T.MUTED))


# ---------------- Members ----------------
func _members(c: Control) -> void:
	var fl := HBoxContainer.new(); c.add_child(fl)
	for f in [""] + pol.cfg["factions"].keys():
		var b := T.button("All" if f == "" else pol.faction_name(f), func(): member_filter = f; refresh())
		b.toggle_mode = true; b.set_pressed_no_signal(f == member_filter); fl.add_child(b)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 16); c.add_child(row)
	var list := VBoxContainer.new(); list.custom_minimum_size.x = 520; row.add_child(list)
	for m in pol.cfg["members"]:
		if member_filter != "" and m["faction"] != member_filter: continue
		var ms: Dictionary = pol.st()["members"][m["id"]]
		var h := HBoxContainer.new(); list.add_child(h)
		var b := T.button(m["name"], func(): sel_member = m["id"]; refresh(), 330)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.toggle_mode = true; b.set_pressed_no_signal(sel_member == m["id"]); h.add_child(b)
		h.add_child(T.bar(float(ms["loyalty"]), 100.0, T.GOOD if float(ms["loyalty"]) >= 50.0 else T.WARN, 120))
		if ms["enemy"]: h.add_child(T.label(" enemy", 12, T.BAD))
	var detail := VBoxContainer.new(); detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(detail)
	if sel_member == "":
		detail.add_child(T.label("Select a member.", 14, T.MUTED)); return
	var md: Dictionary = pol.member_def(sel_member)
	detail.add_child(T.label(md["name"], 18))
	detail.add_child(T.label("%s · loyalty %.0f · discipline %.1f%s" % [pol.faction_name(md["faction"]), pol.st()["members"][sel_member]["loyalty"], md["discipline"], " · historical person" if md["real"] else ""], 13, T.MUTED))
	section(detail, "Traits")
	if md["traits"].is_empty(): detail.add_child(T.label("None", 13, T.MUTED))
	for t in md["traits"]:
		detail.add_child(T.rich("[b]%s[/b] – %s" % [pol.traits[t]["name"], pol.traits[t]["description"]], 13))


# ---------------- Demands ----------------
func _demands(c: Control) -> void:
	_message(c)
	var any := false
	for f in pol.cfg["factions"]:
		var dem: Dictionary = pol.st()["factions"][f]["demand"]
		if dem.is_empty(): continue
		any = true
		var card := PanelContainer.new(); c.add_child(card)
		var v := VBoxContainer.new(); card.add_child(v)
		v.add_child(T.label("%s: %s" % [pol.faction_name(f), dem["item"]["text"]], 16))
		v.add_child(T.label("Deadline: end of %d · raised because of %s" % [dem["deadline"], dem["reason"]], 13, T.MUTED))
		v.add_child(T.label("Fulfil it: loyalty up, discontent down. Ignore it: the opposite.", 13, T.MUTED))
		var it: Dictionary = dem["item"]
		v.add_child(T.button("Put on the agenda (draft bill)", _draft.bind(it["key"], it["module"], int(it["level"]))))
	if not any:
		c.add_child(T.label("No open demands. Factions raise demands when discontent is high or when one of their goals has a majority.", 14, T.MUTED))
