class_name PadRumble
extends RefCounted
## Controller buzzes: a short tick for a shot, a longer buzz for being tagged.
##
## Desktop only. Godot 4.6's web export has no gamepad vibration, so in the browser
## these calls do nothing. Nothing in the game may depend on a buzz being felt. The caller
## checks LookSettings.rumble_enabled and that a pad is the device in use.

const FIRE_WEAK := 0.35
const FIRE_STRONG := 0.0
const FIRE_SECONDS := 0.08
const TAGGED_WEAK := 0.5
const TAGGED_STRONG := 0.9
const TAGGED_SECONDS := 0.45


static func fire(device: int) -> void:
	if device >= 0:
		Input.start_joy_vibration(device, FIRE_WEAK, FIRE_STRONG, FIRE_SECONDS)


static func tagged(device: int) -> void:
	if device >= 0:
		Input.start_joy_vibration(device, TAGGED_WEAK, TAGGED_STRONG, TAGGED_SECONDS)


static func stop(device: int) -> void:
	if device >= 0:
		Input.stop_joy_vibration(device)
