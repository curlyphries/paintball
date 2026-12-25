class_name BotPerception
extends RefCounted
## What one bot can see, worked out a few times a second: range first, then the
## vision cone, then rays. It fills in a BotPercept for the states. BotHearing adds the ears.

## These are not in BotProfile: they are what the eyes cost and how noticing works,
## the same at every difficulty. How far, how wide and how fast a bot sees is in its
## profile. Where the sight points sit on a body is in BotPercept.
const TICK_SECONDS := 1.0 / 7.0
## Only this many enemies get ray-tested per look (three rays each at most), so the
## cost of looking stays the same however many are in view. BotLookQueue picks which.
const MAX_RAY_TARGETS := 2
## Somebody this close is noticed whichever way the bot faces.
const CLOSE_SENSE_RANGE := 2.5
## Noticing somebody at the edge of the cone takes this many times longer.
const EDGE_REACTION_MULT := 1.6
## A switch of target needs the new one to be this much nearer.
const TARGET_STICKINESS := 0.7
## Somebody the bot was just fighting is picked out again this much faster.
const KNOWN_REACTION_MULT := 0.4

var percept: BotPercept
## The ears. Kept apart because hearing runs off match events, not off looking.
var hearing := BotHearing.new()
## How many enemies the last look ray-tested. Never more than MAX_RAY_TARGETS.
var tested_last_look: int = 0

var _body: Combatant
var _ctx: MatchContext
var _profile: BotProfile
var _coordinator: TeamCoordinator
var _reaction: float = 0.7
var _timer: float = 0.0
## Seconds each enemy id has been in view.
var _noticed: Dictionary[int, float] = {}
var _parts: Dictionary[int, BotPercept.Part] = {}
## Seconds since each enemy id was last a spotted enemy.
var _spotted_ago: Dictionary[int, float] = {}
## Whose turn it is to be ray-tested.
var _queue := BotLookQueue.new()


func setup(
	body: Combatant,
	ctx: MatchContext,
	profile: BotProfile,
	coordinator: TeamCoordinator,
	reaction: float,
	p_percept: BotPercept
) -> void:
	_body = body
	_ctx = ctx
	_profile = profile
	_coordinator = coordinator
	_reaction = reaction
	percept = p_percept
	# Spread the bots out so they don't all look on the same frame.
	_timer = fmod(float(body.id) * 0.37, 1.0) * TICK_SECONDS
	hearing.setup(body, ctx, profile, coordinator, p_percept)


func teardown() -> void:
	hearing.teardown()
	_body = null


## Forgets everything, for when the bot is tagged or the round restarts.
func reset() -> void:
	percept.clear()
	_noticed.clear()
	_parts.clear()
	_spotted_ago.clear()
	_queue.reset()
	tested_last_look = 0
	hearing.reset()


func tick(delta: float) -> void:
	_age(delta)
	_drop_gone()
	_timer -= delta
	if _timer > 0.0:
		return
	_timer += TICK_SECONDS
	_look()
	hearing.listen_to_team()


func _age(delta: float) -> void:
	hearing.tick(delta)
	for id: int in _spotted_ago.keys():
		_spotted_ago[id] += delta
		if _spotted_ago[id] > _profile.memory_seconds:
			_spotted_ago.erase(id)
	if percept.has_last_known:
		percept.last_known_age += delta
		if percept.last_known_age > _profile.memory_seconds:
			percept.has_last_known = false


## Somebody tagged between two looks must not stay a target for even one frame.
func _drop_gone() -> void:
	if percept.best_target != null and not percept.sees_target():
		percept.best_target = null
	var index: int = 0
	while index < percept.visible_enemies.size():
		var enemy: Combatant = percept.visible_enemies[index]
		if is_instance_valid(enemy) and enemy.is_in_play():
			index += 1
		else:
			percept.visible_enemies.remove_at(index)


func _look() -> void:
	var space: PhysicsDirectSpaceState3D = _body.get_world_3d().direct_space_state
	var eye: Vector3 = _body.eye_position()
	var candidates: Array[Combatant] = _candidates()
	var tested: Array[Combatant] = _queue.pick(candidates, _test_first(), MAX_RAY_TARGETS)
	tested_last_look = tested.size()
	var in_view: Dictionary[int, bool] = {}
	var was_visible: Array[Combatant] = percept.visible_enemies.duplicate()
	percept.visible_enemies.clear()
	for enemy: Combatant in candidates:
		if not tested.has(enemy):
			# Not this one's turn for a ray. What its last test found still stands.
			in_view[enemy.id] = true
			if was_visible.has(enemy):
				percept.visible_enemies.append(enemy)
			continue
		var part: int = _clear_part(space, eye, enemy)
		if part >= 0:
			in_view[enemy.id] = true
			_see(enemy, part as BotPercept.Part, was_visible.has(enemy))
	_fade_unseen(in_view)
	_pick_target()


## A ray found this enemy. It counts as spotted once enough looks have found it to
## add up to the bot's reaction time, so somebody who has to wait a turn between
## looks takes longer to pick out than the one the bot is watching.
func _see(enemy: Combatant, part: BotPercept.Part, was_visible: bool) -> void:
	_noticed[enemy.id] = _noticed.get(enemy.id, 0.0) + TICK_SECONDS
	if _noticed[enemy.id] < _reaction_for(enemy):
		return
	_spotted_ago[enemy.id] = 0.0
	_parts[enemy.id] = part
	percept.visible_enemies.append(enemy)
	var delay: float = 0.0 if was_visible else _profile.callout_delay
	_coordinator.intel.report_enemy(_body.id, enemy.id, enemy.global_position, delay)


## Enemies a ray did not find, or who left the cone, slip out of mind.
func _fade_unseen(in_view: Dictionary[int, bool]) -> void:
	for id: int in _noticed.keys():
		if in_view.has(id):
			continue
		# Fade instead of forget, so a blink behind a post isn't a fresh start.
		_noticed[id] -= TICK_SECONDS * 2.0
		if _noticed[id] <= 0.0:
			_noticed.erase(id)
			_parts.erase(id)


## Who gets a ray before anybody else: whoever last shot at the bot, so it can shoot
## back, and failing that the enemy it is already fighting.
func _test_first() -> Array[int]:
	var first: Array[int] = []
	if percept.threat_id != BotPercept.NOBODY:
		first.append(percept.threat_id)
	if percept.best_target != null:
		first.append(percept.best_target.id)
	return first


## Every enemy in range and in the cone, nearest first.
func _candidates() -> Array[Combatant]:
	var found: Array[Combatant] = []
	var here: Vector3 = _body.global_position
	for enemy: Combatant in _ctx.combatants.enemies_of_team(_body.team_id):
		var distance: float = here.distance_to(enemy.global_position)
		if distance > _profile.sight_range:
			continue
		if distance > CLOSE_SENSE_RANGE and _angle_off_centre(enemy) > _half_cone():
			continue
		found.append(enemy)
	found.sort_custom(
		func(a: Combatant, b: Combatant) -> bool:
			var a_distance: float = here.distance_squared_to(a.global_position)
			return a_distance < here.distance_squared_to(b.global_position)
	)
	return found


## Which point on the enemy the bot has a clear line to, or -1 for none.
func _clear_part(space: PhysicsDirectSpaceState3D, eye: Vector3, enemy: Combatant) -> int:
	for part: BotPercept.Part in [BotPercept.Part.CHEST, BotPercept.Part.HIGH, BotPercept.Part.LOW]:
		var point: Vector3 = BotPercept.part_position(enemy, part)
		if BotRays.is_clear(space, eye, point):
			return part
	return -1


func _pick_target() -> void:
	var here: Vector3 = _body.global_position
	var nearest: Combatant = null
	var nearest_distance: float = INF
	for enemy: Combatant in percept.visible_enemies:
		var distance: float = here.distance_to(enemy.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = enemy
	var current: Combatant = percept.best_target
	var keep: bool = (
		current != null
		and percept.visible_enemies.has(current)
		and nearest_distance > here.distance_to(current.global_position) * TARGET_STICKINESS
	)
	if not keep:
		percept.best_target = nearest
	if percept.best_target != null:
		percept.target_part = _parts.get(percept.best_target.id, BotPercept.Part.CHEST)
		percept.set_last_known(percept.best_target.global_position)


func _half_cone() -> float:
	return deg_to_rad(_profile.vision_cone_deg) * 0.5


## Radians between where the bot faces and where the enemy is, flat on the ground.
func _angle_off_centre(enemy: Combatant) -> float:
	var wanted: float = Navigator.yaw_toward(_body.global_position, enemy.global_position)
	return absf(angle_difference(_body.rotation.y, wanted))


## Seconds an enemy must stay in view before it counts as spotted: longer out at the
## edge of the cone, shorter for somebody the bot was fighting a moment ago.
func _reaction_for(enemy: Combatant) -> float:
	var edge: float = clampf(_angle_off_centre(enemy) / maxf(_half_cone(), 0.01), 0.0, 1.0)
	var needed: float = _reaction * lerpf(1.0, EDGE_REACTION_MULT, edge)
	if _spotted_ago.has(enemy.id):
		needed *= KNOWN_REACTION_MULT
	return needed
