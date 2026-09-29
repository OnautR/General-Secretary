extends VBoxContainer
## Kombinate with their works (Bezirk, workforce, productivity), building projects
## (expand / modernise / overhaul / install stockpiled machines), Bezirk projects and stockpiles.

const U := preload("res://ui/ui_util.gd")
const ORIGINS := ["best", "cheapest", "DOM", "EAST", "WEST"]
const GOOD_NAME := {"MACH": "machines", "RAW": "raw materials & energy", "CONS": "consumer goods", "ARMS": "arms", "other": "other economy"}

var game
var head: RichTextLabel
var message: Label
var origin_pick: OptionButton
var list: VBoxContainer


func setup(g) -> void:
	game = g
	head = U.rich(1300, 13); add_child(head)
	var bar := HBoxContainer.new(); add_child(bar)
	bar.add_child(U.label("Stockpiled machines to install: "))
	origin_pick = OptionButton.new()
	for o in ORIGINS: origin_pick.add_item(o)
	bar.add_child(origin_pick)
	bar.add_child(U.button("Release 0.5 raw materials to industry", func(): _show(game.execute({"type": "release_raw", "amount": 0.5}))))
	message = U.label("", 13); add_child(message)
	list = VBoxContainer.new(); add_child(list)


func _upgrade(fid: String, uid: String) -> void:
	_show(game.execute({"type": "build", "project": uid, "factory": fid, "origin": ORIGINS[origin_pick.selected]}))


## Bezirk project in the region's first Bezirk.
func _region_project(rid: String, pid: String) -> void:
	_show(game.execute({"type": "build", "project": pid, "bezirk": game.reg.region(rid)["bezirke"][0]}))


func _show(r: Dictionary) -> void:
	message.text = ("Started." if r.has("project") else "Done.") if r["ok"] else r["error"]
	U.set_color(message, Color(0, 0.5, 0) if r["ok"] else Color(0.75, 0, 0))


func refresh() -> void:
	var st: Dictionary = game.stock()
	var mach := []
	for o in st["MACH"]:
		mach.append("%s %.2f" % [game.reg.goods["MACH"]["origins"][o]["name"], st["MACH"][o]])
	var pg: Dictionary = game.productivity_by_good()
	var prod := []
	for gk in ["MACH", "RAW", "CONS", "other"]:
		prod.append("%s %.0f" % [GOOD_NAME[gk], pg[gk]])
	head.text = "[b]Stockpiles (bn M):[/b] machines %s  |  raw materials %.2f  |  consumer goods for shops %.2f\n[b]Output per worker (thousand M):[/b] %s" % [", ".join(mach), st["RAW"], st["CONS"], "   ".join(prod)]
	for c in list.get_children(): c.queue_free()
	var busy := {}
	for pr in game.construction_view():
		busy[pr["target"]] = busy.get(pr["target"], "") + "  [%s %.0f%%]" % [pr["type"], pr["progress"] * 100.0]
	for k in game.kombinate():
		if k["id"] == "REST":
			continue
		var inputs := []
		for res in k["inputs"]:
			inputs.append(game.reg.resource(res)["name"] + ("*" if res in k["critical"] else ""))
		var t := U.rich(1300, 14)
		t.text = "[b]%s[/b]  (%s)   output %.1f bn M   workers %.0fk   productivity [b]%.0f[/b] k M/worker (%.0f%% of 1970)   tech %.0f   modernisation effect ×%.1f\n[color=#%s]inputs: %s   (* = critical)[/color]" % [
			k["name"], GOOD_NAME[k["good"]], k["output"], k["workers"], k["productivity"], k["productivity_index"], k["tech"], k["modernisation_gain"], U.MUTED, ", ".join(inputs) if inputs.size() > 0 else "none"]
		list.add_child(t)
		for s in k["sites"]:
			var row := HBoxContainer.new(); list.add_child(row)
			var n := U.label("    %s – %s" % [s["name"], s["bezirk_name"]], 13); n.custom_minimum_size.x = 480; row.add_child(n)
			var short := "" if s["shortfall"] < 0.001 else "  [color=#%s]−%.0f%% (%s)[/color]" % [U.BAD, s["shortfall"] * 100.0, s["shortfall_reason"]]
			var v := U.rich(330, 13)
			v.text = "%.2f bn M   %.0fk workers   %.0f k M/w   tech %.0f%s%s" % [s["output"], s["workers"], s["productivity"], s["tech"], short, busy.get(s["id"], "")]
			row.add_child(v)
			for u in game.reg.construction["works_actions"] + [game.reg.construction["install_stock"]]:
				var c: Dictionary = game.works_cost(s["id"], u["id"])
				var b := U.button("%s (%.2f bn M, %d yr)" % [u["name"], c["cost"] if u["id"] != "install" else c["machines"], c["years"]], _upgrade.bind(s["id"], u["id"]))
				b.tooltip_text = u["text"]; b.add_theme_font_size_override("font_size", 12); row.add_child(b)
		list.add_child(HSeparator.new())
	list.add_child(U.label("Regions", 16))
	var metrics: Dictionary = game.region_metrics()
	for r in game.reg.regions:
		var m: Dictionary = metrics[r["id"]]
		var row := HBoxContainer.new(); list.add_child(row)
		var n := U.label("%s (%s): logistics %.0f, pollution %.0f, %.0f k M/worker%s" % [r["name"], ", ".join(r["bezirke"]), m["logistics"], m["pollution"], m["productivity"], busy.get(r["id"], "")], 13)
		n.custom_minimum_size.x = 620; row.add_child(n)
		for rp in game.reg.construction["bezirk_projects"]:
			if rp.get("needs_deposit", false): continue
			row.add_child(U.button("%s (%.1f bn M)" % [rp["name"], rp["cost"]], _region_project.bind(r["id"], rp["id"])))
