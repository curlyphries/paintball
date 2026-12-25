class_name HudWatchPill
extends PanelContainer
## A small label for somebody who is not playing: that they are watching, and how to leave.

const ACTION := &"pause"

var _glyphs: InputGlyphs
var _row: HBoxContainer


func setup(_ctx: MatchContext) -> void:
	add_theme_stylebox_override(&"panel", HudStyle.backing(0.72, 14, 6))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 2)
	add_child(lines)
	lines.add_child(HudStyle.label("Watching the match", 18))
	_row = HBoxContainer.new()
	_row.add_theme_constant_override(&"separation", 6)
	lines.add_child(_row)
	_glyphs = InputGlyphs.new()
	_glyphs.name = "Glyphs"
	add_child(_glyphs)
	_glyphs.device_changed.connect(_on_device_changed)
	_refresh()


func _refresh() -> void:
	for old: Node in _row.get_children():
		_row.remove_child(old)
		old.queue_free()
	var button: String = _glyphs.text_for(ACTION)
	_row.visible = button != InputNames.NONE
	_row.add_child(HudStyle.key_cap(button, 15))
	_row.add_child(HudStyle.label("then Leave match to stop watching", 15, HudStyle.DIM))
	HudStyle.ignore_mouse(_row)


func _on_device_changed(_kind: InputGlyphs.Device) -> void:
	_refresh()
