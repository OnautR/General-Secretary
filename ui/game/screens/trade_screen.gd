extends "res://ui/game/screens/side_panel_base.gd"
## Trade side panel: goods and resources are traded with individual partner countries
## (data/markets.json "countries"). Everything except machines runs as monthly contracts
## (− lots per month +, command set_contract): by default with the best partner of each month,
## ▾ pins another partner. Machines raise productivity and are bought once, lot by lot. Opening the panel zooms the map
## out to Europe and draws the trade routes (trade_routes.gd); hovering a line highlights its route.

const Flags := preload("res://ui/game/flags.gd")
const GOODS := ["MACH", "RAW", "CONS", "ARMS"]
const RESOURCES := ["oil", "gas", "hard_coal", "lignite", "iron_ore", "copper", "potash", "alumina", "timber", "cotton", "coffee", "uranium"]

var pick := {}              # "good:buy" / "good:sell" -> partner chosen while no contract runs (missing = best)
var contracts := {}         # game.trade_contracts() of this refresh
var _menu_open := false     # a ▾ list is open: the weekly refresh waits (it would close it)
var _stale := false


func build() -> void:
	title = "Foreign trade"; icon_name = "trade"
	subtitle = "Partners in West, East and the non-aligned world"
	add_tab("goods", "Goods", _goods)
	add_tab("resources", "Resources", _resources)
	add_tab("partners", "Partners", _partners)


func build_header(box: VBoxContainer) -> void:
	var acc: Dictionary = game.state["accounts"]
	var bal := float(acc["rgw_balance"])
	var lim := float(game.reg.market("EAST")["rules"]["rgw_credit_limit"])
	tiles(box, [["Western debt", T.cash(float(game.macro()["D"]), "VM"), T.BAD, 150, "debt"],
		["Reserves", T.cash(float(acc["vm_reserves"]), "VM"), T.GOOD, 140, "budget"],
		["Clearing balance", ("+" if bal >= 0.0 else "−") + T.cash(absf(bal), "XTR"), T.BAD if bal < 0.0 else T.GOOD, 190, "trade",
			"Balance of the RGW clearing account in transfer roubles.\nBuying in the East stops at −%s; a deep deficit annoys Moscow." % T.cash(lim, "XTR")]])
	contracts = game.trade_contracts()
	var per := {"VM": 0.0, "XTR": 0.0}
	for k in contracts:
		var c: Dictionary = contracts[k]
		if c.has("currency"): per[c["currency"]] += float(c["monthly"]) * (-1.0 if c["side"] == "buy" else 1.0)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8); box.add_child(h)
	h.add_child(T.label("Monthly contracts: %d" % contracts.size(), 13, T.INK))
	for cur in ["VM", "XTR"]:
		if absf(per[cur]) > 1e-6:
			h.add_child(T.num("%s%s / month" % ["+" if per[cur] >= 0.0 else "−", T.cash(absf(per[cur]), cur)], 13, T.GOOD if per[cur] >= 0.0 else T.BAD))
	h.add_child(T.info("Imports and exports run as monthly contracts: set the lots per month with − / +.\n"
		+ "Every month the contract is delivered at that month's price – by default with the cheapest partner (imports)\n"
		+ "or the one paying most (exports); ▾ fixes another partner. Imports go to the reserves; exports come from the\n"
		+ "reserves, consumer goods and resources out of production if the reserves are empty.\n"
		+ "Machines raise productivity and are bought once, one lot per click. Large contracts move prices against you."))


func refresh() -> void:
	if _menu_open: _stale = true; return
	_stale = false
	super.refresh()


# ---------------- goods & resources ----------------
func _goods(c: VBoxContainer) -> void:
	for g in GOODS: _row(c, g)
	var n := T.label("Western machinery comes only as complete packages: Economy → Western machinery.", 11, T.MUTED)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; c.add_child(n)


## Resources: the monthly balance of each resource right above its contracts, with a one-click
## suggestion how many lots would close the gap (or use the surplus).
func _resources(c: VBoxContainer) -> void:
	var rows := {}
	for r in game.resource_month_view(): rows[r["id"]] = r
	var intro := T.label("Per month: production and imports against consumption and exports – "
		+ ("estimate from the 1970 plan" if rows.values()[0]["estimate"] else "last year ÷ 12") + " plus your contracts.", 12, T.MUTED)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; c.add_child(intro)
	for r in RESOURCES: _row(c, r, rows.get(r, {}))


func _row(c: VBoxContainer, good: String, month: Dictionary = {}) -> void:
	var td: Dictionary = game.reg.tradeable(good)
	var amount: float = float(td["lot"])
	var o: Dictionary = game.trade_offers(good, amount)
	if o["offers"].is_empty(): return
	var card := T.card(T.GOOD_COLORS.get(good, T.GOOD_COLORS["RAW"])); c.add_child(card)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 4); card.add_child(v)
	var top := HBoxContainer.new(); v.add_child(top)
	top.add_child(T.icon(T.GOOD_ICONS.get(good, T.RESOURCE_ICONS.get(good, "crate")), 26))
	var nm := T.label_bold(td["name"], 15); nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(nm)
	var tr := _trend_chip(o["trend"])
	if tr != null: top.add_child(tr)
	top.add_child(T.with_tip(T.label("in stock %s" % _amt(o["stock"], td["unit"]), 12, T.MUTED), "Held in the state reserves – sell from here"))
	if not month.is_empty(): _balance(v, month, td)
	for side in ["buy", "sell"]: _offer_line(v, o, side, amount)
	for side in ["buy", "sell"]:
		if contracts.has(good + ":" + side): _status_line(v, contracts[good + ":" + side], td["unit"])


## One line: BUY/SELL · flag · partner · price · [trade] [▾]
func _offer_line(v: VBoxContainer, o: Dictionary, side: String, amount: float) -> void:
	var good: String = o["good"]
	var key := good + ":" + side
	var list := _sorted(o, side)
	if list.is_empty(): return
	var best: String = o["best_" + side]
	var con: Dictionary = contracts.get(key, {})
	var cid: String = (con["partner"] if con.get("partner", "") != "" else best) if not con.is_empty() else pick.get(key, best)
	var off: Dictionary = list[0]
	for x in list:
		if x["country"] == cid: off = x
	cid = off["country"]
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 7); v.add_child(h)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	h.mouse_entered.connect(_focus.bind(cid)); h.mouse_exited.connect(_focus.bind(""))
	var contract := good != "MACH"
	var cap := T.label(("IMPORT" if side == "buy" else "EXPORT") if contract else ("BUY" if side == "buy" else "SELL"), 11, T.ACCENT)
	cap.custom_minimum_size.x = 46
	cap.add_theme_font_override("font", T.font("head")); h.add_child(cap)
	h.add_child(Flags.rect(cid, off["flag"], 15))
	var cn := T.label(off["name"], 13); cn.custom_minimum_size.x = 104; cn.clip_text = true; h.add_child(cn)
	var unit: String = o["unit"]
	var price: float = off[side]
	var pl := T.num(T.unit_price(price, unit, off["currency"]), 14, T.INK)
	pl.custom_minimum_size.x = 90; pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	T.with_tip(pl, "%s – %s (%s)%s%s" % [T.unit_price(price, unit, off["currency"]), off["name"], off["market_name"], _move_note(off), _compare_note(off)])
	h.add_child(pl)
	var mv: float = float(off["market_move"]) + float(off["country_move"])
	var arrow := T.label("▲" if mv > 0.01 else ("▼" if mv < -0.01 else ""), 11, T.BAD if (mv > 0.0) == (side == "buy") else T.GOOD)
	arrow.custom_minimum_size.x = 10; h.add_child(T.with_tip(arrow, _move_note(off).strip_edges()) if arrow.text != "" else arrow)
	var pinned: bool = (not con.is_empty() and not con["auto"]) or (con.is_empty() and pick.has(key))
	if not pinned:
		h.add_child(_chip("best", T.GOOD, "The best offer right now" + (" – a contract follows the best partner every month" if contract else "")))
	else:
		var back := T.button("✕", func(): _choose(key, side, ""), 0)
		back.tooltip_text = "Chosen by you – back to the best offer (%s)" % _name_of(list, best)
		back.add_theme_font_size_override("font_size", 11); back.custom_minimum_size = Vector2(26, 24); h.add_child(back)
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sp.mouse_filter = Control.MOUSE_FILTER_IGNORE; h.add_child(sp)
	if contract: _stepper(h, o, side, off, con, pinned)
	else: h.add_child(_one_time(o, side, off, amount))
	h.add_child(_chooser(list, key, cid, best, side, unit))


## ▾ – every partner's offer for this side, best first, with its flag.
func _chooser(list: Array, key: String, cid: String, best: String, side: String, unit: String) -> MenuButton:
	var mb := MenuButton.new(); mb.text = "▾"; mb.flat = false; mb.focus_mode = Control.FOCUS_NONE
	mb.custom_minimum_size = Vector2(30, 0)
	mb.tooltip_text = "Choose another partner (%d offer%s)" % [list.size(), "" if list.size() == 1 else "s"]
	var pm := mb.get_popup()
	pm.add_theme_constant_override("icon_max_width", 24)
	for i in list.size():
		var x: Dictionary = list[i]
		var txt := "%s   %s" % [x["name"], T.unit_price(x[side], unit, x["currency"])]
		if x["country"] == best: txt += "   ★ best  "
		if side == "buy" and x["blocked"] != "": txt += "   – " + x["blocked"].to_lower()
		pm.add_icon_radio_check_item(Flags.texture(x["country"], x["flag"]), txt, i)
		pm.set_item_checked(i, x["country"] == cid)
		pm.set_item_disabled(i, side == "buy" and x["blocked"] != "")
	pm.id_pressed.connect(func(i: int): _choose(key, side, "" if list[i]["country"] == best else list[i]["country"]))
	pm.id_focused.connect(func(i: int): _focus(list[i]["country"]))
	pm.about_to_popup.connect(func(): _menu_open = true)
	pm.popup_hide.connect(func():
		_menu_open = false; _focus("")
		if _stale: refresh.call_deferred())
	return mb


## Offers that exist for this side, best first (buy: cheapest, sell: highest; RGW prices compared at the rate).
func _sorted(o: Dictionary, side: String) -> Array:
	var rate := float(game.reg.market_cfg.get("compare_vm_per_xtr", 1.0))
	var l: Array = o["offers"].filter(func(x): return float(x[side]) > 0.0)
	l.sort_custom(func(a, b):
		var va := float(a[side]) * (1.0 if a["currency"] == "VM" else rate)
		var vb := float(b[side]) * (1.0 if b["currency"] == "VM" else rate)
		if side == "buy":
			if (a["blocked"] != "") != (b["blocked"] != ""): return b["blocked"] != ""
			return va < vb
		return va > vb)
	return l


## Monthly balance strip: production + import − consumption − export = surplus / deficit, and the suggestion.
func _balance(v: VBoxContainer, m: Dictionary, td: Dictionary) -> void:
	var u: String = td["unit"]
	var net: float = m["net"]
	var eps: float = float(td["lot"]) * 0.05                     # below this it counts as balanced
	var col := T.GOOD if net >= eps else (T.BAD if net <= -eps else T.MUTED)
	var box := PanelContainer.new(); v.add_child(box)
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(col, 0.07); sb.border_color = Color(col, 0.35); sb.set_border_width_all(1)
	sb.set_corner_radius_all(3); sb.content_margin_left = 8; sb.content_margin_right = 8; sb.content_margin_top = 3; sb.content_margin_bottom = 3
	box.add_theme_stylebox_override("panel", sb)
	var bv := VBoxContainer.new(); bv.add_theme_constant_override("separation", 1); box.add_child(bv)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); bv.add_child(h)
	var imp: float = m["plan_import"] + m["contract_import"]
	var outv: float = m["plan_export"] + m["contract_export"]
	for part in [["production", m["production"], "Domestic production"],
			["import", imp, "Plan import %s · your contracts %s" % [_q(m["plan_import"], u), _q(m["contract_import"], u)]],
			["use", -m["consumption"], "Consumed by the works"],
			["export", -outv, "Plan export %s (surplus above the reserve cap) · your contracts %s" % [_q(m["plan_export"], u), _q(m["contract_export"], u)]]]:
		h.add_child(_part(part[0], part[1], part[2], u, eps))
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sp.mouse_filter = Control.MOUSE_FILTER_IGNORE; h.add_child(sp)
	var nl := T.num(("= +%s surplus / mo" % _q(net, u)) if net >= eps else (("= −%s deficit / mo" % _q(-net, u)) if net <= -eps else "= balanced"), 14, col)
	h.add_child(T.with_tip(nl, ("%s a month more than needed: it goes into the reserves (above the cap it is exported under the plan)" % _q(net, u)) if net >= 0.0
		else ("%s a month missing: covered from the reserves (%s), then by extra RGW deliveries – the rest is a shortage." % [_q(-net, u), _months(m["stock"], -net, u)])))
	# suggestion: lots that close the gap (first by cutting the opposite contract)
	var lot: float = td["lot"]
	var imp_lots := int(contracts.get(m["id"] + ":buy", {}).get("lots", 0))
	var exp_lots := int(contracts.get(m["id"] + ":sell", {}).get("lots", 0))
	var mx := int(game.reg.market_cfg.get("contract_max_lots", 10))
	var s := HBoxContainer.new(); s.add_theme_constant_override("separation", 8)
	if net <= -lot * 0.5:
		var need := int(ceil(-net / lot - 1e-6))
		var cut := mini(exp_lots, need)
		var add := mini(need - cut, mx - imp_lots)
		var txt := "Short %s a month → " % _q(-net, u) + (("export %d lot%s less" % [cut, "" if cut == 1 else "s"]) if cut > 0 else "")
		if add > 0: txt += (" and " if cut > 0 else "") + "import %d lot%s more" % [add, "" if add == 1 else "s"]
		if cut + add == 0: txt += "imports are at the limit"
		s.add_child(T.label(txt, 12, T.BAD))
		if cut + add > 0: s.add_child(_fix_button("Cover it", m["id"], imp_lots + add, exp_lots - cut))
	elif net >= lot:
		var spare := int(floor(net / lot + 1e-6))
		var cut := mini(imp_lots, spare)
		var add := mini(spare - cut, mx - exp_lots)
		var txt := "Surplus %s a month → " % _q(net, u) + (("import %d lot%s less" % [cut, "" if cut == 1 else "s"]) if cut > 0 else "")
		if add > 0: txt += (" and " if cut > 0 else "") + "export %d lot%s" % [add, "" if add == 1 else "s"]
		if cut + add == 0: txt += "exports are at the limit"
		s.add_child(T.label(txt, 12, T.GOOD))
		if cut + add > 0: s.add_child(_fix_button("Use it", m["id"], imp_lots - cut, exp_lots + add))
	else:
		return
	bv.add_child(s)


## Sets both contracts of a resource (keeping their partners) – the suggestion's button.
func _fix_button(text: String, good: String, imp_lots: int, exp_lots: int) -> Button:
	var b := T.button(text, func():
		for e in [["buy", imp_lots], ["sell", exp_lots]]:
			var c: Dictionary = contracts.get(good + ":" + e[0], {})
			var country: String = c.get("country", pick.get(good + ":" + e[0], ""))
			if int(c.get("lots", 0)) != int(e[1]):
				run({"type": "set_contract", "good": good, "side": e[0], "lots": e[1], "country": country}, "Contracts adjusted."), 0)
	b.add_theme_font_size_override("font_size", 12); b.custom_minimum_size.y = 24
	b.tooltip_text = "Set the monthly contracts to import %d and export %d lot%s a month (best partners unless you fixed one)" % [imp_lots, exp_lots, "" if exp_lots == 1 else "s"]
	return b


## One "label value" pair of the balance strip: green in, red out.
func _part(name: String, val: float, tip: String, u: String, eps: float) -> Control:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 3)
	h.add_child(T.label(name, 11, T.MUTED))
	var col := T.GOOD if val >= eps else (T.BAD if val <= -eps else T.FADED)
	h.add_child(T.num(("+" if val > 0.0 else "−") + _q(absf(val), u) if absf(val) >= eps * 0.1 else "–", 13, col))
	h.mouse_filter = Control.MOUSE_FILTER_PASS; h.tooltip_text = tip
	return h


func _q(v: float, u: String) -> String:
	return T.qty(v, u)


func _months(stock: float, per_month: float, u: String) -> String:
	if stock <= 1e-6: return "empty"
	return "%s in stock, enough for %.1f months" % [_q(stock, u), stock / per_month]


## − lots per month + for a contract.
func _stepper(h: HBoxContainer, o: Dictionary, side: String, off: Dictionary, con: Dictionary, pinned: bool) -> void:
	var good: String = o["good"]
	var lots: int = int(con.get("lots", 0))
	var country: String = off["country"] if pinned else ""
	var mx := int(game.reg.market_cfg.get("contract_max_lots", 10))
	var minus := T.button("−", func(): run({"type": "set_contract", "good": good, "side": side, "lots": lots - 1, "country": country}), 28)
	minus.disabled = lots <= 0; minus.custom_minimum_size.y = 26; h.add_child(minus)
	var per: float = float(o["lot"]) * lots
	var l := T.label_bold("%d / mo" % lots if lots > 0 else "off", 13, T.INK if lots > 0 else T.FADED)
	l.custom_minimum_size.x = 48; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	T.with_tip(l, ("%s %s a month (%d lot%s of %s) %s %s – about %s a month at this month's price" % [
		"Imports" if side == "buy" else "Exports", _amt(per, o["unit"]), lots, "" if lots == 1 else "s", _amt(o["lot"], o["unit"]),
		"from" if side == "buy" else "to", off["name"] if pinned else "the best partner each month", T.cash(float(off[side]) * per, off["currency"])])
		if lots > 0 else "No contract – + starts one (%s a month per lot)" % _amt(o["lot"], o["unit"]))
	h.add_child(l)
	var plus := T.button("+", func(): run({"type": "set_contract", "good": good, "side": side, "lots": lots + 1, "country": country}), 28)
	plus.disabled = lots >= mx or (side == "buy" and off["blocked"] != "" and lots == 0); plus.custom_minimum_size.y = 26; h.add_child(plus)


## Machines: one lot per click.
func _one_time(o: Dictionary, side: String, off: Dictionary, amount: float) -> Button:
	var good: String = o["good"]; var cid: String = off["country"]
	var what := "%s %s" % [_amt(amount, o["unit"]), o["name"]]
	var total: float = off[side + "_total"]
	var b: Button
	if side == "buy":
		b = T.button("Buy 1 lot", func(): run({"type": "buy", "market": off["market"], "good": good, "amount": amount, "country": cid}, "Bought %s from %s." % [what, off["name"]]), 92)
		b.tooltip_text = "Buy %s from %s for %s – once, into the reserves (install them on a works)" % [what, off["name"], T.cash(total, off["currency"])]
		if off["blocked"] != "": b.disabled = true; b.tooltip_text = off["blocked"]
	else:
		b = T.button("Sell 1 lot", func(): run({"type": "sell", "market": off["market"], "good": good, "amount": amount, "country": cid}, "Sold %s to %s." % [what, off["name"]]), 92)
		b.tooltip_text = "Sell %s from the reserves to %s for %s" % [what, off["name"], T.cash(total, off["currency"])]
		if float(o["stock"]) + 1e-9 < amount: b.disabled = true; b.tooltip_text = "Not enough in stock (%s)" % _amt(o["stock"], o["unit"])
	return b


## Running contract: what it does and how last month went.
func _status_line(v: VBoxContainer, c: Dictionary, unit: String) -> void:
	var last: Dictionary = c.get("last", {})
	var failed: bool = not last.is_empty() and not last["ok"]
	var txt := "%s %s a month %s %s%s" % ["Importing" if c["side"] == "buy" else "Exporting", _amt(c["amount"], unit),
		"from" if c["side"] == "buy" else "to", c.get("partner_name", "?"), " (best each month)" if c["auto"] else ""]
	if c.has("monthly"): txt += " · ≈ %s a month" % T.cash(c["monthly"], c["currency"])
	if failed: txt += " · last month NOT delivered: " + str(last["error"])
	elif not last.is_empty(): txt += " · last month %s %s" % ["paid" if c["side"] == "buy" else "earned", T.cash(last["value"], last["currency"])]
	var l := T.label("● " + txt, 11, T.BAD if failed else T.OK_SOFT); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)


## Partner chosen in ▾ (or ✕): moves a running contract, or remembers it for the next one.
func _choose(key: String, side: String, country: String) -> void:
	if contracts.has(key):
		run({"type": "set_contract", "good": key.get_slice(":", 0), "side": side, "lots": int(contracts[key]["lots"]), "country": country})
	else:
		if country == "": pick.erase(key)
		else: pick[key] = country
		refresh()


# ---------------- partners ----------------
func _partners(c: VBoxContainer) -> void:
	var by := {}
	for p in game.trade_partners():
		if not by.has(p["market"]): by[p["market"]] = []
		by[p["market"]].append(p)
	for m in game.reg.markets:
		if not by.has(m["id"]): continue
		section(c, m["name"] + "  ·  " + m["currency"], m["rules"].get("note", ""))
		for p in by[m["id"]]: _partner_card(c, p)


func _partner_card(c: VBoxContainer, p: Dictionary) -> void:
	var card := T.card(T.ACCENT if p["market"] == "EAST" else (T.GOOD_COLORS["MACH"] if p["market"] == "WEST" else T.OK_SOFT))
	c.add_child(card)
	card.mouse_entered.connect(_focus.bind(p["id"])); card.mouse_exited.connect(_focus.bind(""))
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 3); card.add_child(v)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 10); v.add_child(top)
	top.add_child(Flags.rect(p["id"], p["flag"], 22))
	var n := T.label_bold(p["name"], 15); top.add_child(n)
	var cap := T.label(p["capital"], 12, T.MUTED); cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(cap)
	var now: Dictionary = p["now"]
	var traded := float(now["bought"]) + float(now["sold"]) > 1e-9
	top.add_child(T.with_tip(T.num("bought %s · sold %s" % [T.cash(now["bought"]), T.cash(now["sold"], p["currency"])], 13, T.INK if traded else T.FADED),
		"Trade with %s this year (last year: bought %s, sold %s)" % [p["name"], T.cash(p["prev"]["bought"], p["currency"]), T.cash(p["prev"]["sold"], p["currency"])]))
	var best := []
	if not p["best_buy"].is_empty(): best.append("cheapest for " + ", ".join(p["best_buy"]))
	if not p["best_sell"].is_empty(): best.append("pays most for " + ", ".join(p["best_sell"]))
	if not best.is_empty():
		var bl := T.label("Now " + " · ".join(best), 12, T.GOOD); bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(bl)
	if p["note"] != "":
		var nl := T.label(p["note"], 12, T.MUTED); nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(nl)


# ---------------- helpers ----------------
func _focus(id: String) -> void:
	var h = get_parent()
	if h != null and "map_view" in h and h.map_view != null: h.map_view.routes.set_focus(id)


func _chip(text: String, col: Color, tip: String) -> Label:
	var l := T.label(text, 11, col)
	l.add_theme_stylebox_override("normal", T.field(Color(col, 0.08), Color(col, 0.55), 6, 0))
	l.add_theme_font_override("font", T.font("bold")); l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return T.with_tip(l, tip)


func _name_of(list: Array, id: String) -> String:
	for x in list:
		if x["country"] == id: return x["name"]
	return id


## Long-run price level since 1971 per market ("West ×2.6 · RGW ×1.7"), with what drives it in the tooltip.
func _trend_chip(trend: Dictionary) -> Control:
	var parts := []; var tip := []; var hi := 1.0
	for mid in ["WEST", "EAST", "THIRD"]:
		if not trend.has(mid): continue
		var lv := float(trend[mid]["level"])
		if absf(lv - 1.0) < 0.05: continue
		parts.append("%s ×%.1f" % [{"WEST": "West", "EAST": "RGW", "THIRD": "Non-aligned"}[mid], lv])
		tip.append("%s: price level ×%.2f of 1971%s" % [trend[mid]["name"], lv, (" – " + trend[mid]["note"]) if trend[mid]["note"] != "" else ""])
		hi = maxf(hi, lv) if lv >= 1.0 else minf(hi, lv)
	if parts.is_empty(): return null
	var col := T.BAD if hi > 1.0 else T.GOOD
	var l := _chip(" · ".join(parts), col, "\n".join(tip) + "\nLong-run prices follow world events; the RGW follows the world market with a delay (Bucharest formula).")
	l.add_theme_font_override("font", T.font("body"))
	return l


## How your own trades have moved this price (they fade over the following months).
func _move_note(off: Dictionary) -> String:
	var mm := float(off["market_move"]) * 100.0; var cm := float(off["country_move"]) * 100.0
	if absf(mm) < 0.5 and absf(cm) < 0.5: return ""
	return "\nYour recent trades moved it: %s market %+.0f %% · %s %+.0f %% (fades over the coming months)" % [off["market_name"], mm, off["name"], cm]


func _compare_note(off: Dictionary) -> String:
	if off["currency"] != "XTR": return ""
	return "\nCompared with Western offers at 1 XTR ≈ %.2f VM" % float(game.reg.market_cfg.get("compare_vm_per_xtr", 1.0))


func _amt(a: float, unit: String) -> String:
	return T.qty(a, unit)
