extends Node
## Player-facing game scene: creates the backend, the game clock and wires map + HUD.
## Time runs in days (Clock); the economy is simulated at the end of each year.
##   World/MapView  – the map (world space)
##   World/Camera   – pan & zoom
##   HUD/Root       – all UI above the map (CanvasLayer)

const Game := preload("res://core/game.gd")
const Politics := preload("res://core/politics.gd")
const GameClock := preload("res://ui/game/game_clock.gd")
const Events := preload("res://core/events.gd")
const EventPopup := preload("res://ui/game/event_popup.gd")
const Settings := preload("res://ui/game/settings.gd")

var game
var pol
var clock
var events
var popup
var resume_speed := 0


const SEA := Color("#c8d6e0")   # background = sea colour of the natural Europe map


func _ready() -> void:
	RenderingServer.set_default_clear_color(SEA)
	game = Game.new()
	pol = Politics.new(game)
	var map_view = $World/MapView
	map_view.setup(game)
	$World/Camera.setup(map_view)
	clock = GameClock.new(); clock.name = "Clock"; add_child(clock)
	clock.setup(game)
	$HUD/Root.setup(game, pol, map_view, clock)
	game.year_advanced.connect(_on_year)
	events = Events.new(game)
	popup = EventPopup.new(); $HUD.add_child(popup); popup.setup()
	popup.chosen.connect(_on_choice)
	popup.all_closed.connect(func():
		if resume_speed > 0: clock.set_speed(resume_speed))
	clock.day_passed.connect(_on_day)
	if game.weekly().is_empty():
		game.sample_week(0.0)            # starting point of all charts
	$HUD/Root.app = self
	Settings.load_all()
	apply_settings()
	_check_events()


func apply_settings() -> void:
	Settings.apply(get_tree(), $HUD/Root, $World/MapView)


# ---------------- saving & loading ----------------
func _slot_path(slot: int) -> String:
	return "user://save_autosave.json" if slot == 0 else "user://save_slot_%d.json" % slot


func save_slot(slot: int) -> void:
	var data := {"meta": {"date": clock.date_text(), "status": game.macro()["status"],
		"saved_at": Time.get_datetime_string_from_system(false, true)}, "state": game.save_game()}
	FileAccess.open(_slot_path(slot), FileAccess.WRITE).store_string(JSON.stringify(data))


func slot_info(slot: int) -> Dictionary:
	if not FileAccess.file_exists(_slot_path(slot)): return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(_slot_path(slot)))
	return d["meta"] if d is Dictionary and d.has("meta") else {}


func load_slot(slot: int) -> bool:
	if not FileAccess.file_exists(_slot_path(slot)): return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(_slot_path(slot)))
	if not (d is Dictionary and d.has("state")): return false
	game.load_game(d["state"])
	pol.ensure_state()
	$World/MapView.refresh()
	$HUD/Root.notify("Game loaded", d["meta"]["date"], "good")
	$HUD/Root.refresh()
	return true


func new_game() -> void:
	game.new_game()
	pol.ensure_state()
	game.sample_week(0.0)
	$World/MapView.refresh()
	$HUD/Root.notify("New game", "Started in January 1971", "good")
	$HUD/Root.refresh()


## Every 7 days: weekly estimate for statistics and charts, then events.
func _on_day(_date: Dictionary) -> void:
	pol.on_day()                         # Politbüro sessions, Central Committee plena, Volkskammer readings
	_politburo_news()
	var law_events: Array = pol.take_bill_events()
	if not law_events.is_empty():
		_pause_for_popup()
		for e in law_events: popup.push(e, clock.date_text())
	var d: int = clock.day_of_year()
	game.race_day(d)
	_race_news()
	game.plan_day(d)
	_plan_news()
	if d % 7 == 0:
		game.sample_week(d / 365.0)      # d = 0 is the settled year-end
		_check_events()


## Five-year plan: the draft adopted without promises, or a plan judged (popup with every promise).
func _plan_news() -> void:
	for n in game.plan_news():
		var pv: Dictionary = game.plan_view()
		var p: Dictionary = pv["plans"].filter(func(x): return x["id"] == n["plan"])[0]
		if n["type"] == "default":
			$HUD/Root.notify(p["congress"], "The Planning Commission's draft was adopted – no public promises", "info", func(): $HUD/Root.open("economy", "plan"))
			continue
		var lines := []
		var kept := 0
		for r in p["rows"]:
			var res: Dictionary = r["result"]
			if res["met"]: kept += 1
			lines.append("[color=#%s][b]%s[/b][/color] %s – %s of %s" % ["2e7d32" if res["met"] else "c62828", "Kept" if res["met"] else "Broken", r["name"],
				str(res["fmt"]) % float(res["value"]), str(res["fmt"]) % float(res["target"])])
		_pause_for_popup()
		popup.push({"id": "plan_" + str(n["plan"]), "title": "%s judged" % p["name"], "icon": "plan_disc", "plan_verdict": true,
			"text": "[b]%d of %d promises kept.[/b] Backing %+.0f.\n\n%s" % [kept, p["rows"].size(), float(p["pb"]), "\n".join(lines)],
			"options": [{"text": "To the plan", "effects": {}}, {"text": "Noted", "effects": {}}]}, clock.date_text())


## A party congress year begins: proclaim the five-year plan before the congress meets.
func _plan_congress() -> void:
	var d: Dictionary = game.plan_view()["draft"]
	if d.is_empty(): return
	_pause_for_popup()
	popup.push({"id": "congress_" + str(d["id"]), "title": d["congress"], "icon": "plan_disc", "plan_verdict": true,
		"text": "In a few months the %s meets. The Planning Commission has drafted the %s. Will you promise the people more – and stake your backing on it?" % [d["congress"], d["name"]],
		"options": [{"text": "Draft the plan", "effects": {}}, {"text": "Leave it to the Planning Commission", "effects": {}}]}, clock.date_text())


## Race with the West: Summer Games results as a popup, trophies as notifications (click opens the race screen).
func _race_news() -> void:
	for n in game.race_news():
		if n["type"] == "trophy":
			var tr: Dictionary = game.reg.race["trophies"].filter(func(x): return x["id"] == n["id"])[0]
			$HUD/Root.notify("Trophy won: " + tr["name"], tr["text"], "trophy", func(): $HUD/Root.open("race", "trophies"))
		elif n["type"] == "games":
			_pause_for_popup()
			popup.push(_games_popup(n["result"]), clock.date_text())


func _games_popup(r: Dictionary) -> Dictionary:
	var rank: int = int(r["gold_rank"])
	var stamp := "Our team stayed at home"
	if r["attended"]:
		stamp = ["", "TOP OF THE WORLD!", "SECOND IN THE WORLD!", "THIRD IN THE WORLD!"][rank] if rank >= 1 and rank <= 3 else "%dth in the medal table" % rank
	var rows := []
	for id in r["table"]:
		var t: Array = r["table"][id]
		if int(t[0]) + int(t[1]) + int(t[2]) > 0: rows.append([id, t])
	rows.sort_custom(func(a, b): return int(a[1][0]) * 10000 + int(a[1][1]) * 100 + int(a[1][2]) > int(b[1][0]) * 10000 + int(b[1][1]) * 100 + int(b[1][2]))
	var out := []
	for i in mini(5, rows.size()):
		var co: Dictionary = game.reg.race["countries"].filter(func(x): return x["id"] == rows[i][0])[0]
		out.append([co["short"], co["flag"], rows[i][1], rows[i][0] == "GDR"])
	var note: String = r["boycott_text"]
	if r["scandal"]: note += ("\n" if note != "" else "") + "[color=#b3261e][b]A doping test exposes one of our champions – the Western press has its story.[/b][/color]"
	return {"id": "games_%d" % int(r["year"]), "title": "Olympic Games %s %d" % [r["city"], int(r["year"])], "olympics": true,
		"stamp": stamp, "rank": rank if r["attended"] else 0, "gdr": r["gdr"], "rows": out, "note": note, "text": "",
		"options": [{"text": "To the medal tables", "effects": {}}, {"text": "Celebrate", "effects": {}}], "race_games": true}


## Session results, pledges, congresses … as notification cards (click opens the Politbüro).
func _politburo_news() -> void:
	for n in pol.take_news():
		var page: String = n[3] if n.size() > 3 else ("demands" if n[0].begins_with("Pledge") or n[0].contains("demand") else "chamber")
		$HUD/Root.notify(n[0], n[1], n[2], func(): $HUD/Root.open("politburo", page))


func _check_events() -> void:
	var due: Array = events.check(clock.date())
	if due.is_empty(): return
	_pause_for_popup()
	for e in due:
		popup.push(e, clock.date_text())


func _pause_for_popup() -> void:
	if not popup.visible and Settings.get_value("pause_on_events"):
		resume_speed = clock.speed
		clock.set_speed(0)


## Event popup choice: law events go through the Politbüro (momentum, chance), ceremonies need nothing.
func _on_choice(e: Dictionary, i: int) -> void:
	if e.has("ceremony"): return
	if e.has("plan_verdict"):
		if i == 0: $HUD/Root.open("economy", "plan")
		return
	if e.has("race_games"):
		if i == 0: $HUD/Root.open("race", "olympics")
		return
	if e.has("rival"):
		pol.rival.resolve(e, i, events)
		_politburo_news()
		$HUD/Root.refresh()
		return
	if e.has("bill_id"):
		pol.resolve_bill_event(e, i, events)
		_politburo_news()
		$HUD/Root.refresh()
		return
	events.choose(e, i)


## 1 January: a passed bill becomes law – a proclamation in the Gesetzblatt.
func _proclaim(b: Dictionary) -> void:
	var r: Dictionary = b["result"]
	var votes := "Politbüro %s · Central Committee %s · Volkskammer unanimous" % [
		"unanimous" if r.get("unanimous", false) else "%d : %d" % [int(r.get("pb_yes", 0)), int(r.get("pb_total", 0)) - int(r.get("pb_yes", 0))],
		"by acclamation" if int(r.get("zk_yes", 0)) == int(r.get("zk_total", -1)) else "%d / %d" % [int(r.get("zk_yes", 0)), int(r.get("zk_total", 0))]]
	var title := ""; var text := ""; var note := ""
	if pol.is_core(b["key"]):
		var o: Dictionary = pol.core_option(b["key"], int(b["level"]))
		title = o["name"]; text = o["text"]
		note = "%s. It takes full effect over %d year%s." % [pol.topic_name(b["key"], false), int(o["years"]), "" if int(o["years"]) == 1 else "s"]
	else:
		var d: Dictionary = game.reg.module(b["key"]) if b["is_module"] else game.reg.policy(b["key"])
		title = "%s – %s" % [pol.topic_name(b["key"], b["is_module"]).get_slice(" (", 0), pol.level_name(b["key"], b["is_module"], int(b["level"]))]
		text = d["description"]
	popup.push({"id": "law_" + str(b["key"]).to_lower(), "title": "Law proclaimed", "icon": "laws", "ceremony": true,
		"date": "Berlin, 1 January %d · Part I" % (game.year() + 1), "law_title": title, "law_text": text, "law_note": note, "votes": votes, "text": "",
		"options": [{"text": "Proclaim it", "effects": {}}]}, clock.date_text())


func _on_year(snap: Dictionary) -> void:
	if Settings.get_value("autosave"):
		call_deferred("save_slot", 0)
	for b in pol.new_year():
		$HUD/Root.notify("Law in force", pol.bill_name(b), "good", func(): $HUD/Root.open("politburo", "laws"))
	var proclaimed: Array = pol.take_ceremonies()
	if not proclaimed.is_empty():
		_pause_for_popup()
		for b in proclaimed: _proclaim(b)
	_politburo_news()
	_race_news()
	_plan_news()
	_plan_congress()
	$HUD/Root.notify("Year %d settled" % snap.get("year", game.year()), "NI %.1f bn, growth %+.1f %%, plan %.0f %%" % [snap["NI"], snap["g"] * 100.0, float(snap.get("PE", 1.0)) * 100.0],
		"good" if float(snap.get("PE", 1.0)) >= 1.0 else "bad", func(): $HUD/Root.open("economy", "income"))
	$HUD/Root.refresh()
