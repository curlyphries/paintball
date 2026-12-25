class_name ControlsSlotTable
extends RefCounted
## The table on the Controls tab: a slot for every action's key and controller button, what
## each one shows, and where the d-pad goes from it. Moving is one line of four keys on top.

## The player picked a slot to change it.
signal slot_chosen(action: StringName, pad: bool)

var _move_row: ControlsMoveRow
## The actions that have a line of their own, top to bottom. Moving is not one of them.
var _order: Array[StringName] = []
var _key_buttons: Dictionary[StringName, Button] = {}
var _pad_buttons: Dictionary[StringName, Button] = {}


## Builds the lines into `list`. `scroll` is what keeps the focused line in view.
func _init(list: VBoxContainer, scroll: ScrollContainer) -> void:
	_move_row = ControlsMoveRow.new(ControlsActionRow.SLOT_SIZE.x)
	_move_row.key_chosen.connect(slot_chosen.emit.bind(false))
	for action: StringName in MoveStick.ACTIONS:
		_key_buttons[action] = _move_row.key_button(action)
		_keep_in_view(_key_buttons[action], _move_row, scroll)
	list.add_child(_move_row)
	for action: StringName in InputRemap.actions():
		if MoveStick.is_move(action):
			continue
		_order.append(action)
		var row := ControlsActionRow.new(action)
		row.slot_chosen.connect(slot_chosen.emit)
		_key_buttons[action] = row.key_button
		_pad_buttons[action] = row.pad_button
		for button: Button in [row.key_button, row.pad_button]:
			_keep_in_view(button, row, scroll)
		list.add_child(row)


## The button for one slot, or null if the action has no such slot (moving has no pad one).
func slot(action: StringName, pad: bool) -> Button:
	return _pad_buttons.get(action) if pad else _key_buttons.get(action)


## Writes what is bound right now on every slot.
func redraw(style: InputNames.PadStyle) -> void:
	for action: StringName in _key_buttons:
		_key_buttons[action].text = InputNames.event_text(InputRemap.binding(action, false))
	for action: StringName in _pad_buttons:
		_pad_buttons[action].text = InputNames.event_text(InputRemap.binding(action, true), style)


## Where the page opens: the controller column with a controller in hand, else the first key.
func first_stop(on_pad: bool) -> Control:
	return _pad_buttons[_order[0]] if on_pad else _move_row.key_button(MoveStick.ACTIONS[0])


func last_stop(on_pad: bool) -> Control:
	var last: StringName = _order[_order.size() - 1]
	return _pad_buttons[last] if on_pad else _key_buttons[last]


## Two columns: up and down stay in a column, left and right cross between key and button.
## The Move line sits on top with its four keys side by side.
func wire(above: Control, below: Control) -> void:
	var move_keys: Array[Control] = _move_row.key_buttons()
	MenuFocus.set_vertical(move_keys, above, _key_buttons[_order[0]])
	MenuFocus.chain_horizontal(move_keys)
	for index: int in _order.size():
		var last: bool = index == _order.size() - 1
		for pad: bool in [false, true]:
			var buttons: Dictionary[StringName, Button] = _pad_buttons if pad else _key_buttons
			var up: Control = move_keys[move_keys.size() - 1] if pad else move_keys[0]
			if index > 0:
				up = buttons[_order[index - 1]]
			var down: Control = below if last else buttons[_order[index + 1]]
			MenuFocus.set_vertical([buttons[_order[index]]], up, down)
		MenuFocus.chain_horizontal([_key_buttons[_order[index]], _pad_buttons[_order[index]]])


## Scrolls far enough to show the whole line, not just the button on it.
func _keep_in_view(button: Button, line: Control, scroll: ScrollContainer) -> void:
	button.focus_entered.connect(scroll.ensure_control_visible.bind(line), CONNECT_DEFERRED)
