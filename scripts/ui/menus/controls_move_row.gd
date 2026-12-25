class_name ControlsMoveRow
extends PanelContainer
## The Move line of the Controls tab: a key for each direction, and the left stick, which
## always moves you and is not offered for change.

## The player picked one direction's key to change it.
signal key_chosen(action: StringName)

const CAPTIONS: PackedStringArray = ["Forward", "Left", "Back", "Right"]
const KEY_SIZE := Vector2(62.0, 34.0)
const HINT := "The left stick always moves you. Each key can be changed."

var _keys: Dictionary[StringName, Button] = {}
var _stick: Label


## `pad_width` is how wide the controller column is on the rows underneath.
func _init(pad_width: float) -> void:
	theme_type_variation = &"MenuRow"
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 10)
	add_child(line)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", 0)
	line.add_child(words)
	words.add_child(_label("Move", &"RowTitle"))
	var hint: Label = _label(HINT, &"RowHint")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(hint)
	var keys := HBoxContainer.new()
	keys.add_theme_constant_override(&"separation", 6)
	line.add_child(keys)
	for index: int in MoveStick.ACTIONS.size():
		_add_key(keys, MoveStick.ACTIONS[index], CAPTIONS[index])
	var fixed := PanelContainer.new()
	fixed.theme_type_variation = &"FixedSlot"
	fixed.custom_minimum_size.x = pad_width
	fixed.size_flags_vertical = Control.SIZE_SHRINK_END
	line.add_child(fixed)
	_stick = _label("Left stick", &"RowValue")
	_stick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fixed.add_child(_stick)


## The four key buttons, in the order they are shown.
func key_buttons() -> Array[Control]:
	var buttons: Array[Control] = []
	for action: StringName in MoveStick.ACTIONS:
		buttons.append(_keys[action])
	return buttons


func key_button(action: StringName) -> Button:
	return _keys.get(action)


func _add_key(row: HBoxContainer, action: StringName, caption: String) -> void:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override(&"separation", 0)
	row.add_child(cell)
	var label: Label = _label(caption, &"RowHint")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.add_child(label)
	var button := Button.new()
	button.name = "%sKey" % String(action).to_pascal_case()
	button.theme_type_variation = &"KeyButton"
	button.custom_minimum_size = KEY_SIZE
	button.clip_text = true
	button.pressed.connect(key_chosen.emit.bind(action))
	cell.add_child(button)
	_keys[action] = button


func _label(text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	return label
