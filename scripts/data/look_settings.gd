class_name LookSettings
extends Resource
## How mouse and right-stick movement turn into camera rotation.

@export_group("Mouse")
## Radians per pixel of mouse travel.
@export var mouse_sensitivity: float = 0.002

@export_group("Stick")
## Radians per second at full tilt.
@export var stick_sensitivity_x: float = 3.2
@export var stick_sensitivity_y: float = 2.2
## Tilt below this is ignored.
@export var stick_dead_zone: float = 0.15
## 1 is linear. 2 squares the tilt so small movements aim finely.
@export var stick_curve: float = 2.0
@export var invert_y: bool = false

@export_group("Assists")
## Look speed is multiplied by this while zoomed.
@export var zoom_multiplier: float = 0.5
## Slow the stick a little while the crosshair is over an enemy.
@export var aim_slowdown_enabled: bool = true
@export var aim_slowdown_factor: float = 0.6
@export var rumble_enabled: bool = true


## Maps a raw stick axis (-1..1) to a look rate (-1..1) with dead zone and curve.
func shape_axis(raw: float) -> float:
	var magnitude: float = absf(raw)
	if magnitude <= stick_dead_zone:
		return 0.0
	var scaled: float = (magnitude - stick_dead_zone) / (1.0 - stick_dead_zone)
	return signf(raw) * pow(clampf(scaled, 0.0, 1.0), stick_curve)
