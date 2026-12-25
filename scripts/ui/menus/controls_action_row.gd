class_name ControlsActionRow
extends PanelContainer
## One line of the Controls tab: an action's name, its key and its controller button.

## The player picked the key (`pad` false) or the controller button (`pad` true) to change it.
signal slot_chosen(action: StringName, pad: bool)

const SLOT_SIZE := Vector2(210.0, 34.0)
const HEADINGS: PackedStringArray = ["ACTION", "KEYBOARD AND MOUSE", "CONTROLLER"]

var key_button: Button
var pad_button: Button


func _init(action: StringName) -> void:
	theme_type_variation = &"MenuRow"
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 10)
	add_child(line)
	var name_label := Label.new()
	name_label.theme_type_variation = &"RowTitle"
	name_label.text = ControlsWords.action_name(action)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name_label)
	key_button = _add_slot(line, action, false)
	pad_button = _add_slot(line, action, true)


## The line of column names that sits above the rows.
static func header() -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 10)
	for text: String in HEADINGS:
		var heading := Label.new()
		heading.theme_type_variation = &"SectionTitle"
		heading.text = text
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		heading.custom_minimum_size.x = SLOT_SIZE.x
		line.add_child(heading)
	var first: Label = line.get_child(0) as Label
	first.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	first.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var padding := MarginContainer.new()
	padding.add_theme_constant_override(&"margin_left", 16)
	padding.add_theme_constant_override(&"margin_right", 22)
	padding.add_child(line)
	return padding


func _add_slot(line: HBoxContainer, action: StringName, pad: bool) -> Button:
	var button := Button.new()
	button.name = "%s%s" % [String(action).to_pascal_case(), "Pad" if pad else "Key"]
	button.custom_minimum_size = SLOT_SIZE
	button.clip_text = true
	button.pressed.connect(slot_chosen.emit.bind(action, pad))
	line.add_child(button)
	return button
