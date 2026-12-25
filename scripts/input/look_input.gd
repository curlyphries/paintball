class_name LookInput
extends RefCounted
## Merges mouse travel and the right stick into one "look this much" value in radians.
##
## The caller (HumanBrain) never asks which device moved. It feeds mouse motion in with
## add_mouse_motion(), then calls take() once per physics frame and adds the result to its
## yaw and pitch. preview() gives the same answer without using it up, so the camera can
## turn on every drawn frame between physics frames.
##
## A result is Vector2(yaw, pitch): x is added to the yaw (positive turns left), y is added
## to the pitch (positive looks up).
##
## USB, Bluetooth and 2.4 GHz dongle pads are the same thing to Godot (SDL mappings), in the
## desktop build and in the browser. There is no wireless code path and none should be added.
## Look is deliberately not an Input Map action: the stick is read raw so the dead zone and
## curve in LookSettings shape it, not the action dead zone.

## Field of view the mouse sensitivity is tuned for. Narrower views turn slower.
const BASE_FOV := 75.0

var settings: LookSettings = LookSettings.new()
## The pad whose right stick is read. -1 reads no pad.
var pad_device: int = -1

var _mouse_pixels: Vector2 = Vector2.ZERO
var _injected_stick: Vector2 = Vector2.ZERO
var _has_injected_stick: bool = false


## Adds mouse travel in pixels. It waits here until take() uses it.
func add_mouse_motion(relative: Vector2) -> void:
	_mouse_pixels += relative


## Replaces the real right stick with a fixed tilt. Tests use this because fake pad events
## do not register a device. Call clear_injected_stick() to go back to the real stick.
func inject_stick(raw: Vector2) -> void:
	_injected_stick = raw
	_has_injected_stick = true


func clear_injected_stick() -> void:
	_has_injected_stick = false
	_injected_stick = Vector2.ZERO


## Throws away mouse travel that has not been used, such as travel made behind a menu.
func clear() -> void:
	_mouse_pixels = Vector2.ZERO


## The right stick as it is, x right and y down, each -1..1.
func raw_stick() -> Vector2:
	if _has_injected_stick:
		return _injected_stick
	if pad_device < 0:
		return Vector2.ZERO
	return Vector2(
		Input.get_joy_axis(pad_device, JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(pad_device, JOY_AXIS_RIGHT_Y)
	)


## True while the right stick is pushed past its dead zone.
func is_stick_active() -> bool:
	return raw_stick().length() > settings.stick_dead_zone


## Look speed from the stick in radians per second.
## slowdown is the aim slowdown multiplier (1 is none).
func stick_velocity(zoomed: bool, slowdown: float) -> Vector2:
	var rate: Vector2 = shape_stick(settings, raw_stick())
	var speed: float = slowdown * (settings.zoom_multiplier if zoomed else 1.0)
	var pitch_sign: float = 1.0 if settings.invert_y else -1.0
	return Vector2(
		-rate.x * settings.stick_sensitivity_x * speed,
		pitch_sign * rate.y * settings.stick_sensitivity_y * speed
	)


## Waiting mouse travel as a turn in radians. Sensitivity scales with the field of view
## so a zoomed marker stays controllable.
func mouse_turn(fov: float) -> Vector2:
	# Narrower than normal (zoomed) slows the mouse. Wider (the sprint kick) does not speed it up.
	var scale: float = settings.mouse_sensitivity * (minf(fov, BASE_FOV) / BASE_FOV)
	return Vector2(-_mouse_pixels.x * scale, -_mouse_pixels.y * scale)


## The turn take() would return for this much time, without using anything up.
func preview(seconds: float, fov: float, zoomed: bool, slowdown: float) -> Vector2:
	return mouse_turn(fov) + stick_velocity(zoomed, slowdown) * seconds


## The turn for this physics frame. Uses up the waiting mouse travel.
func take(delta: float, fov: float, zoomed: bool, slowdown: float) -> Vector2:
	var turn: Vector2 = preview(delta, fov, zoomed, slowdown)
	_mouse_pixels = Vector2.ZERO
	return turn


## Dead zone and curve for a whole stick. The dead zone is a circle, not a cross, and the
## curve acts on how far the stick is pushed, so a diagonal push keeps its direction.
static func shape_stick(look: LookSettings, raw: Vector2) -> Vector2:
	var tilt: float = minf(raw.length(), 1.0)
	var shaped: float = look.shape_axis(tilt)
	if shaped <= 0.0:
		return Vector2.ZERO
	return raw.normalized() * shaped
