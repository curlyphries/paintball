class_name MenuRow
extends PanelContainer
## One line of a menu you can land on: a name and a plain explanation, with a value on the right.

const MIN_HEIGHT := 60.0

var _title: Label
var _hint: Label
## Subclasses put their value control in here.
var _value_box: HBoxContainer


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	theme_type_variation = &"MenuRow"
	custom_minimum_size.y = MIN_HEIGHT
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 16)
	add_child(line)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", 0)
	line.add_child(words)
	_title = Label.new()
	_title.theme_type_variation = &"RowTitle"
	words.add_child(_title)
	_hint = Label.new()
	_hint.theme_type_variation = &"RowHint"
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(_hint)
	_value_box = HBoxContainer.new()
	_value_box.alignment = BoxContainer.ALIGNMENT_END
	_value_box.add_theme_constant_override(&"separation", 8)
	line.add_child(_value_box)
	focus_entered.connect(_show_focus.bind(true))
	focus_exited.connect(_show_focus.bind(false))
	mouse_entered.connect(_on_mouse_entered)


func set_title(text: String) -> void:
	_title.text = text


## The one-line explanation under the name.
func set_hint(text: String) -> void:
	_hint.text = text
	_hint.visible = not text.is_empty()


func title() -> String:
	return _title.text


func hint() -> String:
	return _hint.text


## Left or right was pressed on this row. -1 is left, 1 is right.
func step(_direction: int) -> void:
	pass


## Accept was pressed on this row.
func activate() -> void:
	step(1)


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_left", true):
		step(-1)
		accept_event()
	elif event.is_action_pressed(&"ui_right", true):
		step(1)
		accept_event()
	elif event.is_action_pressed(&"ui_accept"):
		activate()
		accept_event()


func _show_focus(focused: bool) -> void:
	theme_type_variation = &"MenuRowFocused" if focused else &"MenuRow"


## Pointing at a row highlights it. A row that slides under a mouse lying still is left
## alone: the list scrolled, or a screen opened under the pointer, and the highlight is
## wherever the keys or the controller last put it.
func _on_mouse_entered() -> void:
	if _is_somebody_typing():
		return
	if is_visible_in_tree() and Input.get_last_mouse_velocity() != Vector2.ZERO:
		grab_focus()


## True while a text box has the keyboard. Without it the next space would press this row. A
## box that was shut in the middle of a sentence keeps the keyboard for the rest of it.
func _is_somebody_typing() -> bool:
	var box: LineEdit = get_viewport().gui_get_focus_owner() as LineEdit
	return box != null and (box.is_editing() or not box.editable)
