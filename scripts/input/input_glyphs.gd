class_name InputGlyphs
extends Node
## Remembers which device the player touched last and names an action's button in that
## device's terms, so on-screen hints follow the player's hands.
##
## How to use it: it is a plain Node, not an autoload. Whoever needs prompts (the HUD, a
## menu) makes one with InputGlyphs.new(), adds it as a child, reads
## text_for(&"reload") and redraws when device_changed fires. Several can exist at once.
## Each one watches the same input, so they always agree, and a new one starts from the
## device the last screen saw (kept on GameSettings) instead of assuming the keyboard.
##
## text_for() also takes two names that are not Input Map actions: &"move" ("W A S D" or
## "Left stick") and &"look" ("Mouse" or "Right stick").
##
## In the browser a pad does not exist until the player presses a button on it. Until then
## this reports keyboard and mouse, which is correct.

signal device_changed(kind: Device)

enum Device { KEYBOARD_MOUSE, GAMEPAD }

## A stick or trigger has to move this far to count as "the player touched the pad".
## Below it is drift.
const PAD_AXIS_THRESHOLD := 0.5
## The mouse has to travel this many pixels in a quarter second to count.
const MOUSE_TRAVEL_THRESHOLD := 12.0
const MOUSE_TRAVEL_WINDOW_MSEC := 250
const MOVE_ACTIONS: Array[StringName] = [&"move_forward", &"move_left", &"move_back", &"move_right"]

var kind: Device = Device.KEYBOARD_MOUSE
## The pad that was touched last, or the first one plugged in. -1 if there is none.
var pad_device: int = -1

var _mouse_travel: float = 0.0
var _mouse_last_msec: int = 0


func _ready() -> void:
	# Start from what the last screen saw, so prompts are right from the first frame.
	kind = GameSettings.last_input_device as Device
	pad_device = GameSettings.last_pad_device
	var pads: Array[int] = Input.get_connected_joypads()
	if pad_device < 0 and not pads.is_empty():
		pad_device = pads[0]


func _input(event: InputEvent) -> void:
	note_event(event)


func is_gamepad() -> bool:
	return kind == Device.GAMEPAD


## Feeds one event in. _input calls this. Tests can call it directly.
func note_event(event: InputEvent) -> void:
	if is_deliberate_pad_event(event):
		pad_device = event.device
		_mouse_travel = 0.0
		_set_kind(Device.GAMEPAD)
	elif event is InputEventKey or event is InputEventMouseButton:
		if event.is_pressed():
			_set_kind(Device.KEYBOARD_MOUSE)
	elif event is InputEventMouseMotion:
		_note_mouse_travel((event as InputEventMouseMotion).relative.length())


## Call when a pad is unplugged so it is no longer the one in use.
func forget_pad(device: int) -> void:
	if pad_device != device:
		return
	var pads: Array[int] = Input.get_connected_joypads()
	pads.erase(device)
	pad_device = -1 if pads.is_empty() else pads[0]
	if pad_device < 0:
		_set_kind(Device.KEYBOARD_MOUSE)


## The button names to use for the pad in hand.
func pad_style() -> InputNames.PadStyle:
	if pad_device < 0:
		return InputNames.PadStyle.XBOX
	return InputNames.style_for_name(Input.get_joy_name(pad_device))


## What to print for an action on the device in use: "R", "X", "RT", "Left stick".
func text_for(action: StringName) -> String:
	return text_for_device(action, kind)


## The same, with the action's second key after it where it has one: "Ctrl or C" for
## crouch. Just the one name when there is no second key, or it was taken away.
func text_with_spare(action: StringName, joiner: String = " or ") -> String:
	var text: String = text_for(action)
	for spare: StringName in InputRemap.SPARE_OF:
		if InputRemap.SPARE_OF[spare] != action:
			continue
		var second: String = text_for(spare)
		if second == InputNames.NONE or second == text:
			continue
		text = second if text == InputNames.NONE else text + joiner + second
	return text


## The same, for a device you name. Settings screens show both columns with this.
func text_for_device(action: StringName, device_kind: Device) -> String:
	var on_pad: bool = device_kind == Device.GAMEPAD
	if action == &"look":
		return "Right stick" if on_pad else "Mouse"
	if action == &"move":
		return _move_text(on_pad)
	return _binding_text(action, on_pad)


## True for a pad button press, or a stick or trigger pushed well past drift.
static func is_deliberate_pad_event(event: InputEvent) -> bool:
	if event is InputEventJoypadButton:
		return event.is_pressed()
	if event is InputEventJoypadMotion:
		return absf((event as InputEventJoypadMotion).axis_value) >= PAD_AXIS_THRESHOLD
	return false


## True for a press on anything: a key, a mouse button, a pad button or a firm stick push.
## Mouse movement alone does not count.
static func is_deliberate_press(event: InputEvent) -> bool:
	if event is InputEventKey or event is InputEventMouseButton:
		return event.is_pressed() and not event.is_echo()
	return is_deliberate_pad_event(event)


func _binding_text(action: StringName, on_pad: bool) -> String:
	if not InputMap.has_action(action):
		return InputNames.NONE
	for event: InputEvent in InputMap.action_get_events(action):
		if InputNames.is_pad_event(event) == on_pad:
			return InputNames.event_text(event, pad_style())
	return InputNames.NONE


func _move_text(on_pad: bool) -> String:
	var parts: PackedStringArray = []
	for action: StringName in MOVE_ACTIONS:
		var text: String = _binding_text(action, on_pad)
		if not parts.has(text):
			parts.append(text)
	return " ".join(parts)


func _note_mouse_travel(pixels: float) -> void:
	var now: int = Time.get_ticks_msec()
	if now - _mouse_last_msec > MOUSE_TRAVEL_WINDOW_MSEC:
		_mouse_travel = 0.0
	_mouse_last_msec = now
	_mouse_travel += pixels
	if _mouse_travel >= MOUSE_TRAVEL_THRESHOLD:
		_set_kind(Device.KEYBOARD_MOUSE)


func _set_kind(new_kind: Device) -> void:
	if new_kind == kind:
		return
	kind = new_kind
	GameSettings.last_input_device = kind
	GameSettings.last_pad_device = pad_device
	device_changed.emit(kind)
