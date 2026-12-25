class_name MenuOptionRow
extends MenuRow
## A menu line that picks one of a few named choices with left and right.

signal selection_changed(index: int)

const VALUE_WIDTH := 190.0
const WRAPPED_LINE_SPACING := -6

var selected: int = 0

var _labels: PackedStringArray = PackedStringArray()
var _hints: PackedStringArray = PackedStringArray()
var _value: Label
var _previous: Button
var _next: Button
var _wraps: bool = false


func _init() -> void:
	super()
	_previous = _arrow("<", -1)
	_value = Label.new()
	_value.theme_type_variation = &"RowValue"
	_value.custom_minimum_size.x = VALUE_WIDTH
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_value.clip_text = true
	_value_box.add_child(_value)
	_next = _arrow(">", 1)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and _value != null:
		# The font decides where a long choice breaks.
		_show_value()


## Lets a choice too long for one line take two, where it would otherwise be cut short.
## It breaks at the space nearest its middle, so the two lines come out about even. They
## sit close together, so the row is no taller than one with a hint under it.
func wrap_long_choices() -> void:
	_wraps = true
	_value.clip_text = false
	_value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_value.add_theme_constant_override(&"line_spacing", WRAPPED_LINE_SPACING)
	_show_value()


## Replaces the choices. `hints` holds one explanation per choice, or is empty to keep the hint.
func set_choices(labels: PackedStringArray, hints: PackedStringArray, index: int) -> void:
	_labels = labels
	_hints = hints
	select(index)


## Picks a choice without telling anyone.
func select(index: int) -> void:
	selected = clampi(index, 0, maxi(_labels.size() - 1, 0))
	_show_value()
	if selected < _hints.size():
		set_hint(_hints[selected])
	var can_move: bool = _labels.size() > 1
	_previous.disabled = not can_move
	_next.disabled = not can_move


func choice_count() -> int:
	return _labels.size()


## The words of the choice that is picked, on one line however the row shows them.
func value_text() -> String:
	return _labels[selected] if selected < _labels.size() else ""


## The same words as the row shows them: a long choice in a row that wraps is on two lines.
func shown_text() -> String:
	return _value.text


## Words on two lines, broken at the space nearest the middle. One word comes back as it is.
static func evenly_split(words: String) -> String:
	@warning_ignore("integer_division")
	var middle: int = words.length() / 2
	var best: int = -1
	for index: int in words.length():
		if words[index] == " " and (best < 0 or absi(index - middle) < absi(best - middle)):
			best = index
	if best < 0:
		return words
	return words.substr(0, best) + "\n" + words.substr(best + 1)


func step(direction: int) -> void:
	if _labels.size() < 2:
		return
	select(posmod(selected + direction, _labels.size()))
	selection_changed.emit(selected)


func _arrow(text: String, direction: int) -> Button:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = &"ArrowButton"
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(36.0, 34.0)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(_on_arrow_pressed.bind(direction))
	_value_box.add_child(button)
	return button


func _on_arrow_pressed(direction: int) -> void:
	grab_focus()
	step(direction)


func _show_value() -> void:
	var words: String = value_text()
	_value.text = evenly_split(words) if _wraps and _is_too_wide(words) else words


func _is_too_wide(words: String) -> bool:
	var font: Font = _value.get_theme_font(&"font")
	var font_size: int = _value.get_theme_font_size(&"font_size")
	var width: float = font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	return width > maxf(_value.size.x, VALUE_WIDTH)
