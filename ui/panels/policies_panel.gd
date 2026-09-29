extends VBoxContainer
## Structural decisions and reforms as Off/1/2/3 buttons with plain-language arrows
## and the expected Politbüro vote for the next step.

const U := preload("res://ui/ui_util.gd")
const CHANNEL_TEXT := {
	"TFP": ["Productivity", 1, 0.0025], "MI": ["Material use", -1, 0.005], "UTIL": ["Output", 1, 0.01],
	"MODEFF": ["Modernisation effect", 1, 0.1], "RENT": ["Export earnings", 1, 0.007], "REV": ["State revenue", 1, 0.005],
	"SUBCUT": ["Subsidies", -1, 0.1], "SUPPLY": ["Goods in shops", 1, 0.01], "LOG": ["Logistics", 1, 1.0],
	"SAT": ["Satisfaction", 1, 3.0], "EXP": ["Expectations", -1, 1.0], "LOY": ["Loyalty", 1, 0.6],
	"PB": ["Politbüro", 1, 2.5], "MB": ["Moscow", 1, 2.0], "VK": ["Negotiating power", 1, 5.0],
	"EMIG": ["Emigration", -1, 0.2], "THR": ["Unrest risk", -1, 5.0], "COST": ["Running cost", -1, 0.005],
}

var game
var buttons := {}
var texts := {}
var message: Label
var pb_label: RichTextLabel


func setup(g) -> void:
	game = g
	pb_label = U.rich(900, 13); add_child(pb_label)
	message = U.label("", 13, Color(0.75, 0, 0)); add_child(message)
	add_child(U.label("Structural decisions", 16))
	for m in game.reg.modules:
		_row(m["key"], m["name"], m["description"], ["Off", "1", "2", "3"], true)
	add_child(U.label("Reforms & programmes", 16))
	for p in game.reg.policies:
		_row(p["key"], p["name"], p["description"], game.reg.level_names, false)


func _row(key: String, title: String, desc: String, names: Array, is_module: bool) -> void:
	var row := HBoxContainer.new(); add_child(row)
	var n := U.label(title); n.custom_minimum_size.x = 380; n.autowrap_mode = TextServer.AUTOWRAP_WORD
	n.tooltip_text = desc; n.mouse_filter = Control.MOUSE_FILTER_STOP; row.add_child(n)
	var btns := []
	for i in 4:
		var b := Button.new(); b.text = names[i]; b.toggle_mode = true; b.custom_minimum_size.x = 64
		b.pressed.connect(_set_level.bind(key, i, is_module)); row.add_child(b); btns.append(b)
	buttons[key] = btns
	var t := U.rich(900); add_child(t); texts[key] = t
	add_child(HSeparator.new())


func _set_level(key: String, level: int, is_module: bool) -> void:
	var r: Dictionary = game.execute({"type": "set_module_level" if is_module else "set_policy_level", "key": key, "level": level})
	message.text = "" if r["ok"] else r["error"]
	refresh()


func refresh() -> void:
	var gate: bool = game.reg.params.get("politburo_gate", false)
	var fac := []
	for f in game.reg.politburo["factions"]:
		fac.append("%s (%d seats)" % [f["name"], f["seats"]])
	pb_label.text = "[b]Politbüro[/b] – backing %.0f – %s – vote %s" % [game.macro()["PB"], ", ".join(fac), "ENFORCED" if gate else "shown only (params.politburo_gate = false)"]
	for m in game.reg.modules:
		var lvl: int = game.module_level(m["key"])
		_hl(m["key"], lvl)
		var shown := 3 if lvl == 0 else lvl
		var parts := []
		for row in m["summary"]:
			parts.append("%s %s" % [U.arrows(shown, row[1] == "up", row[2]), row[0]])
		var head: String = "[b]%s[/b]" % m["levels"][lvl]
		if lvl == 0: head += "  [color=#%s]At full level:[/color]" % U.MUTED
		texts[m["key"]].text = head + "  " + _vote(m["key"], lvl, true) + "\n" + "   ".join(parts)
	for p in game.reg.policies:
		var lvl: int = game.policy_level(p["key"])
		_hl(p["key"], lvl)
		var inten: float = game.state["policies"]["intensity"][p["key"]]
		var scale := 1.0 if inten <= 0.0 else inten
		var parts := []
		for ch in p["effects"]:
			var info: Array = CHANNEL_TEXT[ch]
			var v: float = float(p["effects"][ch]) * scale
			var up := v > 0.0
			parts.append("%s %s" % [U.arrows(int(ceil(absf(v) / info[2] - 0.001)), up, (up and info[1] > 0) or (not up and info[1] < 0)), info[0]])
		var head := "[color=#%s]At full level:[/color] " % U.MUTED if inten <= 0.0 else ("[color=#%s]Scenario value %.2f:[/color] " % [U.MUTED, inten] if lvl == -1 else "")
		var lag: int = p["lag"]
		texts[p["key"]].text = head + "   ".join(parts) + ("" if lag == 0 else "  [color=#%s](starts after %d yr)[/color]" % [U.MUTED, lag]) + "  " + _vote(p["key"], maxi(lvl, 0), false)


func _vote(key: String, lvl: int, is_module: bool) -> String:
	if lvl >= 3:
		return ""
	var s: Dictionary = game.politburo_support(key, lvl + 1, is_module)
	var col := U.GOOD if s["share"] >= 0.5 else U.BAD
	return "[color=#%s]Politbüro for next step: %d/%d[/color]" % [col, s["for"], s["total"]]


func _hl(key: String, level: int) -> void:
	for i in buttons[key].size():
		buttons[key][i].set_pressed_no_signal(i == level)
