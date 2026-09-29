extends RefCounted
## Map mode provider: turns region metrics into values, colours and legends.
## The map UI never computes anything itself – it asks this class.
## See docs/MAP_INTERFACE.md.

const Industry := preload("res://core/systems/industry_system.gd")


static func list_modes(reg) -> Array:
	var out := []
	for m in reg.map_modes:
		out.append({"id": m["id"], "name": m["name"]})
	return out


## Returns {mode, name, kind, regions: {id: {value, label, t, color}}, bezirke: {id: {…}}, legend: {...}}.
## Numeric modes are coloured per Bezirk (legend over the Bezirke); regions keep their own values for labels.
static func evaluate(st: Dictionary, reg, mode_id: String) -> Dictionary:
	var mode: Dictionary = reg.map_mode(mode_id)
	var metrics := Industry.region_metrics(st, reg)
	var bm := Industry.bezirk_metrics(st, reg)
	var res := {"mode": mode_id, "name": mode["name"], "kind": mode.get("kind", "numeric"), "regions": {}, "bezirke": {}, "legend": {}}
	if res["kind"] == "categorical":
		var cats: Dictionary = mode["categories"]
		for rid in metrics:
			var v: String = metrics[rid][mode["metric"]]
			res["regions"][rid] = {"value": v, "label": v, "t": 0.0, "color": Color(cats.get(v, "#9e9e9e"))}
		for bz in bm:
			var v: String = bm[bz][mode["metric"]]
			res["bezirke"][bz] = {"value": v, "label": v, "t": 0.0, "color": Color(cats.get(v, "#9e9e9e"))}
		res["legend"] = {"categories": cats}
		return res
	var lo := INF
	var hi := -INF
	for bz in bm:
		var v: float = bm[bz][mode["metric"]]
		lo = minf(lo, v); hi = maxf(hi, v)
	if mode["scale"] is Array:
		lo = float(mode["scale"][0]); hi = float(mode["scale"][1])
	var c0 := Color(mode["palette"][0])
	var c1 := Color(mode["palette"][1])
	for pair in [[metrics, "regions"], [bm, "bezirke"]]:
		var src: Dictionary = pair[0]
		for id in src:
			var v: float = src[id][mode["metric"]]
			var tt: float = 0.5 if is_equal_approx(lo, hi) else clampf((v - lo) / (hi - lo), 0.0, 1.0)
			res[pair[1]][id] = {"value": v, "label": mode["format"] % v, "t": tt, "color": c0.lerp(c1, tt)}
	res["legend"] = {"min": lo, "max": hi, "min_label": mode["format"] % lo, "max_label": mode["format"] % hi,
		"colors": [c0, c1], "higher_is_good": mode["higher_is_good"]}
	return res


## Deposit markers (placed at their Bezirk) with remaining reserves.
static func deposit_markers(st: Dictionary, reg) -> Array:
	var out := []
	for d in reg.deposits:
		out.append({"id": d["id"], "name": d["name"], "resource": d["resource"], "bezirk": d["bezirk"],
			"coords": reg.bezirk(d["bezirk"])["centroid"], "reserves": st["resources"]["deposits"][d["id"]]})
	return out


## Factory markers for the map (position, size, colour by good).
static func factory_markers(st: Dictionary, reg) -> Array:
	var out := []
	for fd in Industry.works(st, reg):
		if fd["good"] == null:
			continue
		var f: Dictionary = st["factories"][fd["id"]]
		out.append({"id": fd["id"], "name": fd["name"], "region": fd["region"], "bezirk": fd["bezirk"], "kombinat": fd["kombinat"],
			"good": fd["good"], "coords": fd["coords"], "output": f["actual"], "tech": f["tech"]})
	return out
