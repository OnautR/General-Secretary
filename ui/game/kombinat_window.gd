extends "res://ui/game/proto/proto_window.gd"
## Kombinat window (prototype "Fenster: Kombinat"): key figures, input demand, expansion
## under way and the actions Expand / Modernise (opens Update machines for this Kombinat). Tabs: Overview · Production · Workforce · Expansion.

const RES_ICONS := {"lignite": "power", "hard_coal": "power", "oil": "power", "gas": "power",
	"iron_ore": "copper", "copper": "copper", "potash": "copper"}
const TYPE_NAMES := {"modernise": "Renewing machines", "retool": "Retooling", "expand": "Expansion", "overhaul": "General overhaul",
	"install": "Installing machines"}

var kid := ""


func setup(h, kombinat_id: String) -> void:
	kid = kombinat_id
	tab_names = ["Overview", "Production", "Workforce", "Expansion"]
	base_setup(h, _k(h.game)["name"])


func _k(g = null) -> Dictionary:
	for k in (g if g != null else game).kombinate():
		if k["id"] == kid: return k
	return {}


func _projects(k: Dictionary) -> Array:
	var ids := []
	for s in k["sites"]: ids.append(s["id"])
	var out := []
	for pr in game.state["projects"]:
		if pr["target"] in ids: out.append(pr)
	return out


func _site_name(k: Dictionary, id: String) -> String:
	for s in k["sites"]:
		if s["id"] == id: return s["name"]
	return id


## Site for an upgrade: expand the biggest works, modernise the most outdated one (not already busy).
func _target(k: Dictionary, type_id: String) -> Dictionary:
	var busy := {}
	for pr in game.state["projects"]: busy[pr["target"] + pr["type"]] = true
	var best := {}
	for s in k["sites"]:
		if not s["upgradable"] or busy.has(s["id"] + type_id): continue
		if best.is_empty() or (type_id == "expand" and s["capacity"] > best["capacity"]) or (type_id == "modernise" and s["tech"] < best["tech"]):
			best = s
	return best


func build_content(y: float) -> float:
	var k := _k()
	if k.is_empty(): return y
	match tab:
		0: return _overview(k, y)
		1: return _production(k, y)
		2: return _workforce(k, y)
		_: return _expansion(k, y)


# ---------------- Overview (exactly the prototype layout) ----------------
func _overview(k: Dictionary, y: float) -> float:
	var x := key_row(y, 0, "Output", "money_m", "Value of everything the Kombinat produces in a year (bn Mark).")
	var o: float = k["output"]
	var l := T.label_bold("%s bn" % T.money(o, 2), 17); l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	at(self, l, Vector2(x, y + 4), Vector2(96, 28))
	var d: float = o - float(k["output_prev"])
	var dl := T.label_bold("%s / year" % T.signed(d, 2), 15, T.GOOD if d >= 0.0 else T.BAD)
	dl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; at(self, dl, Vector2(x + 106, y + 4), Vector2(140, 28))
	x = key_row(y + 36, 1, "Plan fulfilment", "plan_disc", "Output against the plan target. Below 100 % the plan is behind.")
	var plan: float = k["plan"]
	field("%.0f %%" % (plan * 100.0), Vector2(x, y + 40), Vector2(280, 28), plan >= 1.0, T.INK if plan >= 1.0 else T.BAD, true, HORIZONTAL_ALIGNMENT_CENTER, 15)
	x = key_row(y + 72, 2, "Workforce", "workers", "Workers employed. The bar shows how much of the capacity is in use.")
	var bar := ProtoBar.new("green", Vector2(280, 26))
	bar.value = o / maxf(float(k["capacity"]), 1e-9)
	bar.text = "%s workers" % T.thousands(float(k["workers"]) * 1000.0)
	bar.tooltip_text = "Bar = capacity in use (%.0f %%)\nOutput per worker %.0f k M (%.0f %% of 1970)" % [bar.value * 100.0, k["productivity"], k["productivity_index"]]
	at(self, bar, Vector2(x, y + 77), Vector2(280, 26))
	# inputs
	rule(y + 125)
	var yy := y + 137.0
	at(self, T.label("Demand", 16, T.ACCENT), Vector2(20, yy))
	at(self, T.info("Raw materials the works need at full capacity (* = critical: a shortage cuts output in full, other inputs only partly).\ncovered = met by domestic output and plan imports · from reserves = extra RGW imports or stock · short = not covered, output falls", 15.0), Vector2(90, yy + 4), Vector2(15, 15))
	yy += 26.0
	var bal := {}
	for r in game.resource_view()["resources"]: bal[r["id"]] = r
	if k["inputs"].is_empty():
		text("No raw material inputs.", Vector2(20, yy + 4), 14, T.MUTED); yy += 34.0
	for res in k["inputs"]:
		var r: Dictionary = bal[res]
		var need := 0.0
		for s in k["sites"]: need += float(s["capacity"]) * float(k["inputs"][res])
		icon(RES_ICONS.get(res, "copper"), 26, Vector2(20, yy))
		var nm := T.label(hud.RESOURCE_NAMES.get(res, r["name"]) + (" *" if res in k["critical"] else ""), 15, T.INK_SOFT)
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; at(self, nm, Vector2(56, yy), Vector2(112, 26))
		field("%.2f %s" % [need, r["unit"]], Vector2(178, yy), Vector2(160, 26))
		var b: Dictionary = r["balance"]
		if float(b.get("shortage", 0.0)) > 1e-9:
			field("short", Vector2(348, yy), Vector2(188, 26), true, T.BAD, true, HORIZONTAL_ALIGNMENT_CENTER)
		elif float(b.get("extra_import", 0.0)) + float(b.get("from_stock", 0.0)) > 1e-9:
			field("from reserves", Vector2(348, yy), Vector2(188, 26), false, T.WARN, false, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			field("covered", Vector2(348, yy), Vector2(188, 26), false, T.OK_SOFT, false, HORIZONTAL_ALIGNMENT_CENTER)
		yy += 34.0
	# expansion
	yy += 2.0
	rule(yy); yy += 10.0
	var prs := _projects(k)
	if prs.size() > 0:
		var pr: Dictionary = prs[0]
		caption("%s: %s" % [TYPE_NAMES.get(pr["type"], pr["name"]), _site_name(k, pr["target"])], Vector2(20, yy - 8), 400, HORIZONTAL_ALIGNMENT_LEFT)
		var fin := T.label(_eta(pr), 13, T.MUTED); fin.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		at(self, fin, Vector2(340, yy + 2), Vector2(200, 18))
		progress(yy + 30, game.project_progress(pr))
		var after: String = game.reg.works_action(pr["type"]).get("text", "Machines from the stockpile: technology up.")
		if prs.size() > 1: after += " · %d more project(s) running" % (prs.size() - 1)
		text(after, Vector2(20, yy + 62))
	else:
		caption("No expansion under way", Vector2(20, yy - 8), 400, HORIZONTAL_ALIGNMENT_LEFT)
		var t := _target(k, "expand")
		if not t.is_empty():
			var c: Dictionary = game.works_cost(t["id"], "expand")
			text("Expand %s: %.2f bn M from the construction fund (%.2f of it machines), %d years, then +10 %% capacity" % [t["name"], c["cost"], c["machines"], c["years"]], Vector2(20, yy + 30))
	yy = maxf(yy + 104.0, 506.0)
	_actions(k, yy)
	return yy + 62.0


func _actions(k: Dictionary, y: float) -> void:
	var te := _target(k, "expand")
	var be := T.action_button("Expand", _upgrade.bind(te, "expand"), true, 170)
	be.disabled = te.is_empty()
	be.tooltip_text = _cost_tip(te, "expand")
	at(self, be, Vector2(20, y), Vector2(170, 44))
	var bm := T.action_button("Modernise", hud.open_machines.bind(kid), false, 150)
	bm.tooltip_text = "Update machines: choose the machines this Kombinat's works run on (old, standard, Western, modern)."
	at(self, bm, Vector2(200, y), Vector2(150, 44))
	confirm_button(Vector2(488, y - 4))


func _cost_tip(s: Dictionary, type_id: String) -> String:
	if s.is_empty(): return "All works are busy or cannot be upgraded."
	var c: Dictionary = game.works_cost(s["id"], type_id)
	var u: Dictionary = game.reg.works_action(type_id)
	return "%s: %s\n%s\n%.2f bn M from the construction fund (machines %.2f) · %d year(s)" % [u["name"], s["name"], u["text"], c["cost"], c["machines"], c["years"]]


func _eta(pr: Dictionary) -> String:
	var v: Array = game.construction_view()
	for e in v:
		if int(e["id"]) == int(pr["id"]):
			var left: float = e["years_left"]
			return "stalled – no funds" if left < 0.0 else ("done this year" if left <= 1.0 else "about %.0f years" % ceilf(left))
	return ""


func _upgrade(s: Dictionary, type_id: String) -> void:
	if s.is_empty(): return
	run({"type": "build", "project": type_id, "factory": s["id"]}, "%s started" % TYPE_NAMES[type_id], s["name"])


# ---------------- other tabs ----------------
func _site_head(s: Dictionary, y: float) -> void:
	var n := T.label_bold(s["name"], 15); n.clip_text = true; n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	at(self, n, Vector2(20, y), Vector2(360, 22))
	var b := T.label("Bezirk " + s["bezirk_name"], 13, T.MUTED); b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	at(self, b, Vector2(380, y + 2), Vector2(160, 20))


func _production(k: Dictionary, y: float) -> float:
	var yy := y
	for s in k["sites"]:
		_site_head(s, yy)
		var bar := ProtoBar.new("green", Vector2(520, 22)); bar.font_size = 14
		bar.value = float(s["output"]) / maxf(float(s["capacity"]), 1e-9)
		bar.text = "%s / %s bn M" % [T.money(s["output"], 2), T.money(s["capacity"], 2)]
		at(self, bar, Vector2(20, yy + 26), Vector2(520, 22))
		yy += 54.0
		if s["shortfall"] > 0.001:
			text("−%.0f %% – %s" % [s["shortfall"] * 100.0, s["shortfall_reason"]], Vector2(20, yy - 4), 13, T.BAD); yy += 20.0
		yy += 6.0
	return _footer(k, yy)


func _workforce(k: Dictionary, y: float) -> float:
	var x := key_row(y, 0, "Productivity", "workers", "Output per worker, and against 1970. Better machines (Update machines) raise it.")
	field("%.0f k M per worker · %.0f %% of 1970" % [k["productivity"], k["productivity_index"]], Vector2(x, y + 4), Vector2(290, 28), k["productivity_index"] >= 100.0, T.INK, true, HORIZONTAL_ALIGNMENT_CENTER)
	var yy := y + 48.0
	for s in k["sites"]:
		_site_head(s, yy)
		field("%s workers" % T.thousands(float(s["workers"]) * 1000.0), Vector2(20, yy + 26), Vector2(250, 26))
		field("%.0f k M per worker" % s["productivity"], Vector2(280, yy + 26), Vector2(260, 26))
		yy += 64.0
	return _footer(k, yy)


func _expansion(k: Dictionary, y: float) -> float:
	var yy := y
	var busy := {}
	for pr in game.state["projects"]: busy[pr["target"]] = pr
	for s in k["sites"]:
		_site_head(s, yy)
		if busy.has(s["id"]):
			var pr: Dictionary = busy[s["id"]]
			text("%s – %s" % [TYPE_NAMES.get(pr["type"], pr["name"]), _eta(pr)], Vector2(20, yy + 26), 13, T.MUTED)
			progress(yy + 46, game.project_progress(pr), 20, 520)
			yy += 82.0
			continue
		var tl := T.label("Tech %.0f · wear %.0f %%" % [s["tech"], s["wear"]], 13, T.MUTED); at(self, tl, Vector2(20, yy + 34))
		if not s["upgradable"]:
			text("cannot be upgraded", Vector2(200, yy + 34), 13, T.MUTED); yy += 64.0; continue
		var col := 180.0
		for t in ["modernise", "expand", "overhaul"]:
			var b := T.action_button({"modernise": "Renew", "expand": "Expand", "overhaul": "Overhaul"}[t], _upgrade.bind(s, t), t == "expand", 114, 34)
			b.tooltip_text = _cost_tip(s, t); at(self, b, Vector2(col, yy + 26), Vector2(114, 34)); col += 120.0
		yy += 70.0
	return _footer(k, yy)


func _footer(_k: Dictionary, yy: float) -> float:
	var y := maxf(yy + 8.0, 506.0)
	confirm_button(Vector2(488, y - 4))
	return y + 62.0
