class_name InputNames
extends RefCounted
## Turns an input event into the short name printed on the key or button: "R", "Left click",
## "RT", "Left stick". Pad names follow the style of pad in use.

enum PadStyle { XBOX, PLAYSTATION, NINTENDO }

## Shown when an action has nothing bound for a device.
const NONE := "—"

const MOUSE_BUTTONS: Dictionary[int, String] = {
	MOUSE_BUTTON_LEFT: "Left click",
	MOUSE_BUTTON_RIGHT: "Right click",
	MOUSE_BUTTON_MIDDLE: "Middle click",
	MOUSE_BUTTON_WHEEL_UP: "Wheel up",
	MOUSE_BUTTON_WHEEL_DOWN: "Wheel down",
	MOUSE_BUTTON_XBUTTON1: "Mouse 4",
	MOUSE_BUTTON_XBUTTON2: "Mouse 5",
}
## Xbox, PlayStation, Nintendo names for each button, in that order.
const PAD_BUTTONS: Dictionary[int, Array] = {
	JOY_BUTTON_A: ["A", "Cross", "B"],
	JOY_BUTTON_B: ["B", "Circle", "A"],
	JOY_BUTTON_X: ["X", "Square", "Y"],
	JOY_BUTTON_Y: ["Y", "Triangle", "X"],
	JOY_BUTTON_BACK: ["Back", "Share", "Minus"],
	JOY_BUTTON_GUIDE: ["Guide", "PS", "Home"],
	JOY_BUTTON_START: ["Start", "Options", "Plus"],
	JOY_BUTTON_LEFT_STICK: ["Left stick click", "L3", "Left stick click"],
	JOY_BUTTON_RIGHT_STICK: ["Right stick click", "R3", "Right stick click"],
	JOY_BUTTON_LEFT_SHOULDER: ["LB", "L1", "L"],
	JOY_BUTTON_RIGHT_SHOULDER: ["RB", "R1", "R"],
	JOY_BUTTON_DPAD_UP: ["D-pad up", "D-pad up", "D-pad up"],
	JOY_BUTTON_DPAD_DOWN: ["D-pad down", "D-pad down", "D-pad down"],
	JOY_BUTTON_DPAD_LEFT: ["D-pad left", "D-pad left", "D-pad left"],
	JOY_BUTTON_DPAD_RIGHT: ["D-pad right", "D-pad right", "D-pad right"],
}
const PAD_AXES: Dictionary[int, Array] = {
	JOY_AXIS_LEFT_X: ["Left stick", "Left stick", "Left stick"],
	JOY_AXIS_LEFT_Y: ["Left stick", "Left stick", "Left stick"],
	JOY_AXIS_RIGHT_X: ["Right stick", "Right stick", "Right stick"],
	JOY_AXIS_RIGHT_Y: ["Right stick", "Right stick", "Right stick"],
	JOY_AXIS_TRIGGER_LEFT: ["LT", "L2", "ZL"],
	JOY_AXIS_TRIGGER_RIGHT: ["RT", "R2", "ZR"],
}
## Display servers that can translate a key position to the local layout's letter.
## Asking any other one logs an engine error on every call.
const LAYOUT_AWARE_DISPLAYS: Array[String] = ["Windows", "macOS", "X11", "Wayland"]
const KEY_SHORT_NAMES: Dictionary[String, String] = {
	"Escape": "Esc",
	"Control": "Ctrl",
	"Page Up": "PgUp",
	"Page Down": "PgDn",
}


## The name for any event an action can be bound to. Returns NONE for anything else.
static func event_text(event: InputEvent, style: PadStyle = PadStyle.XBOX) -> String:
	if event is InputEventKey:
		return key_text(event as InputEventKey)
	if event is InputEventMouseButton:
		var index: int = (event as InputEventMouseButton).button_index
		return MOUSE_BUTTONS.get(index, "Mouse %d" % index)
	return pad_text(event, style)


## The name of a pad button, stick or trigger. Returns NONE for anything else.
static func pad_text(event: InputEvent, style: PadStyle = PadStyle.XBOX) -> String:
	var text: String = NONE
	if event is InputEventJoypadButton:
		var button: int = (event as InputEventJoypadButton).button_index
		text = str(PAD_BUTTONS[button][style]) if PAD_BUTTONS.has(button) else "Button %d" % button
	elif event is InputEventJoypadMotion:
		var axis: int = (event as InputEventJoypadMotion).axis
		text = str(PAD_AXES[axis][style]) if PAD_AXES.has(axis) else "Axis %d" % axis
	return text


## The letter printed on the key. On desktop it follows the player's keyboard layout. In the
## browser and when running headless the platform cannot say, so it is the US layout name.
static func key_text(event: InputEventKey) -> String:
	var code: Key = event.keycode
	if code == KEY_NONE:
		code = event.physical_keycode
		if LAYOUT_AWARE_DISPLAYS.has(DisplayServer.get_name()):
			var local: Key = DisplayServer.keyboard_get_keycode_from_physical(
				event.physical_keycode
			)
			if local != KEY_NONE:
				code = local
	var text: String = OS.get_keycode_string(code)
	if text.is_empty():
		return NONE
	return KEY_SHORT_NAMES.get(text, text)


## Guesses the button names from what the pad calls itself.
static func style_for_name(joy_name: String) -> PadStyle:
	var lowered: String = joy_name.to_lower()
	for hint: String in ["playstation", "dualsense", "dualshock", "sony", "ps3", "ps4", "ps5"]:
		if lowered.contains(hint):
			return PadStyle.PLAYSTATION
	for hint: String in ["nintendo", "switch", "joy-con", "joycon"]:
		if lowered.contains(hint):
			return PadStyle.NINTENDO
	return PadStyle.XBOX


static func is_pad_event(event: InputEvent) -> bool:
	return event is InputEventJoypadButton or event is InputEventJoypadMotion


static func is_key_or_mouse_event(event: InputEvent) -> bool:
	return event is InputEventKey or event is InputEventMouseButton
