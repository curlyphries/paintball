class_name BotRole
extends RefCounted
## A bot's job when nobody is shooting. It answers one question: "where should I be?"

var def: BotRoleDef


func setup(p_def: BotRoleDef) -> void:
	def = p_def


## The right role for a kind of job. def carries the numbers (leash, pauses, crouch).
static func create(kind: BotRoleDef.Kind, p_def: BotRoleDef) -> BotRole:
	var role: BotRole
	match kind:
		BotRoleDef.Kind.DEFENDER:
			role = DefenderRole.new()
		BotRoleDef.Kind.FLANKER:
			role = FlankerRole.new()
		BotRoleDef.Kind.OVERWATCH:
			role = OverwatchRole.new()
		_:
			role = RoamerRole.new()
	role.setup(p_def)
	return role


## The numbers for a kind of job: the bot's own if that is the job it was given, else
## the catalog's for that kind. A bot moved to another job gets that job's leash,
## pace and crouch along with it.
static func def_for(catalog: GameCatalog, kind: BotRoleDef.Kind, own: BotRoleDef) -> BotRoleDef:
	if own.kind == kind:
		return own
	for listed: BotRoleDef in catalog.bot_roles:
		if listed.kind == kind and listed.key != HunterRole.DEF_KEY:
			return listed
	return own


## Short name for the debug overlay.
func label() -> String:
	return "Role"


## Where the bot should be right now. Keeps giving the same spot until something changes.
func pick_objective(bb: BotBlackboard) -> Vector3:
	return bb.body.global_position


## Called once each time the bot reaches the spot pick_objective gave it.
func on_arrived(_bb: BotBlackboard) -> void:
	pass


## Called when the bot could not get to that spot.
func on_blocked(bb: BotBlackboard) -> void:
	on_arrived(bb)


## True if the bot should face a set way while it waits at its spot.
func has_facing() -> bool:
	return false


func facing_yaw(bb: BotBlackboard) -> float:
	return bb.intent.look_yaw


func wants_crouch() -> bool:
	return false


## Gives up posts and routes, so the next pick starts fresh.
func release(bb: BotBlackboard) -> void:
	bb.coordinator.release(bb.body.id)


## Indices 0..count-1 in a random order.
static func shuffled(count: int, rng: RandomNumberGenerator) -> Array[int]:
	var order: Array[int] = []
	for index: int in count:
		order.append(index)
	for index: int in range(count - 1, 0, -1):
		var other: int = rng.randi_range(0, index)
		var kept: int = order[index]
		order[index] = order[other]
		order[other] = kept
	return order
