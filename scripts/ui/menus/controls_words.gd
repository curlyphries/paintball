class_name ControlsWords
extends RefCounted
## The sentences the Controls tab says while a key or button is being changed.

## Names shown in place of the ones the action list carries, where those were jargon.
const PLAIN_NAMES: Dictionary[StringName, String] = {
	&"toggle_camera": "Switch view (first person / over the shoulder)",
}


## What an action is called on the Controls tab.
static func action_name(action: StringName) -> String:
	if PLAIN_NAMES.has(action):
		return PLAIN_NAMES[action]
	return str(InputRemap.ACTIONS.get(action, String(action).capitalize()))


## The line above the table.
static func pad_note(pad_found: bool, style_name: String) -> String:
	var note: String = "Pick a key or a button below to change it. "
	if pad_found:
		return note + "Controller found, showing %s button names." % style_name
	return (
		note
		+ "No controller found yet: press any button on your controller so the game can see it."
	)


## What to press now, and how to back out with the device in hand. `cancel_binds` means the
## wanted device's own way out (Esc, or B) is a valid answer for this action.
static func prompt(
	action: StringName, pad: bool, cancel_binds: bool, glyphs: InputGlyphs, seconds_left: int
) -> String:
	var what: String = "controller button" if pad else "key or mouse button"
	var way_out: String = glyphs.text_for(&"ui_cancel")
	var cancel: String = "%s cancels." % way_out
	if cancel_binds and glyphs.is_gamepad() == pad:
		cancel = "%s is a choice here, so wait to cancel." % way_out
	return "Press a %s for %s. %s %d s left." % [what, action_name(action), cancel, seconds_left]


## Said when the other kind of device was pressed while waiting.
static func wrong_device(action: StringName, pad: bool, glyphs: InputGlyphs) -> String:
	var pressed: String = "a key" if pad else "a controller button"
	var wanted: String = "a controller button" if pad else "a key or mouse button"
	return (
		"That was %s. Press %s for %s, or %s to cancel."
		% [pressed, wanted, action_name(action), glyphs.text_for(&"ui_cancel")]
	)


## Why a change was refused, in words that say what to do next. `pressed` names what the
## player pressed, `holder` the action that has it now (empty if none) and `current` what
## the action being changed is on now, which is what a swap would hand to `holder`.
static func refused(
	refusal: InputRemap.Refusal,
	action: StringName,
	holder: StringName,
	pressed: String,
	current: String,
	pad: bool
) -> String:
	var who: String = action_name(holder)
	match refusal:
		InputRemap.Refusal.LEAVES_UNBOUND:
			return "%s is the %s %s. Pick another." % [pressed, who, "button" if pad else "key"]
		InputRemap.Refusal.CANCEL_KEY:
			return (
				"%s backs out of menus, so %s can't go on it. Pick another."
				% [pressed, action_name(action)]
			)
		InputRemap.Refusal.SWAP_CANCEL_KEY:
			return (
				"That would move %s to %s, which backs out of menus. Pick another." % [who, current]
			)
		InputRemap.Refusal.MENU_KEY:
			return "The menus use %s, so Shoot can't go on it. Pick another." % pressed
		InputRemap.Refusal.SWAP_MENU_KEY:
			return "That would move Shoot to %s, which the menus use. Pick another." % current
	return "That one can't be used. Nothing changed."


## Said when a change took a key or button from another action. `now_on` is where that
## action ended up, empty if it was left with nothing.
static func moved(previous_owner: StringName, now_on: String) -> String:
	var who: String = action_name(previous_owner)
	if now_on.is_empty() or now_on == InputNames.NONE:
		return "%s had that one and has nothing now. Undo puts both back." % who
	return "%s had that one, so %s moved to %s. Undo puts both back." % [who, who, now_on]


## Said after Undo, naming what went back.
static func undone(changed: Array[StringName]) -> String:
	match changed.size():
		0:
			return "Nothing to undo."
		1:
			return "Undone. %s is back where it was." % action_name(changed[0])
		2:
			return (
				"Undone. %s and %s are back where they were."
				% [action_name(changed[0]), action_name(changed[1])]
			)
	return "Undone. Your controls are back to how they were."
