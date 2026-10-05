extends RefCounted
## Production methods: which generation of machines the works of a Kombinat run on (data/machine_methods.json).
##   level     – a method sets the technology of its works: 100 + (tech − 100) × the Kombinat's modernisation gain
##   upkeep    – every year domestic machines replace the worn ones (upkeep × output), taken automatically from
##               domestic machine production, then the stockpile (EconomySystem). Covered: technology holds at the
##               method's level and wins back lost ground; short: it ages (IndustrySystem.update_capital).
##   switching – command "set_method" {kombinat, method, financing?}: a domestic method retools every works as a
##               construction project (fund + domestic machines); the Western method orders the best fitting
##               Western machinery package for every works (MachinerySystem). Each works switches when ready.
##   research  – a method with "research" stays locked until state["research"][key] is true.
## State: state["methods"] = {kombinat: method chosen}; factories[id]["method"] = the method a works runs on now.

const Industry := preload("res://core/systems/industry_system.gd")
const Machinery := preload("res://core/systems/machinery_system.gd")
const Construction := preload("res://core/systems/construction_system.gd")


static func init_state(st: Dictionary, reg) -> void:
	st["methods"] = {}
	fill_missing(st, reg)


## Older saves: every Kombinat and works without a method runs on the start method.
static func fill_missing(st: Dictionary, reg) -> void:
	var start: String = reg.methods["start"]
	if not st.has("methods"): st["methods"] = {}
	for k in reg.kombinate:
		if not st["methods"].has(k["id"]): st["methods"][k["id"]] = start
	for id in st["factories"]:
		if not st["factories"][id].has("method"): st["factories"][id]["method"] = start


## "" or why a method cannot be chosen yet (research).
static func locked(st: Dictionary, m: Dictionary) -> String:
	if m.has("research") and not bool(st.get("research", {}).get(m["research"], false)):
		return "Needs research first"
	return ""


## Works of a Kombinat that can be retooled.
static func kombinat_works(st: Dictionary, reg, kombinat_id: String) -> Array:
	var out := []
	for fd in Industry.works(st, reg):
		if fd["kombinat"] == kombinat_id and fd["upgradable"]: out.append(fd)
	return out


## Domestic machines (bn M) the works need this year to replace worn ones.
static func upkeep_need(st: Dictionary, reg) -> float:
	var s := 0.0
	for id in st["factories"]:
		var f: Dictionary = st["factories"][id]
		s += float(f["output"]) * float(reg.method(f.get("method", reg.methods["start"])).get("upkeep", 0.0))
	return s


## Technology level every works is held at by its machines: {works id: level}.
static func targets(st: Dictionary, reg) -> Dictionary:
	return Industry.method_targets(st, reg)


## Retooling of a Kombinat under way: construction projects and Western orders for its works.
static func pending(st: Dictionary, reg, kombinat_id: String) -> Dictionary:
	var ids := {}
	for fd in kombinat_works(st, reg, kombinat_id): ids[fd["id"]] = true
	var projects := []
	for pr in st["projects"]:
		if pr["type"] == "retool" and ids.has(pr["target"]): projects.append(pr)
	var orders := []
	for o in st["machinery"]["orders"]:
		if ids.has(o["factory"]): orders.append(o)
	return {"projects": projects, "orders": orders, "count": projects.size() + orders.size()}


## The cost of switching a Kombinat to a method: per works and in total.
##   {currency "M"|"VM", cost, machines (domestic, bn M), years, spare_vm (a year), works: [{id, cost, package, error}], error}
static func switch_cost(st: Dictionary, reg, kombinat_id: String, method_id: String, financing: String = "credit") -> Dictionary:
	var m: Dictionary = reg.method(method_id)
	var out := {"currency": "VM" if m.get("western", false) else "M", "cost": 0.0, "machines": 0.0, "years": int(m.get("years", 1)),
		"spare_vm": 0.0, "works": [], "error": ""}
	for fd in kombinat_works(st, reg, kombinat_id):
		var f: Dictionary = st["factories"][fd["id"]]
		if f.get("method", "") == method_id: continue
		var w := {"id": fd["id"], "name": fd["name"], "cost": 0.0, "package": "", "error": ""}
		if m.get("western", false):
			var q := _best_package(st, reg, fd["id"], financing)
			if q.is_empty(): w["error"] = "No Western supplier for %s" % fd["name"]
			else:
				w["package"] = q["package"]; w["package_name"] = q["name"]; w["cost"] = q["price"]; w["koko"] = q["koko"]
				out["years"] = maxi(int(out["years"]), int(q["lead"]))
				out["spare_vm"] = float(out["spare_vm"]) + float(q["spare"])
				if not q["ok"]: w["error"] = q["error"]
		else:
			w["cost"] = maxf(0.03, float(f["output"]) * float(m["retool_cost"]))
			out["machines"] = float(out["machines"]) + float(w["cost"]) * float(m["machine_share"])
		out["cost"] = float(out["cost"]) + float(w["cost"])
		if w["error"] != "" and out["error"] == "": out["error"] = w["error"]
		out["works"].append(w)
	return out


## The Western package that brings a works the most, with its quote ({} = none fits this Kombinat).
static func _best_package(st: Dictionary, reg, factory_id: String, financing: String) -> Dictionary:
	var best := {}
	for o in Machinery.options_for_works(st, reg, factory_id):
		var q: Dictionary = Machinery.quote(st, reg, o["package"], factory_id, financing)
		if best.is_empty() or (q["ok"] and not best["ok"]) or (q["ok"] == best["ok"] and float(q["capacity"]) > float(best["capacity"])): best = q
	return best


## "" or why a Kombinat cannot switch to a method now.
static func blocker(st: Dictionary, reg, kombinat_id: String, method_id: String, financing: String = "credit") -> String:
	var m: Dictionary = reg.method(method_id)
	if m.is_empty(): return "Unknown method"
	if kombinat_works(st, reg, kombinat_id).is_empty(): return "This Kombinat has no works to retool"
	if locked(st, m) != "": return locked(st, m)
	if st["methods"].get(kombinat_id, "") == method_id and switch_cost(st, reg, kombinat_id, method_id, financing)["works"].is_empty():
		return "All its works already run on these machines"
	if pending(st, reg, kombinat_id)["count"] > 0: return "Retooling under way – wait until it is finished"
	return switch_cost(st, reg, kombinat_id, method_id, financing)["error"]


## Command "set_method": {kombinat, method, financing?}.
static func set_method(st: Dictionary, reg, cmd: Dictionary) -> Dictionary:
	var kid: String = cmd.get("kombinat", ""); var mid: String = cmd.get("method", "")
	var financing: String = cmd.get("financing", "credit")
	var why := blocker(st, reg, kid, mid, financing)
	if why != "": return {"ok": false, "error": why}
	var m: Dictionary = reg.method(mid)
	var sc := switch_cost(st, reg, kid, mid, financing)
	var n := 0
	for w in sc["works"]:
		if m.get("western", false):
			var r: Dictionary = Machinery.order(st, reg, w["package"], w["id"], financing)
			if not r["ok"]: return r
		else:
			var fd := Industry.work_def(st, reg, w["id"])
			st["projects"].append({"id": st["next_id"], "type": "retool", "kind": "works", "target": w["id"], "bezirk": fd["bezirk"],
				"kombinat": kid, "method": mid, "name": "Retooling: " + m["name"], "cost": w["cost"], "years": int(m["years"]),
				"machine_share": float(m["machine_share"]), "paid": 0.0, "start": Construction.now(st), "rate": 0.0, "overrun": 0.0})
			st["next_id"] = int(st["next_id"]) + 1
		n += 1
	st["methods"][kid] = mid
	return {"ok": true, "works": n, "currency": sc["currency"], "cost": sc["cost"]}


## What switching would bring: the finished retooling applied to a copy of the industry state, grown
## Construction.EST_YEARS years by the game's own rules. {gain (bn M national income a year), payback}.
static func estimate(st: Dictionary, reg, kombinat_id: String, method_id: String, financing: String = "credit") -> Dictionary:
	var m: Dictionary = reg.method(method_id)
	var sc := switch_cost(st, reg, kombinat_id, method_id, financing)
	var apply := func(b: Dictionary) -> void:
		for w in sc["works"]:
			var fd := Industry.work_def(st, reg, w["id"])
			var f: Dictionary = b["factories"][w["id"]]
			f["method"] = method_id
			f["tech"] = Industry.method_level(reg, method_id, fd["kombinat"])
			if w["package"] != "":
				var pkg: Dictionary = reg.package(w["package"])
				f["output"] = float(f["output"]) * (1.0 + float(pkg["capacity"]))
				f["wear"] = maxf(0.0, float(f["wear"]) + float(pkg["wear"]))
	var r := Construction.compare(st, reg, apply, float(sc["cost"]) if sc["currency"] == "M" else 0.0)
	if sc["currency"] == "VM": r["payback"] = -1
	return r


## Everything the Update machines menu needs for one Kombinat.
static func view(st: Dictionary, reg, kombinat_id: String, financing: String = "credit") -> Dictionary:
	var k: Dictionary = reg.kombinat(kombinat_id)
	var works := []
	for fd in kombinat_works(st, reg, kombinat_id):
		var f: Dictionary = st["factories"][fd["id"]]
		var mid: String = f.get("method", reg.methods["start"])
		works.append({"id": fd["id"], "name": fd["name"], "bezirk_name": reg.bezirk(fd["bezirk"])["name"], "method": mid,
			"method_name": reg.method(mid)["name"], "tech": f["tech"], "level": Industry.method_level(reg, mid, kombinat_id), "output": f["output"],
			"western": f.get("western", []).size()})
	var methods := []
	var cur: String = st["methods"].get(kombinat_id, reg.methods["start"])
	var out_sum := 0.0
	for w in works: out_sum += float(w["output"])
	for m in reg.methods["methods"]:
		var on := 0
		for w in works: if w["method"] == m["id"]: on += 1
		var why := blocker(st, reg, kombinat_id, m["id"], financing)
		var sc := switch_cost(st, reg, kombinat_id, m["id"], financing)
		var e := {"id": m["id"], "name": m["name"], "era": m["era"], "origin": m["origin"], "text": m["text"], "western": m.get("western", false),
			"level": Industry.method_level(reg, m["id"], kombinat_id), "current": cur == m["id"], "on": on, "works": works.size(),
			"locked": locked(st, m), "available": why == "", "reason": why, "cost": sc["cost"], "currency": sc["currency"], "years": sc["years"],
			"machines": sc["machines"], "spare_vm": sc["spare_vm"], "upkeep": out_sum * float(m.get("upkeep", 0.0)), "switch_works": sc["works"]}
		if why == "" or (e["locked"] == "" and not sc["works"].is_empty() and sc["error"] == ""):
			var est := estimate(st, reg, kombinat_id, m["id"], financing)
			e.merge({"gain": est["gain"], "total": est["total"], "payback": est["payback"]}, true)
		methods.append(e)
	return {"kombinat": kombinat_id, "name": k.get("name", kombinat_id), "good": k.get("good"), "gain_factor": k.get("modernisation_gain", 1.0),
		"current": cur, "works": works, "methods": methods, "pending": pending(st, reg, kombinat_id)}


## The menu's list: every Kombinat that can retool, with its method and how far its retooling is.
static func overview(st: Dictionary, reg) -> Array:
	var out := []
	for k in reg.kombinate:
		var ws := kombinat_works(st, reg, k["id"])
		if ws.is_empty() or k["good"] == null: continue
		var cur: String = st["methods"].get(k["id"], reg.methods["start"])
		var on := 0; var tech := 0.0; var cap := 0.0
		for fd in ws:
			var f: Dictionary = st["factories"][fd["id"]]
			if f.get("method", "") == cur: on += 1
			tech += float(f["tech"]) * float(f["output"]); cap += float(f["output"])
		out.append({"id": k["id"], "name": k["name"], "good": k["good"], "method": cur, "method_name": reg.method(cur)["name"],
			"on": on, "works": ws.size(), "tech": tech / maxf(cap, 1e-9), "pending": pending(st, reg, k["id"])["count"]})
	return out
