extends Node
## Game time. Runs in days; when a year is complete the backend simulates it
## (game.advance_year()). Pause + three speeds. The day of the year is kept in
## game.state["clock_day"] so it is saved with the game.
##
## Speed = seconds per game day. Year length ≈ 365 × value.

signal day_passed(date: Dictionary)
signal speed_changed(speed: int)      # 0 = paused

const SECONDS_PER_DAY := [0.0, 0.10, 0.05, 0.02]   # index = speed; 1: ~36 s/year, 2: ~18 s, 3: ~7 s
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const MONTH_DAYS := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

var game
var speed := 0
var last_speed := 1
var acc := 0.0


func setup(g) -> void:
	game = g
	if not game.state.has("clock_day"):
		game.state["clock_day"] = 0


func day_of_year() -> int:
	return int(game.state.get("clock_day", 0))


## Current date: the year being played is the one after the last simulated year.
func date() -> Dictionary:
	var d := day_of_year()
	var m := 0
	while m < 11 and d >= MONTH_DAYS[m]:
		d -= MONTH_DAYS[m]; m += 1
	return {"day": d + 1, "month": m + 1, "year": game.year() + 1, "progress": day_of_year() / 365.0}


func date_text() -> String:
	var d := date()
	return "%d %s %d" % [d["day"], MONTHS[d["month"] - 1], d["year"]]


func set_speed(s: int) -> void:
	speed = clampi(s, 0, 3)
	if speed > 0: last_speed = speed
	speed_changed.emit(speed)


func toggle_pause() -> void:
	set_speed(0 if speed > 0 else last_speed)


func _process(delta: float) -> void:
	if speed == 0 or game == null or game.year() >= game.LAST_YEAR:
		return
	acc += delta
	var step: float = SECONDS_PER_DAY[speed]
	while acc >= step:
		acc -= step
		_advance_day()


func _advance_day() -> void:
	if not game.state.has("clock_day"):
		game.state["clock_day"] = 0
	game.state["clock_day"] = day_of_year() + 1
	if day_of_year() >= 365:
		game.state["clock_day"] = 0
		game.advance_year()          # backend simulates the finished year
		if game.year() >= game.LAST_YEAR:
			set_speed(0)
	day_passed.emit(date())
