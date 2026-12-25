class_name HostBots
extends RefCounted
## Gathers what the host's bots did since the last tick into one message: where each
## bot is, plus their shots, tags and returns. One message, never one per event.

var _ctx: MatchContext
var _shots: Array = []
var _tags: Array = []
var _back_ins: Array = []


func setup(ctx: MatchContext) -> void:
	_ctx = ctx


func note_shot(
	id: int, weapon_key: StringName, origin: Vector3, directions: PackedVector3Array
) -> void:
	# A shot is only a picture on the other machines. If the list is full, lose the oldest.
	if _shots.size() >= NetProtocol.MAX_BOT_EVENTS:
		_shots.pop_front()
	_shots.append(NetRows.shot_row(id, weapon_key, origin, directions))


func note_tag(
	victim_id: int, shooter_id: int, position: Vector3, marker_key: StringName = &""
) -> void:
	_tags.append(NetRows.tag_row(victim_id, shooter_id, position, marker_key))


func note_back_in(id: int, position: Vector3, yaw: float) -> void:
	_back_ins.append(NetRows.back_in_row(id, position, yaw))


func has_news() -> bool:
	return not (_shots.is_empty() and _tags.is_empty() and _back_ins.is_empty())


## Forgets anything gathered, for when this machine stops being the host.
func clear() -> void:
	_shots.clear()
	_tags.clear()
	_back_ins.clear()


## The message for this tick, or {} if there are no bots and nothing happened.
func build() -> Dictionary:
	var rows: Array = []
	for combatant: Combatant in _ctx.combatants.all():
		if not _ctx.roster.is_bot(combatant.id) or rows.size() >= NetProtocol.MAX_BOTS:
			continue
		var out: bool = combatant.status == Combatant.Status.OUT
		rows.append(
			NetRows.bot_row(
				combatant.id,
				combatant.global_position,
				combatant.rotation.y,
				combatant.intent.look_pitch,
				NetProtocol.flags(combatant.mover.is_crouching, combatant.mover.is_sprinting, out)
			)
		)
	if rows.is_empty() and not has_news():
		return {}
	# Tags and returns matter more than the cap, so they are split over ticks, never dropped.
	var message: Dictionary = NetProtocol.bots(
		rows,
		_shots,
		_take(_tags, NetProtocol.MAX_BOT_EVENTS),
		_take(_back_ins, NetProtocol.MAX_BOT_EVENTS)
	)
	_shots = []
	return message


func _take(list: Array, limit: int) -> Array:
	var taken: Array = list.slice(0, limit)
	for index: int in taken.size():
		list.pop_front()
	return taken
