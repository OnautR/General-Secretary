extends "res://ui/game/screens/side_panel_base.gd"
## Trade side panel: goods and resources are traded with individual partner countries
## (data/markets.json "countries"). Each good shows the best offer to buy from and to sell to –
## prices drift month by month – and ▾ picks another partner. Opening the panel zooms the map
## out to Europe and draws the trade routes (trade_routes.gd); hovering a line highlights its route.

const Flags := preload("res://ui/game/flags.gd")
const LOTS := [1, 2, 5, 10]
const GOODS := ["MACH", "RAW", "CONS", "ARMS"]
const RESOURCES := ["oil", "gas", "hard_coal", "lignite", "iron_ore", "copper", "potash"]

var lot_mult := 1
var pick := {}              # "good:buy" / "good:sell" -> country chosen by the player (missing = best offer)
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
	tiles(box, [["Western debt", "%.2f VM" % float(game.macro()["D"]), T.BAD, 150, "debt"],
		["Reserves", "%.2f VM" % float(acc["vm_reserves"]), T.GOOD, 140, "budget"],
		["Clearing balance", "%+.2f XTR" % bal, T.BAD if bal < 0.0 else T.GOOD, 190, "trade",
			"Balance of the RGW clearing account in transfer roubles.\nBuying in the East stops at −%.2f XTR; a deep deficit annoys Moscow." % lim]])
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6); box.add_child(h)
	h.add_child(T.label("Trade size", 13, T.MUTED))
	for l in LOTS:
		var b := T.button("×%d" % l, func(): lot_mult = l; refresh(), 44); b.toggle_mode = true
		b.set_pressed_no_signal(l == lot_mult); b.tooltip_text = "Trade %d lot%s per click" % [l, "" if l == 1 else "s"]; h.add_child(b)
	h.add_child(T.info("One lot is 0.5 bn M of goods or a fixed amount of a resource. Large trades move the price against you.\n"
		+ "Prices differ by partner and drift month by month – the best offer is picked for you; ▾ chooses another partner."))


func refresh() -> void:
	if _menu_open: _stale = true; return
	_stale = false
	super.refresh()


# ---------------- goods & resources ----------------
func _goods(c: VBoxContainer) -> void:
	for g in GOODS: _row(c, g)
	var n := T.label("Western machinery comes only as complete packages: Economy → Western machinery.", 11, T.MUTED)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; c.add_child(n)


func _resources(c: VBoxContainer) -> void:
	for r in RESOURCES: _row(c, r)


func _row(c: VBoxContainer, good: String) -> void:
	var td: Dictionary = game.reg.tradeable(good)
	var amount: float = float(td["lot"]) * lot_mult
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
	for side in ["buy", "sell"]: _offer_line(v, o, side, amount)


## One line: BUY/SELL · flag · partner · price · [trade] [▾]
func _offer_line(v: VBoxContainer, o: Dictionary, side: String, amount: float) -> void:
	var good: String = o["good"]
	var key := good + ":" + side
	var list := _sorted(o, side)
	if list.is_empty(): return
	var best: String = o["best_" + side]
	var cid: String = pick.get(key, best)
	var off: Dictionary = list[0]
	for x in list:
		if x["country"] == cid: off = x
	cid = off["country"]
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 7); v.add_child(h)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	h.mouse_entered.connect(_focus.bind(cid)); h.mouse_exited.connect(_focus.bind(""))
	var cap := T.label("BUY" if side == "buy" else "SELL", 11, T.ACCENT); cap.custom_minimum_size.x = 34
	cap.add_theme_font_override("font", T.font("head")); h.add_child(cap)
	h.add_child(Flags.rect(cid, off["flag"], 15))
	var cn := T.label(off["name"], 13); cn.custom_minimum_size.x = 118; cn.clip_text = true; h.add_child(cn)
	var unit: String = o["unit"]
	var price: float = off[side]
	var pl := T.num("%s %s" % [_price(price), off["currency"]], 14, T.INK)
	pl.custom_minimum_size.x = 96; pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	T.with_tip(pl, "%s %s per %s – %s (%s)%s%s" % [_price(price), off["currency"], unit, off["name"], off["market_name"], _move_note(off), _compare_note(off)])
	h.add_child(pl)
	var mv: float = float(off["market_move"]) + float(off["country_move"])
	var arrow := T.label("▲" if mv > 0.01 else ("▼" if mv < -0.01 else ""), 11, T.BAD if (mv > 0.0) == (side == "buy") else T.GOOD)
	arrow.custom_minimum_size.x = 10; h.add_child(T.with_tip(arrow, _move_note(off).strip_edges()) if arrow.text != "" else arrow)
	if cid == best:
		h.add_child(_chip("best", T.GOOD, "The best offer right now" + (" – prices drift, check again later" if list.size() > 1 else "")))
	else:
		var back := T.button("✕", func(): pick.erase(key); refresh(), 0)
		back.tooltip_text = "Chosen by you – back to the best offer (%s)" % _name_of(list, best)
		back.add_theme_font_size_override("font_size", 11); back.custom_minimum_size = Vector2(26, 24); h.add_child(back)
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sp.mouse_filter = Control.MOUSE_FILTER_IGNORE; h.add_child(sp)
	var total: float = off[side + "_total"]
	var what := "%s %s" % [_amt(amount, unit), o["name"]]
	var b: Button
	if side == "buy":
		b = T.button("Buy ×%d" % lot_mult, func(): run({"type": "buy", "market": off["market"], "good": good, "amount": amount, "country": cid},
			"Bought %s from %s." % [what, off["name"]]), 92)
		b.tooltip_text = "Buy %s from %s for %.3f %s" % [what, off["name"], total, off["currency"]] + (" (paid from reserves, the rest on credit)" if off["currency"] == "VM" else " (booked on the clearing account)")
		if off["blocked"] != "": b.disabled = true; b.tooltip_text = "%s – %s" % [off["blocked"], "no new Western credit" if off["currency"] == "VM" else "the clearing account is at its limit"]
	else:
		b = T.button("Sell ×%d" % lot_mult, func(): run({"type": "sell", "market": off["market"], "good": good, "amount": amount, "country": cid},
			"Sold %s to %s." % [what, off["name"]]), 92)
		b.tooltip_text = "Sell %s from the reserves to %s for %.3f %s" % [what, off["name"], total, off["currency"]]
		if float(o["stock"]) + 1e-9 < amount: b.disabled = true; b.tooltip_text = "Not enough in stock (%s)" % _amt(o["stock"], unit)
	h.add_child(b)
	if side == "sell" and good == "CONS":
		var eb := T.button("Export", func(): run({"type": "sell", "market": off["market"], "good": "CONS", "amount": amount, "source": "production", "country": cid},
			"Exported %s to %s." % [what, off["name"]]), 0)
		eb.tooltip_text = "Sell from this year's production to %s (fewer goods in the shops)" % off["name"]; h.add_child(eb)
	h.add_child(_chooser(list, key, cid, best, side))


## ▾ – every partner's offer for this side, best first, with its flag.
func _chooser(list: Array, key: String, cid: String, best: String, side: String) -> MenuButton:
	var mb := MenuButton.new(); mb.text = "▾"; mb.flat = false; mb.focus_mode = Control.FOCUS_NONE
	mb.custom_minimum_size = Vector2(30, 0)
	mb.tooltip_text = "Choose another partner (%d offer%s)" % [list.size(), "" if list.size() == 1 else "s"]
	var pm := mb.get_popup()
	pm.add_theme_constant_override("icon_max_width", 24)
	for i in list.size():
		var x: Dictionary = list[i]
		var txt := "%s   %s %s" % [x["name"], _price(x[side]), x["currency"]]
		if x["country"] == best: txt += "   ★ best  "
		if side == "buy" and x["blocked"] != "": txt += "   – " + x["blocked"].to_lower()
		pm.add_icon_radio_check_item(Flags.texture(x["country"], x["flag"]), txt, i)
		pm.set_item_checked(i, x["country"] == cid)
		pm.set_item_disabled(i, side == "buy" and x["blocked"] != "")
	pm.id_pressed.connect(func(i: int):
		var id: String = list[i]["country"]
		if id == best: pick.erase(key)
		else: pick[key] = id
		refresh())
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
	top.add_child(T.with_tip(T.num("bought %.2f · sold %.2f %s" % [now["bought"], now["sold"], p["currency"]], 13, T.INK if traded else T.FADED),
		"Trade with %s this year (last year: bought %.2f, sold %.2f %s)" % [p["name"], p["prev"]["bought"], p["prev"]["sold"], p["currency"]]))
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


func _price(v: float) -> String:
	return ("%.3f" if v >= 0.1 else ("%.4f" if v >= 0.01 else "%.5f")) % v


func _amt(a: float, unit: String) -> String:
	return ("%.1f bn M" % a) if unit == "bn M" else ("%.1f %s" % [a, unit])
