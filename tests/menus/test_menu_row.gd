extends GutTest
## MenuRow under a moving mouse: pointing at a row highlights it, except while somebody is
## typing. Their box keeps the keyboard, or their next space would press the row.

const STAGE := Vector2i(600, 300)
## The engine works out how fast the mouse is from what came in over this long, by the clock.
const MEASURED_OVER_MSEC := 110

var _stage: SubViewport
var _other: Button
var _box: LineEdit
var _row: MenuRow


func before_each() -> void:
	_stage = SubViewport.new()
	_stage.size = STAGE
	add_child_autofree(_stage)
	var column := VBoxContainer.new()
	column.size = Vector2(STAGE)
	_stage.add_child(column)
	_other = Button.new()
	_box = LineEdit.new()
	_row = MenuRow.new()
	for part: Control in [_other, _box, _row]:
		column.add_child(part)
	await wait_process_frames(2)


## Other tests count on a mouse that lies still.
func after_each() -> void:
	while Input.get_last_mouse_velocity() != Vector2.ZERO:
		OS.delay_msec(MEASURED_OVER_MSEC)


func test_pointing_at_a_row_highlights_it() -> void:
	_other.grab_focus()
	_point_at_the_row()
	assert_true(_row.has_focus())


func test_a_box_somebody_is_typing_in_keeps_the_keyboard() -> void:
	_box.grab_focus()
	_box.edit()
	_point_at_the_row()
	assert_true(_box.has_focus(), "the box still has the focus")
	assert_true(_box.is_editing(), "and the next letter still goes into it")


## The box takes no more letters, because the connection went, say, but the hands are still
## typing.
func test_a_box_that_was_shut_in_mid_sentence_keeps_the_keyboard() -> void:
	_box.grab_focus()
	_box.edit()
	_box.editable = false
	_point_at_the_row()
	assert_true(_box.has_focus())


## Esc steps out of a box: it is only stood on then, and nobody types.
func test_a_box_nobody_is_typing_in_gives_the_highlight_up() -> void:
	_box.grab_focus()
	_box.unedit()
	_point_at_the_row()
	assert_true(_row.has_focus())


## Moves the mouse from the corner onto the row, slowly enough for the engine to see speed.
func _point_at_the_row() -> void:
	var there: Vector2 = _row.get_global_rect().get_center()
	Input.parse_input_event(_motion(Vector2.ONE))
	Input.flush_buffered_events()
	OS.delay_msec(MEASURED_OVER_MSEC)
	Input.parse_input_event(_motion(there))
	Input.flush_buffered_events()
	assert_ne(Input.get_last_mouse_velocity(), Vector2.ZERO, "the mouse is moving")
	_stage.push_input(_motion(Vector2.ONE), true)
	_stage.push_input(_motion(there), true)


func _motion(to: Vector2) -> InputEventMouseMotion:
	var motion := InputEventMouseMotion.new()
	motion.position = to
	motion.global_position = to
	motion.relative = to
	return motion
