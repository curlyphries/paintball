class_name TagAuthority
extends RefCounted
## The one place that decides whether a paintball hit counts.
## Rule: whoever owns a body decides when it is out. This machine owns the local
## player, and the host owns every bot. For anyone else we wait to be told.

## Passed for metres when the paintball's flight is not known.
const UNKNOWN_METRES := -1.0

## The marker the tag being told about right now came from, or an empty name when nobody
## knows. Set before combatant_tagged goes out, for the listeners that need it.
var tag_marker: StringName = &""
## How far the tag being told about right now was made from, in metres: the paintball's
## flight when this machine saw it land, or how far off the shooter stands when the news
## came from another machine. Set like tag_marker.
var tag_metres: float = 0.0

var _ctx: MatchContext


func _init(ctx: MatchContext) -> void:
	_ctx = ctx


## A paintball from shooter_id touched victim on this machine. marker_key is the marker it
## was fired from, and metres is how far it flew. Returns true if the hit counted.
func report_hit(
	victim: Combatant,
	shooter_id: int,
	position: Vector3,
	marker_key: StringName = &"",
	metres: float = UNKNOWN_METRES
) -> bool:
	if not _counts(victim, shooter_id):
		return false
	_ctx.stats.record_shot_hit(shooter_id)
	if victim.is_locally_owned:
		apply_tag(victim.id, shooter_id, position, marker_key, metres)
	return true


## Takes a combatant out for real. Called for our own bodies, or when the owner tells us over the
## network.
func apply_tag(
	victim_id: int,
	shooter_id: int,
	position: Vector3,
	marker_key: StringName = &"",
	metres: float = UNKNOWN_METRES
) -> void:
	var victim: Combatant = _ctx.combatants.find(victim_id)
	if victim == null or not victim.is_in_play():
		return
	tag_marker = marker_key
	victim.tag_out(shooter_id, position)
	var shooter: Combatant = _ctx.combatants.find(shooter_id)
	tag_metres = maxf(metres, 0.0)
	if metres < 0.0 and shooter != null:
		# Word of the tag came without the paintball's flight (from another machine).
		tag_metres = shooter.global_position.distance_to(position)
	_ctx.stats.record_tag(victim_id, shooter_id, tag_metres)
	_ctx.rules.on_tagged(victim_id, shooter_id, marker_key)
	_ctx.events.combatant_tagged.emit(victim_id, shooter_id, position)


func _counts(victim: Combatant, shooter_id: int) -> bool:
	if not _ctx.is_playing() or not victim.is_in_play():
		return false
	if victim.is_protected():
		return false
	return _ctx.rules.can_tag(victim.id, shooter_id)
