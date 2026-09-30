extends Control
## Hover area with a rich tooltip: after the tooltip delay Godot calls `builder` and shows the
## Control it returns (charts, breakdowns …) in the paper tooltip panel. `tooltip_text` stays the
## plain fallback and must not be empty, otherwise Godot shows no tooltip at all.

var builder: Callable


func _make_custom_tooltip(_for_text: String) -> Object:
	if builder.is_valid(): return builder.call()
	return null
