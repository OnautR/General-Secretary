extends "res://ui/game/screens/side_panel_base.gd"
## Trade side panel: one tab per market (West / RGW), goods and resources in lots.

const LOTS := [1, 2, 5, 10]
var lot_mult := 1


func build() -> void:
	title = "Foreign trade"; icon_name = "trade"
	subtitle = "Buy and sell – West in Valutamark, RGW in transfer roubles"
	for m in game.reg.markets:
		add_tab(m["id"], m["name"], _market.bind(m["id"]))


func build_header(box: VBoxContainer) -> void:
	var v: Dictionary = game.market_view(current)
	var a: Dictionary = v["account"]
	if v["currency"] == "VM":
		tiles(box, [["Western debt", "%.2f VM" % a["debt"], T.BAD, 150, "debt"], ["Reserves", "%.2f VM" % a["reserves"], T.GOOD, 150, "budget"],
			["Debt ratio", "%.2f" % game.macro()["DQ"], T.BAD if float(game.macro()["DQ"]) >= 1.0 else T.INK, 150, "debt_ratio"]])
	else:
		var bal: float = a["balance"]
		tiles(box, [["Clearing balance", "%.2f XTR" % bal, T.BAD if bal < 0.0 else T.GOOD, 180, "trade"], ["Limit", "−3.00", T.INK, 120],
			["Moscow", "%.0f" % game.macro()["MB"], T.INK, 130, "moscow", "Relations with Moscow (0–100). A deep RGW deficit annoys Moscow."]])
	if v.get("note", "") != "":
		box.add_child(T.label(v["note"], 12, T.MUTED))
	var h := HBoxContainer.new(); box.add_child(h)
	h.add_child(T.label("Trade size: ", 13))
	h.add_child(T.info("How much one click on Buy / Sell trades. Large trades move the price against you."))
	for l in LOTS:
		var b := T.button("%d lot%s" % [l, "" if l == 1 else "s"], func(): lot_mult = l; refresh()); b.toggle_mode = true
		b.set_pressed_no_signal(l == lot_mult); h.add_child(b)


func _market(c: VBoxContainer, market_id: String) -> void:
	var v: Dictionary = game.market_view(market_id)
	var goods := []; var resources := []
	for row in v["goods"]:
		(goods if game.reg.goods.has(row["good"]) else resources).append(row)
	for group in [["Goods", goods], ["Resources", resources]]:
		if group[1].is_empty(): continue
		section(c, group[0])
		for row in group[1]:
			var col: Color = T.GOOD_COLORS.get(row["good"], T.GOOD_COLORS["RAW"])
			var card := T.card(col); c.add_child(card)
			var h := HBoxContainer.new(); card.add_child(h)
			h.add_child(T.icon(T.GOOD_ICONS.get(row["good"], T.RESOURCE_ICONS.get(row["good"], "crate")), 34))
			var info := VBoxContainer.new(); info.size_flags_horizontal = Control.SIZE_EXPAND_FILL; info.add_theme_constant_override("separation", 0); h.add_child(info)
			var amount: float = float(row["lot"]) * lot_mult
			var nm := T.label(row["name"], 15); nm.add_theme_font_override("font", T.font("bold")); info.add_child(nm)
			var prices := "sell %.4f" % row["sell_price"] if v.get("sell_only", false) else "buy %.4f · sell %.4f" % [row["buy_price"], row["sell_price"]]
			info.add_child(T.label("in stock %.1f %s · %s %s/%s" % [row["stock"], row["unit"], prices, v["currency"], row["unit"]], 12, T.MUTED))
			var q_buy: Dictionary = game.quote(market_id, row["good"], amount, "buy")
			var q_sell: Dictionary = game.quote(market_id, row["good"], amount, "sell")
			var bb := T.button("Buy %s" % _amt(amount, row["unit"]), func(): run({"type": "buy", "market": market_id, "good": row["good"], "amount": amount}, "Bought %s %s." % [_amt(amount, row["unit"]), row["name"]]))
			bb.tooltip_text = "Costs %.3f %s" % [q_buy["total"], v["currency"]]
			if row["buy_price"] <= 0.0:
				bb.disabled = true; bb.tooltip_text = "Not for sale here – order Western machinery packages in Economy → Western machinery"
			if not v.get("sell_only", false): h.add_child(bb)
			var sb := T.button("Sell", func(): run({"type": "sell", "market": market_id, "good": row["good"], "amount": amount}, "Sold %s %s." % [_amt(amount, row["unit"]), row["name"]]))
			sb.tooltip_text = "Earns %.3f %s (from stock)" % [q_sell["total"], v["currency"]]; h.add_child(sb)
			if row["good"] == "CONS":
				var eb := T.button("Export", func(): run({"type": "sell", "market": market_id, "good": "CONS", "amount": amount, "source": "production"}, "Exported from production."))
				eb.tooltip_text = "Sell from this year's production (fewer goods in the shops)"; h.add_child(eb)


func _amt(a: float, unit: String) -> String:
	return ("%.1f" % a) + ("" if unit == "bn M" else " " + unit)
