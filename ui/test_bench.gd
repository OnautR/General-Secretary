extends Control
## Test bench: tabs for every backend feature. Only talks to core/game.gd.

const Game := preload("res://core/game.gd")
const Runner := preload("res://core/scenario_runner.gd")
const U := preload("res://ui/ui_util.gd")
const PANELS := [
	["Economy", preload("res://ui/panels/economy_panel.gd")],
	["Policies", preload("res://ui/panels/policies_panel.gd")],
	["Industry", preload("res://ui/panels/industry_panel.gd")],
	["Resources", preload("res://ui/panels/resources_panel.gd")],
	["Trade", preload("res://ui/panels/trade_panel.gd")],
	["Map", preload("res://ui/panels/map_panel.gd")],
	["Laws", preload("res://ui/panels/laws_panel.gd")],
]

var game
var panels := {}
var year_label: Label
var status_label: Label
var scenario_pick: OptionButton
var log_label: RichTextLabel
var tabs: TabContainer


func _ready() -> void:
	game = Game.new()
	theme = _light_theme()
	var bg := ColorRect.new(); bg.color = Color.WHITE; bg.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(bg)
	var root := VBoxContainer.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(root)
	var top := HBoxContainer.new(); root.add_child(top)
	year_label = U.label("", 22); top.add_child(year_label)
	status_label = U.label("", 22); top.add_child(status_label)
	top.add_child(U.button("Advance year", advance))
	top.add_child(U.button("New game", func(): game.new_game(); log_label.clear()))
	scenario_pick = OptionButton.new()
	for n in game.reg.scenarios: scenario_pick.add_item(n)
	top.add_child(scenario_pick)
	top.add_child(U.button("Run scenario (keeps structural decisions)", run_scenario))
	top.add_child(U.button("Save", func(): FileAccess.open("user://save.json", FileAccess.WRITE).store_string(game.save_game())))
	top.add_child(U.button("Load", _load))
	tabs = TabContainer.new(); tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL; root.add_child(tabs)
	for p in PANELS:
		var panel = p[1].new(); panel.name = p[0]
		tabs.add_child(U.scroll(panel) if p[0] in ["Policies", "Industry"] else panel)
		tabs.set_tab_title(tabs.get_tab_count() - 1, p[0])
		panel.setup(game); panels[p[0]] = panel
	log_label = RichTextLabel.new(); log_label.bbcode_enabled = true; log_label.custom_minimum_size.y = 120
	log_label.add_theme_color_override("default_color", Color.BLACK); root.add_child(log_label)
	game.state_changed.connect(refresh)
	game.event_raised.connect(func(e): log_label.append_text("[color=#%s]      %d: %s[/color]\n" % [U.GOOD if e["type"] == "project_done" else U.BAD, e["year"], e["text"]]))
	game.year_advanced.connect(func(s): log_label.append_text("%d  NI %.1f  growth %.2f%%  satisfaction %.1f  debt ratio %.2f  → %s\n" % [s["year"], s["NI"], s["g"] * 100.0, s["Z"], s["DQ"], s["status"]]))
	refresh()


func advance() -> void:
	game.advance_year()


func run_scenario() -> void:
	var keep: Dictionary = game.state["modules"]["level"].duplicate()
	game.new_game(); log_label.clear()
	for k in keep: game.execute({"type": "set_module_level", "key": k, "level": keep[k]})
	Runner.run(game, scenario_pick.get_item_text(scenario_pick.selected))


func _load() -> void:
	if FileAccess.file_exists("user://save.json"):
		game.load_game(FileAccess.get_file_as_string("user://save.json"))


func refresh() -> void:
	year_label.text = "Year %d   " % game.year()
	var s: String = game.macro()["status"]
	status_label.text = s + "   "
	U.set_color(status_label, {"OK": Color(0, 0.55, 0), "Warning": Color(0.8, 0.5, 0)}.get(s, Color(0.8, 0, 0)))
	for k in panels:
		panels[k].refresh()


func _light_theme() -> Theme:
	var th := Theme.new()
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color.WHITE; panel.border_color = Color(0.8, 0.8, 0.8)
	panel.set_border_width_all(1); panel.set_content_margin_all(8)
	th.set_stylebox("panel", "TabContainer", panel)
	th.set_color("font_color", "Label", Color.BLACK)
	return th
