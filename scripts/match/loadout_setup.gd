class_name LoadoutSetup
extends RefCounted
## Decides which markers each body may bring: a bot gets the one its role likes, the
## local player gets every main marker there is. Everybody carries the backup.


## Fills in one roster member's choices. team_slot is its place on its team, for bot roles.
static func offer(ctx: MatchContext, id: int, team_slot: int) -> void:
	var catalog: GameCatalog = ctx.catalog
	var extras: Array[WeaponDef] = []
	var sidearm: WeaponDef = catalog.sidearm()
	if sidearm != null:
		extras.append(sidearm)
	if ctx.roster.is_bot(id):
		var role: BotRoleDef = catalog.bot_role(ctx.rules.role_for_slot(team_slot))
		var liked: WeaponDef = catalog.weapon(role.preferred_weapon)
		ctx.loadouts.offer(id, [liked], extras)
	elif id != ctx.local_id:
		# Somebody on another machine. Their marker arrives with their first message.
		ctx.loadouts.forget(id)
	else:
		ctx.loadouts.offer(id, catalog.primaries(), extras, ctx.options.marker_key)


## What a body carries when nobody has said otherwise: the first main marker and the backup.
static func default_kit(catalog: GameCatalog) -> Array[WeaponDef]:
	var kit: Array[WeaponDef] = []
	var mains: Array[WeaponDef] = catalog.primaries()
	if not mains.is_empty():
		kit.append(mains[0])
	var sidearm: WeaponDef = catalog.sidearm()
	if sidearm != null:
		kit.append(sidearm)
	if kit.is_empty():
		kit.assign(catalog.weapons)
	return kit
