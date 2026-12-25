class_name SettingsControlsPage
extends SettingsPage
## The Controls tab: waits for the new key or button when a slot is picked, says what
## changed or why nothing did, and offers undo and reset. ControlsSlotTable draws the slots.

const UNDO_LABEL := "Undo last change"
const RESET_LABEL := "Reset controls"
const RESET_CONFIRM_LABEL := "Press again to reset"
## The places of this page's two buttons next to Back.
const UNDO := 0
const RESET := 1
const STYLE_NAMES: PackedStringArray = ["Xbox", "PlayStation", "Nintendo"]

## The file the bindings are kept in. Tests point it somewhere else.
var prefs_path: String = InputPrefs.PATH

var _glyphs: InputGlyphs
var _capture: BindingCapture
var _pad_note: Label
var _table: ControlsSlotTable
var _changing: StringName = &""
var _changing_pad: bool = false
var _reset_armed: bool = false
## The bindings before the last change, while it can still be undone.
var _undo: BindingSnapshot
## The slot that change was made on. Focus goes back to it after an undo.
var _undo_slot: Button


func _init() -> void:
	super()
	_glyphs = InputGlyphs.new()
	add_child(_glyphs)
	_glyphs.device_changed.connect(_on_device_changed)
	_capture = BindingCapture.new()
	add_child(_capture)
	_capture.captured.connect(_on_captured)
	_capture.cancelled.connect(_on_cancelled)
	_capture.wrong_device_pressed.connect(_on_wrong_device)
	_capture.second_ticked.connect(_say_prompt)
	_pad_note = Label.new()
	_pad_note.theme_type_variation = &"RowHint"
	_pad_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_pinned(_pad_note)
	add_pinned(ControlsActionRow.header())
	_list.add_theme_constant_override(&"separation", 4)
	_table = ControlsSlotTable.new(_list, _scroll)
	_table.slot_chosen.connect(_begin_change)
	# A wait for a key must not outlive the page: hidden, it would eat the next press.
	visibility_changed.connect(_on_visibility_changed)


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_pads_changed)


func tab_title() -> String:
	return "Controls"


func refresh() -> void:
	_capture.stop()
	_changing = &""
	_set_reset_armed(false)
	# A save from before the stick was fixed may have a direction on a button.
	MoveStick.restore(prefs_path)
	_redraw()


func first_stop() -> Control:
	return _table.first_stop(_glyphs.is_gamepad())


func last_stop() -> Control:
	return _table.last_stop(_glyphs.is_gamepad())


## Up from Undo goes back to the slot that was just changed.
func return_stop() -> Control:
	return _undo_slot if _undo != null and is_instance_valid(_undo_slot) else last_stop()


func footer_actions() -> PackedStringArray:
	return [
		UNDO_LABEL if _undo != null else "",
		RESET_CONFIRM_LABEL if _reset_armed else RESET_LABEL,
	]


func run_footer_action(index: int) -> void:
	if index == UNDO:
		_undo_last()
	elif not _reset_armed:
		_set_reset_armed(true)
		status_changed.emit("This puts every key and button back to how the game shipped.")
		# The second half of a double press is no answer to that.
		ClickGuard.hold_screen(self)
	else:
		_reset()


func wire(above: Control, below: Control) -> void:
	_table.wire(above, below)


func _redraw() -> void:
	var style: InputNames.PadStyle = _glyphs.pad_style()
	_table.redraw(style)
	_pad_note.text = ControlsWords.pad_note(
		not Input.get_connected_joypads().is_empty(), STYLE_NAMES[style]
	)


func _begin_change(action: StringName, pad: bool) -> void:
	_set_reset_armed(false)
	_changing = action
	_changing_pad = pad
	_table.slot(action, pad).text = "Press a button..." if pad else "Press a key..."
	# The action that ships on Esc, or on B, may be put back there: for it that press binds.
	_capture.start(pad, BindingCapture.is_cancel(InputRemap.default_binding(action, pad)))
	if not _capture.is_listening():
		_on_cancelled()
		return
	_say_prompt(ceili(BindingCapture.TIMEOUT_SECONDS))


func _say_prompt(seconds_left: int) -> void:
	status_changed.emit(
		ControlsWords.prompt(
			_changing, _changing_pad, _capture.cancel_binds(), _glyphs, seconds_left
		)
	)


func _on_captured(event: InputEvent) -> void:
	var action: StringName = _changing
	var slot: Button = _table.slot(action, _changing_pad)
	var before: BindingSnapshot = BindingSnapshot.take()
	var holders: Array[StringName] = InputRemap.holders(event, action)
	var previous_owner: StringName = &"" if holders.is_empty() else holders[0]
	var pressed: String = InputNames.event_text(event, _glyphs.pad_style())
	var held: String = _slot_text(action)
	var refusal: InputRemap.Refusal = InputRemap.try_rebind(action, event)
	var message: String = ControlsWords.refused(
		refusal, action, previous_owner, pressed, held, _changing_pad
	)
	var swapped: bool = false
	if refusal == InputRemap.Refusal.NONE:
		InputPrefs.save(prefs_path)
		message = "%s is now on %s." % [ControlsWords.action_name(action), _slot_text(action)]
		if previous_owner != &"":
			message += " " + ControlsWords.moved(previous_owner, _slot_text(previous_owner))
		if not before.changed_actions().is_empty():
			_remember_undo(before, slot)
		swapped = previous_owner != &"" and _undo != null
	_changing = &""
	_redraw()
	status_changed.emit(message)
	# Something else moved as well: put Undo under the player's thumb, next to the message.
	if swapped:
		footer_focus_wanted.emit(UNDO)


func _on_cancelled() -> void:
	_changing = &""
	_redraw()
	status_changed.emit("Nothing changed.")


func _on_wrong_device() -> void:
	status_changed.emit(ControlsWords.wrong_device(_changing, _changing_pad, _glyphs))


func _remember_undo(before: BindingSnapshot, slot: Button) -> void:
	_undo = before
	_undo_slot = slot
	footer_actions_changed.emit()


func _undo_last() -> void:
	if _undo == null:
		return
	var changed: Array[StringName] = _undo.changed_actions()
	var slot: Button = _undo_slot
	_undo.restore()
	InputPrefs.save(prefs_path)
	_undo = null
	_undo_slot = null
	_set_reset_armed(false)
	footer_actions_changed.emit()
	_redraw()
	if is_instance_valid(slot):
		slot.grab_focus()
	status_changed.emit(ControlsWords.undone(changed))


## Puts every key and button back to what the game ships with. Undo brings them back.
func _reset() -> void:
	var before: BindingSnapshot = BindingSnapshot.take()
	InputRemap.reset_to_defaults()
	MenuPad.ensure_actions()
	InputPrefs.save(prefs_path)
	_reset_armed = false
	if before.changed_actions().is_empty():
		footer_actions_changed.emit()
	else:
		_remember_undo(before, null)
	_redraw()
	status_changed.emit("Controls are back to how the game shipped.")


func _slot_text(action: StringName) -> String:
	var event: InputEvent = InputRemap.binding(action, _changing_pad)
	if event == null:
		return ""
	return InputNames.event_text(event, _glyphs.pad_style())


func _set_reset_armed(armed: bool) -> void:
	if armed == _reset_armed:
		return
	_reset_armed = armed
	footer_actions_changed.emit()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_capture.cancel()


func _on_device_changed(_kind: InputGlyphs.Device) -> void:
	if not _capture.is_listening():
		_redraw()


func _on_pads_changed(_device: int, _connected: bool) -> void:
	if not _capture.is_listening():
		_redraw()
