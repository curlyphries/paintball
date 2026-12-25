class_name HudControlsList
extends GridContainer
## The match controls for the device in hand: each button's name beside what it does.

const ACTIONS: Array[StringName] = [
	&"move", &"look", &"shoot", &"aim", &"reload", &"switch", &"sprint", &"crouch", &"jump"
]
const WORDS: Array[String] = [
	"Move", "Look", "Shoot", "Aim", "Reload", "Switch marker", "Sprint", "Crouch / slide", "Jump"
]
## The tall card has a line to spare, so there the slide gets one of its own.
const SLIDE: StringName = &"slide"
const CROUCH: StringName = &"crouch"
const CROUCH_WORD := "Crouch"
const SLIDE_WORD := "Slide (running)"
const FONT_SIZE := 15
## Controls can be remapped while the match is open, so the names are re-read now and then.
const RECHECK_SECONDS := 2.0

var _glyphs: InputGlyphs
var _actions: Array[StringName] = []
var _words: Array[String] = []
var _shown: String = ""
var _since_check: float = 0.0


## per_row is how many controls sit side by side: 3 for a wide strip, 1 for a tall card.
func setup(per_row: int) -> void:
	columns = per_row * 2
	_actions = ACTIONS.duplicate()
	_words = WORDS.duplicate()
	if per_row == 1:
		var crouch_line: int = _actions.find(CROUCH)
		_words[crouch_line] = CROUCH_WORD
		_actions.insert(crouch_line + 1, SLIDE)
		_words.insert(crouch_line + 1, SLIDE_WORD)
	add_theme_constant_override(&"h_separation", 8)
	add_theme_constant_override(&"v_separation", 4)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_glyphs = InputGlyphs.new()
	_glyphs.name = "Glyphs"
	add_child(_glyphs, false, Node.INTERNAL_MODE_BACK)
	_glyphs.device_changed.connect(_on_device_changed)
	_refresh()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		# Settings may be open over it, so read the names again as soon as this is back.
		_since_check = RECHECK_SECONDS
		return
	_since_check += delta
	if _since_check >= RECHECK_SECONDS:
		_since_check = 0.0
		_refresh()


func _refresh() -> void:
	var buttons: PackedStringArray = []
	for action: StringName in _actions:
		buttons.append(_button_for(action))
	var wanted: String = "|".join(buttons)
	if wanted == _shown:
		return
	_shown = wanted
	for old: Node in get_children():
		remove_child(old)
		old.queue_free()
	for index: int in _actions.size():
		var cap: PanelContainer = HudStyle.key_cap(buttons[index], FONT_SIZE)
		cap.size_flags_horizontal = Control.SIZE_SHRINK_END
		add_child(cap)
		var words: Label = HudStyle.label(_words[index], FONT_SIZE, HudStyle.DIM)
		words.custom_minimum_size = Vector2(104.0, 0.0)
		add_child(words)


## Most are one button. Crouch has a second key, a slide is sprint and crouch together, and
## switching is one job with two buttons: the first two number keys, or a controller's bumpers.
func _button_for(action: StringName) -> String:
	if action == CROUCH:
		return _glyphs.text_with_spare(CROUCH, " / ")
	if action == SLIDE:
		return "%s + %s" % [_glyphs.text_for(&"sprint"), _glyphs.text_for(CROUCH)]
	if action != &"switch":
		return _glyphs.text_for(action)
	if _glyphs.is_gamepad():
		return "%s / %s" % [_glyphs.text_for(&"prev_weapon"), _glyphs.text_for(&"next_weapon")]
	# In a match you carry two: your main marker and the backup.
	return "%s / %s" % [_glyphs.text_for(&"weapon_1"), _glyphs.text_for(&"weapon_2")]


func _on_device_changed(_kind: InputGlyphs.Device) -> void:
	_refresh()
