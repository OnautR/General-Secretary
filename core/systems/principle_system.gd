extends RefCounted
## Core laws (data/principles.json): one option per category is in force. A new option phases in over its
## `years`; its effects are buff channels like a policy's. Also German unification pressure: democratic and
## market options, West German pull (expectations, emigration) push it; at the limit the GDR is absorbed.
## State: st["principles"] = {current, prev, progress, unification, warned, unified}.

const STATUS := "German unification"


static func init_state(st: Dictionary, reg) -> void:
	var cur := {}
	var prog := {}
	for c in reg.principles["categories"]:
		cur[c["id"]] = c["options"][0]["id"]; prog[c["id"]] = 1.0
	st["principles"] = {"current": cur, "prev": cur.duplicate(), "progress": prog, "unification": 0.0,
		"warned": false, "unified": false}


## Saves made before core laws existed (or before a new category was added).
static func fill_missing(st: Dictionary, reg) -> void:
	if not st.has("principles"):
		init_state(st, reg); return
	var s: Dictionary = st["principles"]
	for c in reg.principles["categories"]:
		if not s["current"].has(c["id"]):
			s["current"][c["id"]] = c["options"][0]["id"]; s["prev"][c["id"]] = c["options"][0]["id"]; s["progress"][c["id"]] = 1.0


static func current(st: Dictionary, cat: String) -> String:
	return st["principles"]["current"][cat]


## Index of the option in force (used as the "level" of a core-law bill).
static func index_of(st: Dictionary, reg, cat: String) -> int:
	var opts: Array = reg.principle(cat)["options"]
	for i in opts.size():
		if opts[i]["id"] == current(st, cat): return i
	return 0


## Sum of a numeric field over all categories, blended by transition progress.
static func _sum(st: Dictionary, reg, field: String, only_new := false) -> float:
	var s: Dictionary = st["principles"]
	var total := 0.0
	for c in reg.principles["categories"]:
		var p: float = float(s["progress"][c["id"]])
		total += float(reg.option(s["current"][c["id"]]).get(field, 0.0)) * p
		if not only_new: total += float(reg.option(s["prev"][c["id"]]).get(field, 0.0)) * (1.0 - p)
	return total


## Tick step 2: the core laws' channel effects.
static func apply_buffs(st: Dictionary, reg, t: Dictionary) -> void:
	var s: Dictionary = st["principles"]
	var b: Dictionary = t["buffs"]
	for c in reg.principles["categories"]:
		var p: float = float(s["progress"][c["id"]])
		for pair in [[s["current"][c["id"]], p], [s["prev"][c["id"]], 1.0 - p]]:
			if float(pair[1]) <= 0.0: continue
			var fx: Dictionary = reg.option(pair[0])["effects"]
			for ch in fx: b[ch] += float(fx[ch]) * float(pair[1])


static func defence_mult(st: Dictionary, reg) -> float:
	if not st.has("principles"): return 1.0
	var s: Dictionary = st["principles"]
	var m := 0.0
	for c in reg.principles["categories"]:
		var p: float = float(s["progress"][c["id"]])
		m += float(reg.option(s["current"][c["id"]]).get("defence_mult", 1.0)) * p \
			+ float(reg.option(s["prev"][c["id"]]).get("defence_mult", 1.0)) * (1.0 - p) - 1.0
	return 1.0 + m


static func tension(st: Dictionary, reg) -> float: return _sum(st, reg, "tension") if st.has("principles") else 0.0


## How far the core laws count as a reform course for Moscow (adds to ColdWarSystem.reform_score).
static func reform(st: Dictionary, reg) -> float: return _sum(st, reg, "reform", true) if st.has("principles") else 0.0


## Whether a reform exists under an option of its core law (all options if it has no "requires").
static func available_under(reg, key: String, option_id: String) -> bool:
	var d: Dictionary = reg.policy(key) if reg.module(key).is_empty() else reg.module(key)
	return not d.has("requires") or option_id in d["requires"]


## Highest level a reform may have under the core laws in force (3 = no limit, 0 = not available).
static func cap(st: Dictionary, reg, key: String) -> int:
	var c := 3
	if not st.has("principles"): return c
	var d: Dictionary = reg.policy(key) if reg.module(key).is_empty() else reg.module(key)
	if d.has("core") and not available_under(reg, key, st["principles"]["current"][d["core"]]): return 0
	for cat in st["principles"]["current"]:
		c = mini(c, int(reg.option(st["principles"]["current"][cat]).get("caps", {}).get(key, 3)))
	return c


## Puts an option into force (after a passed bill, or directly for scenarios and tests).
## Reforms above the new caps are cut back at once.
static func set_option(st: Dictionary, reg, cat: String, option_id: String) -> Dictionary:
	var c: Dictionary = reg.principle(cat)
	if c.is_empty(): return {"ok": false, "error": "Unknown core law " + cat}
	var found := false
	for o in c["options"]: if o["id"] == option_id: found = true
	if not found: return {"ok": false, "error": "%s is not an option of %s" % [option_id, c["name"]]}
	var s: Dictionary = st["principles"]
	if s["current"][cat] == option_id: return {"ok": false, "error": "Already in force"}
	s["prev"][cat] = s["current"][cat]
	s["current"][cat] = option_id
	s["progress"][cat] = 0.0
	for x in reg.policies + reg.modules:
		var k: String = x["key"]
		var lim: int = cap(st, reg, k)
		if lim >= 3: continue
		if not reg.module(k).is_empty():
			st["modules"]["level"][k] = mini(int(st["modules"]["level"][k]), lim)
		elif float(st["policies"]["intensity"][k]) > float(reg.level_intensity[lim]):
			st["policies"]["intensity"][k] = float(reg.level_intensity[lim])
	return {"ok": true}


## After Cold War: phase-in progress and German unification pressure.
static func end_year(st: Dictionary, reg, t: Dictionary) -> void:
	var s: Dictionary = st["principles"]
	var n: Dictionary = t["new"]
	var u: Dictionary = reg.principles["params"]["unification"]
	var push := _sum(st, reg, "unif", true)
	for k in u["reforms"]: push += float(u["reforms"][k]) * float(st["policies"]["effective"].get(k, 0.0))
	for k in u["modules"]: push += float(u["modules"][k]) * float(st["modules"]["level"].get(k, 0)) / 3.0
	var openness := clampf(push / float(u["openness_full_at"]), 0.0, 1.0)
	var pull := float(u["pull_per_expectation_gap"]) * maxf(0.0, float(n["E"]) - float(n["LL"])) \
		+ float(u["pull_per_10k_emigrants"]) * float(n["O"]) / 10000.0
	var era: float = 1.0 if int(t["year"]) >= int(reg.coldwar["intervention"]["gorbachev_year"]) else float(u["before_gorbachev"])
	s["unification"] = clampf(float(s["unification"]) + (push + pull * openness) * era - float(u["decay"]), 0.0, float(u["limit"]))
	if not s["warned"] and float(s["unification"]) >= float(u["warning"]):
		s["warned"] = true
		t["events"].append({"type": "unification_warning", "text": "Bonn speaks openly of one Germany. Crowds in Leipzig and Berlin chant \"We are one people\"."})
	if float(s["unification"]) >= float(u["limit"]) and not s["unified"]:
		s["unified"] = true
		t["events"].append({"type": "unification", "text": "The Volkskammer votes to join the Federal Republic. The GDR ceases to exist."})
	if s["unified"]: n["status"] = STATUS
	for c in reg.principles["categories"]:
		var yrs := maxf(1.0, float(reg.option(s["current"][c["id"]])["years"]))
		s["progress"][c["id"]] = minf(1.0, float(s["progress"][c["id"]]) + 1.0 / yrs)
	n["unification"] = s["unification"]


## For the UI: categories with the option in force, transition and the reforms grouped under each.
static func view(st: Dictionary, reg) -> Dictionary:
	var s: Dictionary = st["principles"]
	var cats := []
	for c in reg.principles["categories"]:
		var reforms := []
		var available := []
		for x in reg.modules + reg.policies:
			if x.get("core", "") != c["id"]: continue
			reforms.append(x["key"])
			if available_under(reg, x["key"], s["current"][c["id"]]): available.append(x["key"])
		cats.append({"id": c["id"], "name": c["name"], "description": c["description"], "icon": c["icon"],
			"current": s["current"][c["id"]], "prev": s["prev"][c["id"]], "progress": s["progress"][c["id"]],
			"options": c["options"], "reforms": reforms, "available": available})
	var u: Dictionary = reg.principles["params"]["unification"]
	return {"categories": cats, "unification": s["unification"], "limit": u["limit"], "warning": u["warning"]}
