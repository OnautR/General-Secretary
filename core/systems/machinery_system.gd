extends RefCounted
## Import of Western machinery (data/machinery.json).
## A package is ordered for one works of a matching Kombinat and arrives after its lead time.
##   Price (bn VM)  = base_vm + vm_per_output × the works' capacity, cheaper with negotiating power.
##   Financing      – cash: paid at once from the VM reserves
##                  – credit: paid on delivery with new Western credit (not during a credit freeze)
##                  – compensation: no hard currency; the works delivers goods back for some years
##   COCOM          – embargoed packages (and "sensitive" ones while Cold War tension is high) go
##                    through KoKo front companies: dearer, one year slower, and every deal adds
##                    "heat". At heat 1 the deal is exposed: tension rises, negotiating power falls,
##                    pending KoKo deliveries slip a year.
##   Delivery       – the works runs on Western machines from then on (the "west" production method:
##                    MethodsSystem), plus the package's capacity and less wear. Ordered per Kombinat
##                    through "set_method"; "order_machinery" orders one works.
##   Spare parts    – every installed package costs VM each year; unpaid parts let it decay.
## State: state["machinery"]; installs are listed per works in factories[id]["western"].

const Industry := preload("res://core/systems/industry_system.gd")


static func init_state(st: Dictionary) -> void:
	st["machinery"] = {"orders": [], "compensation": [], "heat": 0.0, "vk_penalty": 0.0, "news": [],
		"year_cash": 0.0, "delivered_vm": 0.0, "exposures": 0}


static func _p(reg, k: String) -> float:
	return float(reg.machinery["params"][k])


## True if the package can only be bought through KoKo right now.
static func embargoed(st: Dictionary, reg, pkg: Dictionary) -> bool:
	var tension: float = float(st.get("coldwar", {}).get("tension", 50.0))
	return bool(pkg["cocom"]) or (bool(pkg["sensitive"]) and tension >= _p(reg, "tension_embargo"))


## Chance-free exposure risk of one KoKo deal (added to the heat).
static func koko_risk(st: Dictionary, reg) -> float:
	var tension: float = float(st.get("coldwar", {}).get("tension", 50.0))
	return _p(reg, "koko_risk") * tension / 50.0


## Price, lead time and conditions of a package for a works.
static func quote(st: Dictionary, reg, package_id: String, factory_id: String, financing: String = "credit") -> Dictionary:
	var pkg: Dictionary = reg.package(package_id)
	if pkg.is_empty(): return {"ok": false, "error": "Unknown package"}
	var f: Dictionary = st["factories"].get(factory_id, {})
	if f.is_empty(): return {"ok": false, "error": "Unknown works"}
	var fd: Dictionary = Industry.work_def(st, reg, factory_id)
	var vk: float = float(st["macro"].get("VK", 40.0))
	var mult: float = clampf(1.0 - _p(reg, "vk_price_per_point") * (vk - _p(reg, "vk_ref")), _p(reg, "price_min_mult"), _p(reg, "price_max_mult"))
	var koko := embargoed(st, reg, pkg)
	var price: float = (float(pkg["base_vm"]) + float(pkg["vm_per_output"]) * float(f["output"])) * mult * (_p(reg, "koko_price_mult") if koko else 1.0)
	var lead: int = int(pkg["lead"]) + (int(_p(reg, "koko_extra_years")) if koko else 0)
	var gain: float = float(reg.kombinat(fd["kombinat"])["modernisation_gain"])
	var why := ""
	if not fd["kombinat"] in pkg["kombinate"]: why = "Not suitable for this Kombinat"
	elif _pending(st, package_id, factory_id): why = "Already ordered for this works"
	elif financing == "cash" and float(st["accounts"]["vm_reserves"]) + 1e-9 < price: why = "Not enough hard-currency reserves (%.2f bn VM)" % float(st["accounts"]["vm_reserves"])
	elif financing == "credit" and float(st["macro"]["DQ"]) >= float(reg.params["dq_krit"]): why = "Credit freeze: Western banks refuse new credit"
	elif financing == "compensation" and not pkg["compensation"]: why = "No Western firm takes goods for this"
	elif financing == "compensation" and koko: why = "KoKo deals are paid in cash or credit"
	elif not financing in ["cash", "credit", "compensation"]: why = "Unknown financing"
	var comp_years: int = int(_p(reg, "compensation_years"))
	return {"ok": why == "", "error": why, "package": package_id, "name": pkg["name"], "origin": pkg["origin"], "factory": factory_id,
		"price": price, "lead": lead, "arrive_year": int(st["year"]) + lead, "koko": koko, "risk": koko_risk(st, reg) if koko else 0.0,
		"heat": float(st["machinery"]["heat"]), "tech": maxf(0.0, Industry.method_level(reg, "west", fd["kombinat"]) - float(f["tech"])), "capacity": float(pkg["capacity"]), "wear": float(pkg["wear"]),
		"spare": price * _p(reg, "spare_share"), "financing": financing,
		"comp_per_year": price * _p(reg, "compensation_markup") / comp_years, "comp_years": comp_years,
		"text": pkg["text"], "can_compensate": bool(pkg["compensation"]) and not koko}


static func _pending(st: Dictionary, package_id: String, factory_id: String) -> bool:
	for o in st["machinery"]["orders"]:
		if o["package"] == package_id and o["factory"] == factory_id: return true
	return false


## Packages that fit a works, each with a credit quote.
static func options_for_works(st: Dictionary, reg, factory_id: String) -> Array:
	var fd: Dictionary = Industry.work_def(st, reg, factory_id)
	var out := []
	if fd.is_empty(): return out
	for pkg in reg.machinery["packages"]:
		if fd["kombinat"] in pkg["kombinate"]:
			out.append(quote(st, reg, pkg["id"], factory_id, "credit"))
	return out


## Command "order_machinery": {package, factory, financing}.
static func order(st: Dictionary, reg, package_id: String, factory_id: String, financing: String) -> Dictionary:
	var q := quote(st, reg, package_id, factory_id, financing)
	if not q["ok"]: return q
	var ms: Dictionary = st["machinery"]
	if financing == "cash":
		st["accounts"]["vm_reserves"] = float(st["accounts"]["vm_reserves"]) - float(q["price"])
		ms["year_cash"] = float(ms["year_cash"]) + float(q["price"])
	var o := {"id": st["next_id"], "package": package_id, "factory": factory_id, "financing": financing, "price": q["price"],
		"arrive_year": q["arrive_year"], "koko": q["koko"], "ordered": float(st["year"]) + float(st.get("clock_day", 0)) / 365.0}
	st["next_id"] = int(st["next_id"]) + 1
	ms["orders"].append(o)
	var exposed := false
	if q["koko"]:
		ms["heat"] = float(ms["heat"]) + float(q["risk"])
		if float(ms["heat"]) >= 1.0:
			exposed = true
			_expose(st, reg)
	return {"ok": true, "order": o, "exposed": exposed}


## A KoKo deal is uncovered by Western customs or the press.
static func _expose(st: Dictionary, reg) -> void:
	var ms: Dictionary = st["machinery"]
	ms["heat"] = 0.0
	ms["exposures"] = int(ms["exposures"]) + 1
	ms["vk_penalty"] = float(ms["vk_penalty"]) + _p(reg, "exposure_VK")
	if st.has("coldwar"):
		st["coldwar"]["offset"] = float(st["coldwar"]["offset"]) + _p(reg, "exposure_tension")
		st["coldwar"]["tension"] = clampf(float(st["coldwar"]["tension"]) + _p(reg, "exposure_tension"), 0.0, 100.0)
	for o in ms["orders"]:
		if o["koko"]: o["arrive_year"] = int(o["arrive_year"]) + 1
	ms["news"].append({"type": "cocom", "text": "COCOM breach exposed: Western customs seize a KoKo shipment. Tension rises, pending deliveries slip a year."})


## Step 2 of the tick: exposure penalty on negotiating power, heat cools down, news become events.
static func apply_buffs(st: Dictionary, reg, t: Dictionary) -> void:
	var ms: Dictionary = st["machinery"]
	t["buffs"]["VK"] += float(ms["vk_penalty"])
	ms["vk_penalty"] = float(ms["vk_penalty"]) * _p(reg, "exposure_vk_decay")
	ms["heat"] = float(ms["heat"]) * (1.0 - _p(reg, "heat_decay"))
	for n in ms["news"]: t["events"].append(n)
	ms["news"] = []


## Year-end (inside the allocation): deliveries, credit payments, spare parts, compensation goods.
## `rent` = VM per bn M of exports (turns VM owed into goods). Returns the year's flows:
##   {credit_vm, spare_vm, cash_vm, delivered_vm, comp_goods}
static func year_end(st: Dictionary, reg, t: Dictionary, rent: float) -> Dictionary:
	var ms: Dictionary = st["machinery"]
	var credit := 0.0
	var delivered := 0.0
	var freeze: bool = float(t["prev"]["DQ"]) >= float(reg.params["dq_krit"])
	var left := []
	for o in ms["orders"]:
		if int(o["arrive_year"]) > int(t["year"]):
			left.append(o); continue
		if o["financing"] == "credit" and freeze:
			if float(st["accounts"]["vm_reserves"]) >= float(o["price"]):
				st["accounts"]["vm_reserves"] = float(st["accounts"]["vm_reserves"]) - float(o["price"])
				ms["year_cash"] = float(ms["year_cash"]) + float(o["price"])
			else:
				o["arrive_year"] = int(o["arrive_year"]) + 1
				t["events"].append({"type": "machinery", "text": "Credit freeze: the supplier holds back %s." % reg.package(o["package"])["name"]})
				left.append(o); continue
		elif o["financing"] == "credit":
			credit += float(o["price"])
		_deliver(st, reg, t, o)
		delivered += float(o["price"])
	ms["orders"] = left
	# compensation: goods leave the country instead of hard currency
	var comp_goods := 0.0
	var comps := []
	for c in ms["compensation"]:
		comp_goods += float(c["per_year"]) / maxf(rent, 0.1)
		c["years_left"] = int(c["years_left"]) - 1
		if int(c["years_left"]) > 0: comps.append(c)
	ms["compensation"] = comps
	var spare := 0.0
	for id in st["factories"]:
		for w in st["factories"][id].get("western", []):
			spare += float(w["spare"])
	var cash: float = ms["year_cash"]
	ms["year_cash"] = 0.0
	ms["delivered_vm"] = delivered
	return {"credit_vm": credit, "spare_vm": spare, "cash_vm": cash, "delivered_vm": delivered, "comp_goods": comp_goods}


static func _deliver(st: Dictionary, reg, t: Dictionary, o: Dictionary) -> void:
	var pkg: Dictionary = reg.package(o["package"])
	var f: Dictionary = st["factories"][o["factory"]]
	var fd: Dictionary = Industry.work_def(st, reg, o["factory"])
	# the works now runs on Western machines: technology at the Western method's level (data/machine_methods.json)
	var level: float = Industry.method_level(reg, "west", fd["kombinat"])
	var tech: float = maxf(0.0, level - float(f["tech"]))
	f["tech"] = maxf(float(f["tech"]), level)
	f["method"] = "west"
	f["output"] = float(f["output"]) * (1.0 + float(pkg["capacity"]))
	f["wear"] = maxf(0.0, float(f["wear"]) + float(pkg["wear"]))
	if not f.has("western"): f["western"] = []
	f["western"].append({"package": o["package"], "tech": tech, "spare": float(o["price"]) * _p(reg, "spare_share"), "year": int(t["year"])})
	if o["financing"] == "compensation":
		var n: int = int(_p(reg, "compensation_years"))
		st["machinery"]["compensation"].append({"factory": o["factory"], "package": o["package"],
			"per_year": float(o["price"]) * _p(reg, "compensation_markup") / n, "years_left": n})
	t["events"].append({"type": "machinery", "text": "%s installed at %s." % [pkg["name"], fd["name"]]})


## Spare parts could only be paid in part (`share_unpaid` 0–1): installed machines decay.
static func spare_parts_missing(st: Dictionary, reg, t: Dictionary, share_unpaid: float) -> void:
	if share_unpaid <= 0.0: return
	var hit := 0
	for id in st["factories"]:
		for w in st["factories"][id].get("western", []):
			var loss: float = minf(float(w["tech"]), _p(reg, "unpaid_tech_decay") * share_unpaid)
			w["tech"] = float(w["tech"]) - loss
			st["factories"][id]["tech"] = float(st["factories"][id]["tech"]) - loss
			hit += 1
	if hit > 0:
		t["events"].append({"type": "machinery", "text": "No hard currency for spare parts: %d Western installations stand idle part of the year." % hit})


## Everything the machinery page needs.
static func view(st: Dictionary, reg) -> Dictionary:
	var ms: Dictionary = st["machinery"]
	var orders := []
	for o in ms["orders"]:
		var e: Dictionary = o.duplicate()
		e["name"] = reg.package(o["package"])["name"]; e["works"] = Industry.work_def(st, reg, o["factory"])["name"]
		orders.append(e)
	var installed := []
	var spare := 0.0
	for fd in Industry.works(st, reg):
		for w in st["factories"][fd["id"]].get("western", []):
			installed.append({"package": w["package"], "name": reg.package(w["package"])["name"], "works": fd["name"], "bezirk": fd["bezirk"],
				"tech": w["tech"], "spare": w["spare"], "year": w["year"]})
			spare += float(w["spare"])
	var comps := []
	for c in ms["compensation"]:
		comps.append({"works": Industry.work_def(st, reg, c["factory"])["name"], "name": reg.package(c["package"])["name"],
			"per_year": c["per_year"], "years_left": c["years_left"]})
	var embargo := []
	for pkg in reg.machinery["packages"]:
		if embargoed(st, reg, pkg): embargo.append(pkg["id"])
	return {"orders": orders, "installed": installed, "compensation": comps, "spare": spare, "heat": ms["heat"],
		"risk": koko_risk(st, reg), "exposures": ms["exposures"], "embargoed": embargo, "packages": reg.machinery["packages"],
		"financing": reg.machinery["financing"], "reserves": st["accounts"]["vm_reserves"],
		"credit_freeze": float(st["macro"]["DQ"]) >= float(reg.params["dq_krit"])}
