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
	popup.all_closed.connect(func(): if resume_speed > 0: clock.set_speed(resume_speed))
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
func _on_day(date: Dictionary) -> void:
	pol.on_day()                         # Politbüro sessions, Central Committee plena, Volkskammer readings
	_politburo_news()
	var law_events: Array = pol.take_bill_events()
	if not law_events.is_empty():
		_pause_for_popup()
		for e in law_events: popup.push(e, clock.date_text())
	var d: int = clock.day_of_year()
	if d % 7 == 0:
		game.sample_week(d / 365.0)      # d = 0 is the settled year-end
		_check_events()


## Session results, pledges, congresses … as notification cards (click opens the Politbüro).
func _politburo_news() -> void:
	for n in pol.take_news():
		$HUD/Root.notify(n[0], n[1], n[2], func(): $HUD/Root.open("politburo", "demands" if n[0].begins_with("Pledge") or n[0].contains("demand") else "chamber"))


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
	var what := ""
	if pol.is_core(b["key"]):
		var o: Dictionary = pol.core_option(b["key"], int(b["level"]))
		what = "[b]%s[/b]\n%s\n\nIt takes full effect over %d year%s." % [o["name"], o["text"], int(o["years"]), "" if int(o["years"]) == 1 else "s"]
	else:
		what = "[b]%s → %s[/b]" % [pol.topic_name(b["key"], b["is_module"]), pol.level_name(b["key"], b["is_module"], int(b["level"]))]
	popup.push({"id": "law_" + str(b["key"]).to_lower(), "title": "Law proclaimed", "icon": "laws", "ceremony": true,
		"text": "[center][i]Gesetzblatt der Deutschen Demokratischen Republik – 1 January %d[/i][/center]\n\n%s\n\n[color=#6b5b45]%s[/color]" % [game.year() + 1, what, votes],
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
	$HUD/Root.notify("Year %d settled" % snap.get("year", game.year()), "NI %.1f bn, growth %+.1f %%, plan %.0f %%" % [snap["NI"], snap["g"] * 100.0, float(snap.get("PE", 1.0)) * 100.0],
		"good" if float(snap.get("PE", 1.0)) >= 1.0 else "bad", func(): $HUD/Root.open("economy", "income"))
	$HUD/Root.refresh()
