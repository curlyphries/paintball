class_name CamperBrain
extends Brain
## Test stand-in for a player who sits where they spawned and fires non-stop toward
## the other team's base. Bots must come and deal with it, not leave it alone.

## What the camper shoots toward.
var target: Vector3 = Vector3.ZERO


func think(_delta: float, intent: CombatantIntent) -> void:
	intent.stop()
	intent.look_yaw = Navigator.yaw_toward(body.global_position, target)
	intent.look_pitch = 0.0
	intent.fire = true
