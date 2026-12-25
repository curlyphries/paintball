class_name HostSwitch
extends RefCounted
## Moves a running match between "this machine is the host" and "this machine follows a
## host". The host is the one that runs the bots and decides when rounds start and end.


## This machine just became the room host.
static func promote(game: Match) -> void:
	var ctx: MatchContext = game.ctx
	if ctx.is_host:
		return
	ctx.is_host = true
	# Fresh bot brains get a fresh team plan, not the last host's minutes-old one.
	ctx.coordinators.clear()
	var slot_by_team: Dictionary[int, int] = {}
	for combatant: Combatant in ctx.combatants.all():
		var slot: int = slot_by_team.get(combatant.team_id, 0)
		slot_by_team[combatant.team_id] = slot + 1
		if not ctx.roster.is_bot(combatant.id):
			continue
		combatant.is_locally_owned = true
		combatant.set_brain(BrainFactory.create(ctx, combatant, slot))
		if combatant.status == Combatant.Status.OUT:
			game.comebacks.adopt(combatant)
	game.flow.take_over()


## Another machine is the host now (this one was away). Hand the bots and the deciding back.
static func demote(game: Match) -> void:
	var ctx: MatchContext = game.ctx
	ctx.is_host = false
	game.flow.authoritative = false
	for combatant: Combatant in ctx.combatants.all():
		if not ctx.roster.is_bot(combatant.id):
			continue
		combatant.is_locally_owned = false
		var brain := NetBrain.new()
		brain.name = "Brain"
		combatant.set_brain(brain)
	# The bots' waits belong to the new host now. Our own player's wait carries on untouched.
	game.comebacks.keep_only(ctx.local_id)
	ctx.coordinators.clear()
