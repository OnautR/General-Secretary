extends VBoxContainer
## One tab per market (West / RGW). Everything comes from game.market_view().

const U := preload("res://ui/ui_util.gd")
const LOTS := [1, 2, 5, 10]

var game
var tabs: TabContainer
var amount_pick: OptionButton
var message: Label
var views := {}   # market id -> VBoxContainer


func setup(g) -> void:
	game = g
	var bar := HBoxContainer.new(); add_child(bar)
	bar.add_child(U.label("Trade size: "))
	amount_pick = OptionButton.new()
	for a in LOTS: amount_pick.add_item("%d lot%s" % [a, "" if a == 1 else "s"])
	bar.add_child(amount_pick)
	message = U.label("", 13); add_child(message)
	tabs = TabContainer.new(); tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL; add_child(tabs)
	for m in game.reg.markets:
		var v := VBoxContainer.new(); v.name = m["name"]; tabs.add_child(v); views[m["id"]] = v


func _trade(side: String, market: String, good: String, source: String) -> void:
	var amount: float = float(game.reg.tradeable(good)["lot"]) * LOTS[amount_pick.selected]
	var cmd := {"type": side, "market": market, "good": good, "amount": amount, "source": source}
	var r: Dictionary = game.execute(cmd)
	if r["ok"]:
		message.text = "%s %.1f %s %s: %.3f %s" % [side.capitalize(), amount, game.reg.tradeable(good)["unit"], good, r.get("paid", r.get("received", 0.0)), r["currency"]]
		U.set_color(message, Color(0, 0.5, 0))
	else:
		message.text = r["error"]; U.set_color(message, Color(0.75, 0, 0))


func refresh() -> void:
	for mid in views:
		var box: VBoxContainer = views[mid]
		for c in box.get_children(): c.queue_free()
		var v: Dictionary = game.market_view(mid)
		var acc: Dictionary = v["account"]
		var acc_text: String
		if v["currency"] == "VM":
			acc_text = "Western debt %.2f bn VM   Reserves %.2f bn VM" % [acc["debt"], acc["reserves"]]
		else:
			acc_text = "RGW clearing balance %.2f bn XTR (negative = we owe)" % acc["balance"]
		box.add_child(U.label(acc_text, 15))
		var grid := GridContainer.new(); grid.columns = 9; box.add_child(grid)
		for h in ["Good", "Lot", "In stock", "Buy price", "Sell price", "Traded this year", "", "", ""]:
			grid.add_child(U.label(h, 13, Color(0.4, 0.4, 0.4)))
		for row in v["goods"]:
			grid.add_child(U.label(row["name"]))
			grid.add_child(U.label("%s %s" % [str(row["lot"]), row["unit"]]))
			grid.add_child(U.label("%.1f" % row["stock"]))
			grid.add_child(U.label("%.4f %s/%s" % [row["buy_price"], v["currency"], row["unit"]]))
			grid.add_child(U.label("%.4f %s/%s" % [row["sell_price"], v["currency"], row["unit"]]))
			grid.add_child(U.label("bought %.1f / sold %.1f" % [row["bought"], row["sold"]]))
			grid.add_child(U.button("Buy", _trade.bind("buy", mid, row["good"], "stock")))
			grid.add_child(U.button("Sell from stock", _trade.bind("sell", mid, row["good"], "stock")))
			if row["good"] == "CONS":
				grid.add_child(U.button("Export from production", _trade.bind("sell", mid, row["good"], "production")))
			else:
				grid.add_child(Control.new())
