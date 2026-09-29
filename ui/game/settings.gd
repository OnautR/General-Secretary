extends RefCounted
## Persistent player settings (user://settings.cfg) and how they are applied.

const PATH := "user://settings.cfg"
const DEFAULTS := {
	"ui_scale": 1.0, "show_notifications": true, "map_labels": true,
	"fullscreen": false, "vsync": true,
	"master_volume": 0.8, "music_volume": 0.7, "effects_volume": 0.8,
	"pause_on_events": true, "autosave": true, "resume_speed": 1,
}

static var values := {}


static func load_all() -> void:
	values = DEFAULTS.duplicate()
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		for k in DEFAULTS:
			values[k] = cf.get_value("settings", k, DEFAULTS[k])


static func save_all() -> void:
	var cf := ConfigFile.new()
	for k in values: cf.set_value("settings", k, values[k])
	cf.save(PATH)


static func get_value(k: String):
	if values.is_empty(): load_all()
	return values.get(k, DEFAULTS.get(k))


static func set_value(k: String, v) -> void:
	if values.is_empty(): load_all()
	values[k] = v
	save_all()


## Applies display/audio/UI settings. `hud` and `map_view` may be null.
static func apply(tree: SceneTree, hud = null, map_view = null) -> void:
	if values.is_empty(): load_all()
	tree.root.content_scale_factor = float(values["ui_scale"])
	if not Engine.is_editor_hint() and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if values["fullscreen"] else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values["vsync"] else DisplayServer.VSYNC_DISABLED)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(values["master_volume"]), 0.0001)))
	if hud != null: hud.set_notifications_visible(bool(values["show_notifications"]))
	if map_view != null:
		map_view.show_labels = bool(values["map_labels"])
		map_view.overlay.queue_redraw()
