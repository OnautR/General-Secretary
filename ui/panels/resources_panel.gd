extends VBoxContainer
## Resource balances (last year) and deposits per Bezirk.

const U := preload("res://ui/ui_util.gd")

var game
var table: GridContainer
var deps: GridContainer
var note: RichTextLabel


func setup(g) -> void:
	game = g
	add_child(U.label("Resource balance (last year)", 16))
	note = U.rich(1200, 13); add_child(note)
	table = GridContainer.new(); table.columns = 9; add_child(table)
	add_child(HSeparator.new())
	add_child(U.label("Deposits", 16))
	deps = GridContainer.new(); deps.columns = 6; add_child(deps)


func refresh() -> void:
	var v: Dictionary = game.resource_view()
	note.text = "Plan imports come from RGW contracts and grow with the economy. Extra needs are bought from the RGW (this year: %.3f bn XTR) up to 15%% of demand; beyond that works lose output. Surplus goes to the state stock and can be sold on the Trade tab." % v["extra_cost_xtr"]
	for c in table.get_children(): c.queue_free()
	for h in ["Resource", "Domestic output", "Demand", "Plan import", "Extra import", "From stock", "Shortage", "Plan export", "Stock"]:
		table.add_child(U.label(h, 13, Color(0.4, 0.4, 0.4)))
	for r in v["resources"]:
		var b: Dictionary = r["balance"]
		table.add_child(U.label("%s (%s)" % [r["name"], r["unit"]]))
		for k in ["production", "demand", "plan_import", "extra_import", "from_stock", "shortage", "plan_export"]:
			var val: float = b.get(k, 0.0)
			var l := U.label("%.1f" % val)
			if k == "shortage" and val > 0.0: U.set_color(l, Color(0.75, 0, 0))
			table.add_child(l)
		table.add_child(U.label("%.1f" % r["stock"]))
	for c in deps.get_children(): c.queue_free()
	for h in ["Deposit", "Resource", "Bezirk", "Reserves", "Max per year", "Years left at current use"]:
		deps.add_child(U.label(h, 13, Color(0.4, 0.4, 0.4)))
	for d in v["deposits"]:
		deps.add_child(U.label(d["name"])); deps.add_child(U.label(game.reg.resource(d["resource"])["name"]))
		deps.add_child(U.label(d["bezirk_name"])); deps.add_child(U.label("%.0f" % d["reserves"]))
		deps.add_child(U.label("%.1f" % d["capacity"]))
		var yl := U.label("—" if d["years_left"] < 0.0 else "%.0f" % d["years_left"])
		if d["years_left"] >= 0.0 and d["years_left"] < 10.0: U.set_color(yl, Color(0.75, 0, 0))
		deps.add_child(yl)
