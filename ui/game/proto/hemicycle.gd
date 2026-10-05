extends Control
## Seat diagram of the Politbüro and the Central Committee (parliament-chart style).
##   inner two rings – the 20 Politbüro members (large seats with initials, clickable)
##   outer six rings – the 150 ZK seats, one wedge per faction
##   podium          – you, with the vote tally above
## Seats are laid out row by row (seats per row ∝ radius), sorted by angle and handed out
## to the factions left → right, so every faction forms a wedge across both bodies.
## Without votes it shows strength (all seats filled); with votes: filled = for, hollow = against.

signal seat_clicked(id: String)

const T := preload("res://ui/game/game_theme.gd")
const ORDER := ["ECON", "IDEO", "GS", "MOS", "SEC"]      # reformers left … hardliners right
const COLORS := {"ECON": Color("#34679c"), "IDEO": Color("#b3261e"), "GS": Color("#d3962a"),
	"MOS": Color("#74447f"), "SEC": Color("#4f5f30"), "LEADER": Color("#d3962a")}
const SHORT_CAPS := {"ECON": "ECONOMISTS", "IDEO": "IDEOLOGUES", "GS": "YOUR CADRES", "MOS": "MOSCOW LOYALISTS", "SEC": "SECURITY"}
const PB_ROWS := [0.37, 0.48]
const ZK_ROWS := 6
const ZK_IN := 0.62

var pol
var votes := {}            # member id -> bool; empty = strength view
var zk_yes := {}           # faction -> seats voting for
var selected := ""
var show_tally := true
var reveal := 1.0:
	set(v): reveal = v; queue_redraw()

var _pb := []              # {id, f, pos, r, i}
var _zk := []              # {f, pos, r, yes, i}
var _you := {}
var _wedges := {}           # faction -> [angle of first seat, angle of last seat]
var _hover := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(queue_redraw)


static func color(f: String) -> Color:
	return COLORS.get(f, T.MUTED)


func animate() -> void:
	reveal = 0.0
	create_tween().tween_property(self, "reveal", 1.0, 0.9).set_trans(Tween.TRANS_SINE)


func _compact() -> bool:
	return size.x < 700.0


func _geom() -> Array:
	var cy := size.y - 30.0
	var r := minf(size.x * 0.5 - 14.0, cy - 12.0) if _compact() else minf(size.x * 0.5 - 34.0, cy - 26.0)
	return [Vector2(size.x * 0.5, cy), r]


## Seat positions of rows at the given radii, n seats in total, sorted left → right.
static func _rows(c: Vector2, radii: Array, n: int) -> Array:
	var rsum := 0.0
	for x in radii: rsum += float(x)
	var counts := []
	var given := 0
	for i in radii.size():
		var k := n - given if i == radii.size() - 1 else roundi(n * float(radii[i]) / rsum)
		counts.append(k); given += k
	var out := []
	for i in radii.size():
		for j in int(counts[i]):
			var a := PI * (1.0 - (j + 0.5) / float(counts[i]))
			out.append({"a": a, "rad": float(radii[i]), "pos": c + Vector2(cos(a), -sin(a)) * float(radii[i])})
	out.sort_custom(func(x, y): return x["a"] > y["a"] + 1e-6 or (absf(x["a"] - y["a"]) <= 1e-6 and x["rad"] < y["rad"]))
	return out


func _layout() -> void:
	_pb.clear(); _zk.clear()
	if pol == null: return
	var g := _geom(); var c: Vector2 = g[0]; var R: float = g[1]
	# Politbüro
	var ids := []
	for f in ORDER:
		var ms: Array = pol.faction_members(f)
		var lead: String = pol.faction_leader(f)
		if lead != "":
			ms.erase(lead); ms.push_front(lead)
		for id in ms: ids.append([id, f])
	var radii := []
	for x in PB_ROWS: radii.append(float(x) * R)
	var seats := _rows(c, radii, ids.size())
	for i in seats.size():
		_pb.append({"id": ids[i][0], "f": ids[i][1], "pos": seats[i]["pos"], "r": 0.042 * R, "i": i})
	# Central Committee
	var zr := []
	var step := (0.975 - ZK_IN) / float(ZK_ROWS - 1)
	for i in ZK_ROWS: zr.append((ZK_IN + i * step) * R)
	var zs := _rows(c, zr, pol.zk_total())
	var k := 0
	_wedges.clear()
	for f in ORDER:
		var n: int = int(pol.st()["zk"].get(f, 0))
		if n > 0 and k < zs.size(): _wedges[f] = [float(zs[k]["a"]), float(zs[mini(k + n - 1, zs.size() - 1)]["a"])]
		var y: int = int(zk_yes.get(f, n)) if not votes.is_empty() else n
		# the seats of a wedge that vote for fill it from its outer-left edge
		for j in n:
			if k >= zs.size(): break
			_zk.append({"f": f, "pos": zs[k]["pos"], "r": 0.029 * R, "yes": j < y, "i": k})
			k += 1
	_you = {"id": "HONECKER", "pos": c + Vector2(0, -0.065 * R), "r": 0.055 * R}


func _draw() -> void:
	_layout()
	if pol == null: return
	var g := _geom(); var c: Vector2 = g[0]; var R: float = g[1]
	var font_h: Font = T.font("head"); var font_b: Font = T.font("bold")
	var compact := _compact()
	var step := (0.975 - ZK_IN) / float(ZK_ROWS - 1) * R
	# ---- chamber: floor, tiers, gangways, faction rim ----
	_half_disc(c + Vector2(0, 3), R + 20.0, Color(0, 0, 0, 0.10))
	_half_disc(c, R + 20.0, Color("#f1e3c6"))
	for i in ZK_ROWS:
		var rr := (ZK_IN + i * step / R) * R
		draw_arc(c, rr, PI, TAU, 120, Color("#ecdcbc") if i % 2 == 0 else Color("#e6d3af"), step, false)
	draw_arc(c, (ZK_IN - 0.035) * R + 0.5, PI, TAU, 120, Color(T.RIM, 0.55), 1.2, true)
	_half_disc(c, (ZK_IN - 0.045) * R, Color("#e9d8b6"))
	for x in PB_ROWS: draw_arc(c, float(x) * R, PI, TAU, 96, Color("#e1cca4"), 0.1 * R, false)
	for f in _wedges:        # gangways between the wedges
		var a: float = _wedges[f][0] + 0.5 * PI / 60.0
		if a >= PI - 0.01: continue
		var d := Vector2(cos(a), -sin(a))
		draw_line(c + d * (ZK_IN - 0.04) * R, c + d * (R + 20.0), Color("#f7eedb"), 4.0, true)
	for f in _wedges:        # faction band on the rim
		var w: Array = _wedges[f]
		draw_arc(c, R + 15.0, -float(w[0]) - 0.012, -float(w[1]) + 0.012, 32, color(f), 8.0, true)
	draw_arc(c, R + 20.0, PI, TAU, 120, T.RIM, 1.5, true)
	# podium: red carpet with a gold rim
	var pr := (PB_ROWS[0] - 0.075) * R
	_half_disc(c, pr + 4.0, Color("#c9a45c"))
	_half_disc(c, pr, T.BAND)
	_half_disc(c, pr * 0.72, Color("#8a322c"))
	draw_arc(c, pr - 5.0, PI, TAU, 64, Color("#e3a13a", 0.8), 1.2, true)
	draw_line(c + Vector2(-R - 26.0, 0), c + Vector2(R + 26.0, 0), T.RIM, 2.5)
	# captions: faction names outside the rim, bodies under the baseline
	if not compact:
		draw_string(font_b, Vector2(c.x - R - 20.0, c.y + 20.0), "CENTRAL COMMITTEE · %d SEATS" % pol.zk_total(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, T.MUTED)
		draw_string(font_b, Vector2(c.x + R + 20.0 - 200.0, c.y + 20.0), "POLITBÜRO · 21 MEMBERS", HORIZONTAL_ALIGNMENT_RIGHT, 200, 12, T.MUTED)
	var total := float(_zk.size() + _pb.size())
	var shown := reveal * (total + 1.0)
	# ---- Central Committee seats ----
	for s in _zk:
		var vis: bool = float(s["i"]) < shown * float(_zk.size()) / total
		var rr: float = s["r"] * (1.12 if _hover == "zk:" + s["f"] else 1.0)
		if not vis: draw_circle(s["pos"], rr, Color(T.PAPER_LINE, 0.35))
		else: _seat(s["pos"], rr, color(s["f"]), votes.is_empty() or s["yes"])
	# ---- Politbüro seats ----
	for s in _pb:
		var id: String = s["id"]
		var col: Color = color(s["f"])
		var ms: Dictionary = pol.st()["members"][id]
		var vis: bool = float(s["i"]) < shown * float(_pb.size()) / total + 0.5
		var rr: float = s["r"] * (1.1 if _hover == id else 1.0)
		var yes: bool = votes.is_empty() or bool(votes.get(id, false))
		if id == selected:
			draw_circle(s["pos"], rr + 7.0, Color(1.0, 0.8, 0.35, 0.3))
			draw_arc(s["pos"], rr + 3.5, 0, TAU, 40, Color("#e3a13a"), 2.5, true)
		if not vis:
			draw_circle(s["pos"], rr, Color(T.PAPER_LINE, 0.4))
			continue
		_seat(s["pos"], rr, col, yes)
		var fs := int(rr * 0.78)
		draw_string(font_b, s["pos"] + Vector2(-rr, fs * 0.36), pol.initials(id), HORIZONTAL_ALIGNMENT_CENTER, rr * 2.0, fs, T.CREAM if yes else col.darkened(0.1))
		# markers: won over (gold), Stasi file (black tag), enemy (red cross)
		if not votes.is_empty() and _won(id):
			var tr: Vector2 = s["pos"] + Vector2(rr * 0.72, -rr * 0.72)
			draw_circle(tr, rr * 0.32, Color("#7a4f0e")); draw_circle(tr, rr * 0.25, Color("#f2c56b"))
		if ms["file"]:
			var br: Vector2 = s["pos"] + Vector2(rr * 0.42, rr * 0.42)
			draw_rect(Rect2(br - Vector2(1, 1), Vector2(rr * 0.6, rr * 0.46)), T.CREAM)
			draw_rect(Rect2(br, Vector2(rr * 0.6 - 2.0, rr * 0.46 - 2.0)), Color("#2b241c"))
		# the rival (dagger badge) and his known conspirators (red dot), top left
		if id == pol.rival.rival_id():
			draw_arc(s["pos"], rr + 3.0, 0, TAU, 40, Color("#2b241c"), 3.5, true)
			draw_arc(s["pos"], rr + 3.0, 0, TAU, 40, T.BAD, 2.0, true)
			var tl: Vector2 = s["pos"] + Vector2(-rr * 0.78, -rr * 0.78)
			draw_circle(tl, rr * 0.46, Color("#2b241c")); draw_circle(tl, rr * 0.39, T.BAD)
			draw_line(tl + Vector2(0, -rr * 0.27), tl + Vector2(0, rr * 0.2), T.CREAM, 2.0)
			draw_line(tl + Vector2(-rr * 0.14, rr * 0.08), tl + Vector2(rr * 0.14, rr * 0.08), T.CREAM, 2.0)
		elif pol.rival.is_known(id):
			var tl: Vector2 = s["pos"] + Vector2(-rr * 0.72, -rr * 0.72)
			draw_circle(tl, rr * 0.3, Color("#2b241c")); draw_circle(tl, rr * 0.23, T.BAD)
		if ms["enemy"]:
			var d := rr * 0.55
			draw_line(s["pos"] + Vector2(-d, -d), s["pos"] + Vector2(d, d), Color(T.BAD, 0.9), 3.0)
			draw_line(s["pos"] + Vector2(-d, d), s["pos"] + Vector2(d, -d), Color(T.BAD, 0.9), 3.0)
	# ---- podium: you + tally ----
	var yr: float = _you["r"]
	draw_circle(_you["pos"] + Vector2(0, 2.5), yr, Color(0, 0, 0, 0.3))
	draw_circle(_you["pos"], yr, Color("#b8801f"))
	draw_circle(_you["pos"] - Vector2(0, yr * 0.08), yr * 0.9, Color("#e8ad3e"))
	draw_arc(_you["pos"], yr * 0.78, 0, TAU, 48, Color("#9c6a14"), 1.2, true)
	if selected == "HONECKER": draw_arc(_you["pos"], yr + 3.5, 0, TAU, 48, Color("#f2c56b"), 2.5, true)
	_star(_you["pos"] + Vector2(0, -1), yr * 0.55, Color("#b3261e"))
	if show_tally:
		var big := int(0.095 * R)
		var ty := c.y - 0.15 * R
		if votes.is_empty():
			draw_string(font_h, Vector2(c.x - 0.25 * R, ty), "SED", HORIZONTAL_ALIGNMENT_CENTER, 0.5 * R, big, T.CREAM)
		else:
			var y := 0
			for id in votes: if votes[id]: y += 1
			var n := votes.size()
			draw_string(font_h, Vector2(c.x - 0.3 * R, ty), "%d : %d" % [y, n - y], HORIZONTAL_ALIGNMENT_CENTER, 0.6 * R, big, T.CREAM)
			var pass_txt := "MAJORITY" if y * 2 > n else "NEEDS %d" % (n / 2 + 1)
			if y == n: pass_txt = "UNANIMOUS"
			draw_string(font_b, Vector2(c.x - 0.3 * R, ty - big + 2), pass_txt, HORIZONTAL_ALIGNMENT_CENTER, 0.6 * R, 11 if not compact else 9,
				Color("#f2c56b") if y * 2 > n else Color("#f3b1a8"))


## One seat: shaded disc (for / strength) or a paper disc with a coloured ring (against).
func _seat(p: Vector2, r: float, col: Color, filled: bool) -> void:
	if filled:
		draw_circle(p + Vector2(0, 1.5), r, col.darkened(0.45))
		draw_circle(p, r, col)
		draw_circle(p - Vector2(0, r * 0.14), r * 0.76, col.lightened(0.1))
		draw_circle(p + Vector2(-r * 0.3, -r * 0.36), r * 0.26, Color(1, 1, 1, 0.3))
	else:
		draw_circle(p + Vector2(0, 1.2), r, Color(0, 0, 0, 0.12))
		draw_circle(p, r, Color("#fbf4e6"))
		draw_circle(p, r * 0.6, Color(col, 0.14))
		draw_arc(p, r - maxf(0.8, r * 0.09), 0, TAU, 28, col, maxf(1.6, r * 0.18), true)


func _won(id: String) -> bool:
	for b in pol.active_bills():
		if b["won"].has(id): return true
	return false


func _half_disc(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array([c])
	for i in 65:
		var a := PI + PI * i / 64.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, col)


func _star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + PI * i / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.42))
	draw_colored_polygon(pts, col)


func _hit(pos: Vector2) -> String:
	if _you.has("pos") and pos.distance_to(_you["pos"]) <= _you["r"]: return "HONECKER"
	for s in _pb:
		if pos.distance_to(s["pos"]) <= s["r"] + 2.0: return s["id"]
	for s in _zk:
		if pos.distance_to(s["pos"]) <= s["r"] + 1.5: return "zk:" + s["f"]
	return ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := _hit(event.position)
		if h != _hover:
			_hover = h; queue_redraw()
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != "" and not h.begins_with("zk:") else Control.CURSOR_ARROW
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var h := _hit(event.position)
		if h != "" and not h.begins_with("zk:"):
			seat_clicked.emit(h); accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover != "":
		_hover = ""; queue_redraw()


func _get_tooltip(at: Vector2) -> String:
	var h := _hit(at)
	if h == "": return ""
	if h.begins_with("zk:"):
		var f := h.substr(3)
		var n: int = int(pol.st()["zk"].get(f, 0))
		var t := "Central Committee – %s\n%d of %d seats" % [pol.faction_name(f), n, pol.zk_total()]
		if not votes.is_empty(): t += "\n%d would vote for the bill" % int(zk_yes.get(f, n))
		return t
	if h == "HONECKER": return "You – General Secretary of the SED"
	var ms: Dictionary = pol.st()["members"][h]
	var t2 := "%s\n%s · loyalty %.0f" % [pol.member_name(h), pol.faction_name(pol.member_def(h)["faction"]), float(ms["loyalty"])]
	if not votes.is_empty(): t2 += "\nVotes %s" % ("FOR" if votes.get(h, false) else "AGAINST")
	if ms["file"]: t2 += "\nStasi file available"
	if ms["enemy"]: t2 += "\nYour enemy"
	if h == pol.rival.rival_id(): t2 += "\nYour rival – %s" % pol.rival.arch()["name"]
	elif pol.rival.is_known(h): t2 += "\nConspires with %s" % pol.rival.st()["name"]
	return t2 + "\n(click to open)"
