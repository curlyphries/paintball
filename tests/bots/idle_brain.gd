class_name IdleBrain
extends Brain
## Test stand-in for a player who is doing nothing: it stands where it is put, facing
## one way, and never shoots. The exposure run uses it to time how long bots leave
## somebody like that alone.

## Which way it faces.
var yaw: float = 0.0
## True to stay crouched, as a person tucked in behind cover would.
var crouched: bool = false


func think(_delta: float, intent: CombatantIntent) -> void:
	intent.stop()
	intent.crouch = crouched
	intent.look_yaw = yaw
	intent.look_pitch = 0.0
