extends VBoxContainer
## Test bench view of the Politbüro (core/politics.gd): factions, ZK seats, bills with lobbying.
## The player UI is ui/game/screens/politburo_screen.gd.

const U := preload("res://ui/ui_util.gd")
const Politics := preload("res://core/politics.gd")

var game
var pol
var topics := []
var topic_pick: OptionButton
var level_pick: OptionButton
var framing_pick: OptionButton
var head: RichTextLabel
var message: Label
var bills_box: VBoxContainer
var log_label: RichTextLabel


func setup(g) -> void:
	game = g
	pol = Politics.new(game)
	game.year_advanced.connect(func(_s): pol.new_year())
	head = U.rich(1300, 13); add_child(head)
	var bar := HBoxContainer.new(); add_child(bar)
	bar.add_child(U.label("New bill: "))
	topic_pick = OptionButton.new(); bar.add_child(topic_pick)
	for m in game.reg.modules: topics.append([m["key"], true, m["name"]])
	for x in game.reg.policies: topics.append([x["key"], false, x["name"]])
	for t in topics: topic_pick.add_item(t[2])
	level_pick = OptionButton.new()
	for l in ["→ 0", "→ 1", "→ 2", "→ 3"]: level_pick.add_item(l)
	level_pick.select(1); bar.add_child(level_pick)
	framing_pick = OptionButton.new(); bar.add_child(framing_pick)
	for f in pol.cfg["framings"]: framing_pick.add_item(f["name"])
	bar.add_child(U.button("Draft", func(): var t: Array = topics[topic_pick.selected]; _show(pol.draft(t[0], t[1], level_pick.selected, pol.cfg["framings"][framing_pick.selected]["id"]))))
	message = U.label("", 13); add_child(message)
	bills_box = VBoxContainer.new(); add_child(bills_box)
	add_child(U.label("Politbüro log", 16))
	log_label = U.rich(1300, 12); add_child(log_label)


func _show(r: Dictionary) -> void:
	message.text = ("Success." if r["success"] else "Failed.") if r.has("success") else ("Done." if r["ok"] else r["error"])
	game.state_changed.emit()


func refresh() -> void:
	pol.ensure_state()
	var s: Dictionary = pol.st()
	var fac := []
	for f in s["zk"]: fac.append("%s ZK %d%s" % [f, s["zk"][f], (" disc %.0f" % s["factions"][f]["discontent"]) if s["factions"].has(f) else ""])
	head.text = "[b]Politbüro[/b] backing %.0f · climate %.0f · Stasi %.0f · %s" % [game.macro()["PB"], s["climate"], s["stasi"], " · ".join(fac)]
	for c in bills_box.get_children(): c.queue_free()
	for b in pol.active_bills():
		var v: Dictionary = pol.votes(b)
		var t := U.rich(1300, 13)
		t.text = "[b]%s[/b] – expected %d/%d – session %s" % [pol.bill_name(b), pol.tally(v), v.size(), pol.date_text(int(b["session"]))]
		bills_box.add_child(t)
		var row := HBoxContainer.new(); bills_box.add_child(row)
		for id in v:
			if v[id] or id == "HONECKER": continue
			var ch: Dictionary = pol.chances(id, b)
			if float(ch["persuade"]) > 0.0 and not b["tried"].has(id + ":persuade"):
				row.add_child(U.button("%s %d%%" % [pol.initials(id), roundi(float(ch["persuade"]) * 100.0)], func(): _show(pol.lobby(b, id, "persuade"))))
		row.add_child(U.button("Vote now", func(): _show(pol.vote(b))))
	var lg: Array = s["log"].slice(maxi(0, s["log"].size() - 12)); lg.reverse()
	log_label.text = "\n".join(lg)
