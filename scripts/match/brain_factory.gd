class_name BrainFactory
extends RefCounted
## Picks the right brain for a body: a person at this machine, a bot we run, or
## somebody whose moves arrive over the network.


static func create(ctx: MatchContext, combatant: Combatant, team_slot: int) -> Brain:
	var is_bot: bool = ctx.roster.is_bot(combatant.id)
	var brain: Brain
	if is_bot and combatant.is_locally_owned:
		var bot := BotBrain.new()
		bot.configure(
			ctx,
			ctx.catalog.bot_profile(ctx.options.bot_profile_key),
			ctx.catalog.bot_role(ctx.rules.role_for_slot(team_slot))
		)
		brain = bot
	elif combatant.id == ctx.local_id:
		var human := HumanBrain.new()
		human.configure(ctx)
		brain = human
	else:
		brain = NetBrain.new()
	brain.name = "Brain"
	return brain
