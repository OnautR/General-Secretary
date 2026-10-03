extends Control
## The stages of a bill as a row of stations: done (gold ✓), current (gold ring), failed (red ✕), ahead (paper).

const T := preload("res://ui/game/game_theme.gd")
const STAGES := ["Draft", "Consultation", "Politbüro", "Central\nCommittee", "Volkskammer", "In force"]

var current := 1           # index of the stage under way (6 = all done)
var failed := -1           # index of the stage where the bill failed


func _init() -> void:
	custom_minimum_size = Vector2(0, 66)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## From a bill of core/politics.gd.
func set_bill(b: Dictionary) -> void:
	failed = -1
	match str(b.get("stage", "")):
		"consultation": current = 1
		"zk": current = 3
		"volkskammer": current = 4
		"passed": current = 5
		"enacted": current = 6
		"withdrawn": failed = 1; current = 1
		"rejected":
			var fs: String = str(b.get("result", {}).get("failed_stage", "zk" if b.get("result", {}).has("zk_yes") else "politburo"))
			failed = {"politburo": 2, "zk": 3, "volkskammer": 4}.get(fs, 2)
			current = failed
	queue_redraw()


func _draw() -> void:
	var n := STAGES.size()
	var r := 11.0
	var pad := 44.0
	var y := 16.0
	var step := (size.x - 2.0 * pad) / float(n - 1)
	var font: Font = T.font("bold")
	for i in n - 1:
		var x0 := pad + i * step; var x1 := x0 + step
		var done := i < current and (failed < 0 or i < failed)
		draw_line(Vector2(x0 + r, y), Vector2(x1 - r, y), T.GOLD if done else T.PAPER_LINE, 3.0 if done else 2.0)
	for i in n:
		var c := Vector2(pad + i * step, y)
		if i == failed:
			draw_circle(c, r, T.BAD)
			var d := r * 0.45
			draw_line(c + Vector2(-d, -d), c + Vector2(d, d), T.CREAM, 2.5); draw_line(c + Vector2(-d, d), c + Vector2(d, -d), T.CREAM, 2.5)
		elif i < current:
			draw_circle(c, r, T.GOLD)
			draw_polyline(PackedVector2Array([c + Vector2(-5, 0), c + Vector2(-1, 4), c + Vector2(6, -4)]), T.INK, 2.5, true)
		elif i == current:
			draw_circle(c, r + 4.0, Color(1.0, 0.8, 0.35, 0.3))
			draw_circle(c, r, T.GOLD_FILL)
			draw_arc(c, r, 0, TAU, 32, T.GOLD, 2.5, true)
		else:
			draw_circle(c, r, T.PAPER_DARK)
			draw_arc(c, r, 0, TAU, 32, T.PAPER_LINE, 1.5, true)
		var col: Color = T.BAD if i == failed else (T.INK if i <= current else T.FADED)
		var lines: PackedStringArray = STAGES[i].split("\n")
		for j in lines.size():
			draw_string(font, Vector2(c.x - 60, y + r + 16 + j * 14), lines[j], HORIZONTAL_ALIGNMENT_CENTER, 120, 12, col)
