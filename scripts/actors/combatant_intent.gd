class_name CombatantIntent
extends RefCounted
## What a brain wants its body to do this physics frame. Brains write it, body parts read it.

## Local-space wish: x is right, y is forward. Length 0..1.
var move: Vector2 = Vector2.ZERO
## Absolute facing in radians.
var look_yaw: float = 0.0
## Absolute head pitch in radians. Positive looks up.
var look_pitch: float = 0.0
var sprint: bool = false
var crouch: bool = false
var jump: bool = false
var fire: bool = false
var reload: bool = false
var aim: bool = false
## Where the crosshair is resting in the world, for views where the eyes and the camera
## are not in the same place (third person). Only used when has_aim_point is true.
var aim_point: Vector3 = Vector3.ZERO
var has_aim_point: bool = false
## Set to a marker key to switch to it. Cleared once handled.
var weapon_key: StringName = &""
## +1 or -1 to step through the loadout. Cleared once handled.
var weapon_cycle: int = 0


func stop() -> void:
	move = Vector2.ZERO
	sprint = false
	jump = false
	fire = false
	reload = false
	aim = false
	has_aim_point = false
	weapon_key = &""
	weapon_cycle = 0
