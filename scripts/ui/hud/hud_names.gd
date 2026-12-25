class_name HudNames
extends RefCounted
## Turns a combatant id into the name and colour the HUD shows for it.

const MAX_LENGTH := 16


## "You" for the player at this machine, otherwise the roster name, kept short.
static func display(ctx: MatchContext, id: int) -> String:
	if id == ctx.local_id and id >= 0:
		return "You"
	var full: String = ctx.roster.name_of(id)
	if full.length() > MAX_LENGTH:
		return full.left(MAX_LENGTH - 1) + "…"
	return full


## The combatant's team colour, brightened so it reads as text.
static func color(ctx: MatchContext, id: int) -> Color:
	return team_color(ctx, ctx.roster.team_of(id))


static func team_color(ctx: MatchContext, team_id: int) -> Color:
	if team_id == TeamRoster.NO_TEAM:
		return HudStyle.TEXT
	return HudStyle.readable(ctx.roster.team_color(team_id))


## A side's name as the HUD says it. In free-for-all a side is one player.
static func team(ctx: MatchContext, team_id: int) -> String:
	if not ctx.config.is_team_mode():
		return display(ctx, team_id)
	return ctx.roster.team_name(team_id)


static func is_known(ctx: MatchContext, id: int) -> bool:
	return ctx.roster.has_member(id)
