extends "res://ui/game/screens/screen_base.gd"
## Temporary screen that hosts a test-bench panel (economy, industry, resources, trade)
## inside the game frame until it gets its own designed screen.

var panel_script: Script
var panel


func build() -> void:
	panel = panel_script.new()
	panel.setup(game)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func refresh() -> void:
	if panel.get_parent() == null:
		content.add_child(panel)
	panel.refresh()
