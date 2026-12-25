class_name HudKeyHints
extends PanelContainer
## A small reminder of the two buttons the HUD itself answers to: the scoreboard and the
## pause menu. It names them for whichever device the player touched last.

const SCOREBOARD_WORD := "Scoreboard"
## An online match cannot be paused, so there the same button is called what it opens.
const PAUSE_WORD := "Pause"
const ONLINE_PAUSE_WORD := "Menu"
const FONT_SIZE := 15
## Controls can be remapped while the match is open, so the names are re-read now and then.
const RECHECK_SECONDS := 2.0

var _ctx: MatchContext
var _glyphs: InputGlyphs
var _row: HBoxContainer
var _shown: String = ""
var _since_check: float = 0.0


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	add_theme_stylebox_override(&"panel", HudStyle.backing(0.6, 8, 3))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row = HBoxContainer.new()
	_row.add_theme_constant_override(&"separation", 8)
	add_child(_row)
	_glyphs = InputGlyphs.new()
	_glyphs.name = "Glyphs"
	add_child(_glyphs)
	_glyphs.device_changed.connect(_on_device_changed)
	_refresh()


func _process(delta: float) -> void:
	_since_check += delta
	if _since_check >= RECHECK_SECONDS:
		_since_check = 0.0
		_refresh()


func _refresh() -> void:
	var pause_word: String = ONLINE_PAUSE_WORD if _ctx.options.networked else PAUSE_WORD
	var hints: Dictionary[StringName, String] = {
		&"scoreboard": SCOREBOARD_WORD, &"pause": pause_word
	}
	var parts: PackedStringArray = []
	for action: StringName in hints:
		var button: String = _glyphs.text_for(action)
		if button != InputNames.NONE:
			parts.append("%s|%s" % [button, hints[action]])
	var wanted: String = "\n".join(parts)
	if wanted == _shown:
		return
	_shown = wanted
	for old: Node in _row.get_children():
		_row.remove_child(old)
		old.queue_free()
	for part: String in parts:
		var pieces: PackedStringArray = part.split("|")
		_row.add_child(HudStyle.key_cap(pieces[0], FONT_SIZE))
		_row.add_child(HudStyle.label(pieces[1], FONT_SIZE, HudStyle.DIM))
	visible = not parts.is_empty()


func _on_device_changed(_kind: InputGlyphs.Device) -> void:
	_refresh()
