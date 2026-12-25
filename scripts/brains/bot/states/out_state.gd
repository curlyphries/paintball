class_name BotOutState
extends BotState
## Tagged. The match brings the bot back in, or it waits for the next round, so this
## does nothing at all.


func enter() -> void:
	bb.motion.release()


func tick(_delta: float) -> StringName:
	if bb.body.status == Combatant.Status.IN_PLAY:
		return OBJECTIVE
	if bb.body.status == Combatant.Status.HOLD:
		return HOLD
	return STAY
