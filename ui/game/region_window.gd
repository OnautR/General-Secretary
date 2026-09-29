extends "res://ui/game/proto/proto_window.gd"
## Region window (opens on a map click), same frame as the Kombinat window:
## key figures of the region, its Kombinate (click → Kombinat window) and regional projects.

var rid := ""


func setup(h, region_id: String) -> void:
	rid = region_id
	base_setup(h, h.game.reg.region(region_id)["name"])


func build_content(y: float) -> float:
	var m: Dictionary = game.region_metrics()[rid]
	var r: Dictionary = game.reg.region(rid)
	var x := key_row(y, 0, "Output", "money_m")
	var l := T.label_bold("%s bn" % T.money(m["output"]), 17); l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	at(self, l, Vector2(x, y + 4), Vector2(96, 28))
	var sub := T.label("Bezirke " + ", ".join(r["bezirke"]), 13, T.MUTED); sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sub.clip_text = true; at(self, sub, Vector2(x + 106, y + 4), Vector2(190, 28))
	x = key_row(y + 36, 1, "Plan fulfilment", "plan_disc")
	var plan: float = m["plan"] / 100.0
	field("%.0f %%" % m["plan"], Vector2(x, y + 40), Vector2(280, 28), plan >= 1.0, T.INK if plan >= 1.0 else T.BAD, true, HORIZONTAL_ALIGNMENT_CENTER, 15)
	x = key_row(y + 72, 2, "Workforce", "workers")
	field("%s workers · %.0f k M each" % [T.thousands(m["workers"] * 1000.0), m["productivity"]], Vector2(x, y + 76), Vector2(280, 28), false, T.INK, false, HORIZONTAL_ALIGNMENT_CENTER)
	x = key_row(y + 108, 3, "Population", "plattenbau_tile")
	field("%.2f m · mood %.0f %%" % [m["population"], m["satisfaction"]], Vector2(x, y + 112), Vector2(280, 28), false, T.INK, false, HORIZONTAL_ALIGNMENT_CENTER)
	x = key_row(y + 144, 4, "Transport", "mode_transport")
	var bar := ProtoBar.new("green", Vector2(280, 26)); bar.value = m["logistics"] / 100.0
	bar.text = "logistics %.0f · pollution %.0f" % [m["logistics"], m["pollution"]]
	at(self, bar, Vector2(x, y + 149), Vector2(280, 26))
	var yy := y + 192.0
	rule(yy); yy += 10.0
	at(self, T.label("Kombinate & works", 16, T.ACCENT), Vector2(20, yy)); yy += 28.0
	var seen := {}
	for f in game.factories_by_region()[rid]:
		if f["good"] == null or seen.has(f["kombinat"]): continue
		seen[f["kombinat"]] = true
		var kname: String = f["kombinat"]
		for k in game.kombinate():
			if k["id"] == f["kombinat"]: kname = k["name"]
		var b := Button.new(); b.text = "%s  –  %s" % [kname, f["name"]]; b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true; b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 14); b.tooltip_text = "Open Kombinat window"
		var kid: String = f["kombinat"]
		b.pressed.connect(func(): hud.open_kombinat(kid, hud.show_region.bind(rid)))
		at(self, b, Vector2(20, yy), Vector2(520, 28)); yy += 32.0
	yy = maxf(yy + 14.0, 380.0)
	var col := 20.0
	var busy := {}
	for pr in game.state["projects"]: busy[pr["target"] + pr["type"]] = pr
	for i in game.reg.region_projects.size():
		var rp: Dictionary = game.reg.region_projects[i]
		var b := T.action_button(rp["name"], func(): run({"type": "region_project", "region": rid, "project": rp["id"]}, "%s started" % rp["name"], r["name"]), i == 0, 0)
		b.tooltip_text = "%s\nRaw materials %.2f · machines %.2f · %d year(s)" % [rp["text"], rp["raw_cost"], rp["machines_cost"], rp["years"]]
		if busy.has(rid + rp["id"]):
			b.disabled = true; b.tooltip_text += "\nUnder way – done end of %d" % busy[rid + rp["id"]]["done_year"]
		at(self, b, Vector2(col, yy)); b.custom_minimum_size.x = 0; b.size = Vector2(maxf(170, b.get_minimum_size().x), 44)
		col += b.size.x + 10.0
	confirm_button(Vector2(488, yy - 4))
	return yy + 62.0
