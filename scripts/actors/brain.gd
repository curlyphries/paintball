class_name Brain
extends Node
## The socket on a Combatant that a driver plugs into. It lives with the body because the
## body is what calls it. The drivers themselves (HumanBrain, BotBrain, NetBrain) are in
## scripts/brains/.
## A brain only writes the intent. It never moves the body itself unless
## drives_transform() says so (remote players do, because their position comes from the network).

var body: Combatant


## Called once when the brain is plugged into a body.
func attach(p_body: Combatant) -> void:
	body = p_body


## Called once when the brain is unplugged.
func detach() -> void:
	body = null


## Fill in the intent for this physics frame.
func think(_delta: float, _intent: CombatantIntent) -> void:
	pass


## True if this brain positions the body directly and the Mover should stand down.
func drives_transform() -> bool:
	return false


## Only asked of brains that drive the transform: is the body standing on something?
func reports_on_floor() -> bool:
	return true


## Called when the body is put somewhere new (a spawn or a round start), facing yaw.
func on_placed(_yaw: float) -> void:
	pass


## Called when the body goes in play, out, or on hold.
func on_status_changed(_status: Combatant.Status) -> void:
	pass
