class_name BotHoldState
extends BotState
## Countdown: the body is frozen, so the bot just waits for the whistle.


func tick(delta: float) -> StringName:
	bb.aim.relax(delta)
	if bb.body.status == Combatant.Status.IN_PLAY and bb.ctx.is_playing():
		return OBJECTIVE
	return STAY
