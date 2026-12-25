class_name PacingTally
extends RefCounted
## The extra counts the pacing run prints: which side got the tags, how near the middle
## they happened, which markers got them, how the rounds ended and how much of their time
## the post-holding bots spent at a post.

## A tag this near the line halfway between the bases counts as "in the middle".
const MIDDLE_BAND := 20.0
## A round that ran to within this of its clock was ended by the clock.
const CLOCK_SLACK := 0.5
## A body this far above its own base is upstairs: a tower, a roof, a high post.
const UPSTAIRS_HEIGHT := 1.5

var tags_by_team: Dictionary[int, int] = {}
var middle_tags: int = 0
var placed_tags: int = 0
var shots_by_marker: Dictionary[StringName, int] = {}
var tags_by_marker: Dictionary[StringName, int] = {}
## How far off each marker's tags were made, in metres, one entry a tag. Says whether
## a bot is using its marker at the range it was built for.
var tag_distances_by_marker: Dictionary[StringName, PackedFloat32Array] = {}
var rounds: int = 0
var clocked_rounds: int = 0
## Seconds bots whose job is to hold a post were in play, and were waiting at their spot.
var holder_seconds: float = 0.0
var holder_post_seconds: float = 0.0
var in_play_seconds: float = 0.0
var upstairs_seconds: float = 0.0

var _ctx: MatchContext
var _round_time: float = 0.0


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	ctx.events.round_started.connect(_on_round_started)
	ctx.events.round_ended.connect(_on_round_ended)
	for team_id: int in ctx.roster.team_ids():
		tags_by_team[team_id] = 0


## Call every physics frame while the match is being played.
func advance(delta: float) -> void:
	_round_time += delta
	for combatant: Combatant in _ctx.combatants.all():
		if not combatant.is_in_play():
			continue
		in_play_seconds += delta
		var base: Vector3 = _ctx.map.base_position(combatant.team_id)
		if combatant.global_position.y - base.y > UPSTAIRS_HEIGHT:
			upstairs_seconds += delta
		var bot: BotBrain = combatant.brain as BotBrain
		if bot == null or not (bot.debug_role() in ["Defender", "Overwatch"]):
			continue
		holder_seconds += delta
		if bot.debug_at_post():
			holder_post_seconds += delta


func on_shot(shooter_id: int, balls: int) -> void:
	var key: StringName = _marker_of(shooter_id)
	shots_by_marker[key] = shots_by_marker.get(key, 0) + balls


func on_tagged(victim: Combatant, shooter: Combatant) -> void:
	tags_by_team[shooter.team_id] = tags_by_team.get(shooter.team_id, 0) + 1
	var key: StringName = _marker_of(shooter.id)
	tags_by_marker[key] = tags_by_marker.get(key, 0) + 1
	var distances: PackedFloat32Array = tag_distances_by_marker.get(key, PackedFloat32Array())
	distances.append(victim.global_position.distance_to(shooter.global_position))
	tag_distances_by_marker[key] = distances
	var bases: Array[Vector3] = _ctx.map.base_positions()
	if bases.size() != 2:
		return
	# How far the tagged body was from the line halfway between the two bases.
	var axis := Vector3(bases[1].x - bases[0].x, 0.0, bases[1].z - bases[0].z)
	var from_middle: Vector3 = victim.global_position - (bases[0] + bases[1]) * 0.5
	placed_tags += 1
	if absf(from_middle.dot(axis.normalized())) <= MIDDLE_BAND:
		middle_tags += 1


## "Red 48% | Blue 52%": each side's share of the tags.
func share_line() -> String:
	var total: int = 0
	for team_id: int in tags_by_team:
		total += tags_by_team[team_id]
	var parts: PackedStringArray = []
	for team_id: int in tags_by_team:
		var share: float = 100.0 * float(tags_by_team[team_id]) / maxf(float(total), 1.0)
		parts.append(
			"%s %d (%d%%)" % [_ctx.roster.team_name(team_id), tags_by_team[team_id], share]
		)
	return " | ".join(parts)


## "smg 410/9 (46) 14m": balls fired, tags, balls per tag and the middle tag distance
## for each marker.
func marker_line() -> String:
	var parts: PackedStringArray = []
	for key: StringName in shots_by_marker:
		var tags: int = tags_by_marker.get(key, 0)
		var per_tag: String = "-" if tags == 0 else "%d" % int(float(shots_by_marker[key]) / tags)
		parts.append(
			"%s %d/%d (%s) %s" % [key, shots_by_marker[key], tags, per_tag, _middle_distance(key)]
		)
	return ", ".join(parts)


## "14m": the middle one of a marker's tag distances, or "-" if it made no tags.
func _middle_distance(key: StringName) -> String:
	var distances: Array[float] = []
	distances.assign(tag_distances_by_marker.get(key, PackedFloat32Array()))
	if distances.is_empty():
		return "-"
	distances.sort()
	@warning_ignore("integer_division")
	return "%dm" % int(round(distances[distances.size() / 2]))


func percent(part: float, whole: float) -> int:
	return int(round(100.0 * part / maxf(whole, 0.001)))


func _marker_of(id: int) -> StringName:
	var body: Combatant = _ctx.combatants.find(id)
	if body == null or body.weapon_mount.current == null:
		return &"?"
	return body.weapon_mount.current.key


func _on_round_started(_number: int) -> void:
	_round_time = 0.0


func _on_round_ended(_result: int) -> void:
	rounds += 1
	var limit: float = float(_ctx.config.round_seconds)
	if limit > 0.0 and _round_time >= limit - CLOCK_SLACK:
		clocked_rounds += 1
