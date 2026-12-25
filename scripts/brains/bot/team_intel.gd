class_name TeamIntel
extends RefCounted
## What one team knows about the other side: enemies its bots have called out and
## shots they have heard. It also makes sure only one bot at a time goes to help.

const NOBODY := -1
const NO_POSITION := Vector3.INF
## A sighting older than this is no use to anyone.
const SIGHTING_SECONDS := 4.0
const NOISE_SECONDS := 4.0
## Shots this close together count as the same noise.
const NOISE_MERGE_DISTANCE := 12.0
## Only a few bots at a time leave their jobs to help. This is how long that job lasts.
const HELPER_SECONDS := 8.0

## How many bots may be off helping at once. The team's captain sets it from the difficulty.
var max_helpers: int = 1

var _now: float = 0.0
var _sightings: Dictionary[int, TeamSighting] = {}
var _noises: Array[TeamNoise] = []
var _last_enemy_position: Vector3 = NO_POSITION
var _last_report_at: float = -1.0
## Each bot that is off helping, and the team time its turn ends.
var _helpers: Dictionary[int, float] = {}


func advance(delta: float) -> void:
	_now += delta
	_drop_stale()


## A new round: nothing is known about the other side any more.
func clear() -> void:
	_last_enemy_position = NO_POSITION
	_last_report_at = -1.0
	_sightings.clear()
	_noises.clear()
	_helpers.clear()


## A bot spotted an enemy. Teammates hear about it after delay seconds.
func report_enemy(reporter_id: int, enemy_id: int, position: Vector3, delay: float) -> void:
	_last_enemy_position = position
	_last_report_at = _now
	var sighting: TeamSighting = _sightings.get(enemy_id, null)
	if sighting == null:
		sighting = TeamSighting.new()
		sighting.reporter_id = reporter_id
		sighting.reveal_at = _now + delay
		_sightings[enemy_id] = sighting
	sighting.position = position
	sighting.seen_at = _now


## The nearest sighting a teammate called out that nobody is answering yet, or NO_POSITION.
func take_callout(bot_id: int, from: Vector3, max_distance: float) -> Vector3:
	var best: TeamSighting = null
	var best_distance: float = max_distance
	for enemy_id: int in _sightings:
		var sighting: TeamSighting = _sightings[enemy_id]
		if sighting.reporter_id == bot_id or _now < sighting.reveal_at:
			continue
		if sighting.responder_id != NOBODY and sighting.responder_id != bot_id:
			continue
		var distance: float = from.distance_to(sighting.position)
		if distance <= best_distance:
			best_distance = distance
			best = sighting
	if best == null or not _may_help(bot_id):
		return NO_POSITION
	best.responder_id = bot_id
	return best.position


## Where the enemies are that this bot knows of right now: every sighting still fresh
## that it made itself or has been told about, and where the shots the team has just
## heard came from.
func known_positions(bot_id: int) -> PackedVector3Array:
	var positions := PackedVector3Array()
	for enemy_id: int in _sightings:
		var sighting: TeamSighting = _sightings[enemy_id]
		if sighting.reporter_id == bot_id or _now >= sighting.reveal_at:
			positions.append(sighting.position)
	for noise: TeamNoise in _noises:
		positions.append(noise.latest_origin)
	return positions


## Where the team last saw any enemy, or NO_POSITION.
func last_enemy_position() -> Vector3:
	return _last_enemy_position


## Team time of the newest sighting, or -1 if there has been none.
func last_report_at() -> float:
	return _last_report_at


func now() -> float:
	return _now


## A bot heard a shot. The nearest bot that offers gets to go and look.
func offer_noise(bot_id: int, position: Vector3, distance: float) -> void:
	for noise: TeamNoise in _noises:
		if noise.position.distance_to(position) > NOISE_MERGE_DISTANCE:
			continue
		noise.heard_at = _now
		noise.latest_origin = position
		if noise.investigator_id == NOBODY and distance < noise.best_distance:
			noise.best_bot_id = bot_id
			noise.best_distance = distance
			noise.position = position
		return
	var fresh := TeamNoise.new()
	fresh.position = position
	fresh.latest_origin = position
	fresh.heard_at = _now
	fresh.best_bot_id = bot_id
	fresh.best_distance = distance
	_noises.append(fresh)


## The noise this bot won, or NO_POSITION. Each noise goes to one bot only.
func take_noise(bot_id: int) -> Vector3:
	for noise: TeamNoise in _noises:
		if noise.investigator_id == NOBODY and noise.best_bot_id == bot_id and _may_help(bot_id):
			noise.investigator_id = bot_id
			return noise.position
	return NO_POSITION


## Only a few bots at a time drop what they are doing to help, so a single shot doesn't
## pull the whole team into one corner.
func _may_help(bot_id: int) -> bool:
	for helper_id: int in _helpers.keys():
		if _now >= _helpers[helper_id]:
			_helpers.erase(helper_id)
	if not _helpers.has(bot_id) and _helpers.size() >= max_helpers:
		return false
	_helpers[bot_id] = _now + HELPER_SECONDS
	return true


func _drop_stale() -> void:
	for enemy_id: int in _sightings.keys():
		if _now - _sightings[enemy_id].seen_at > SIGHTING_SECONDS:
			_sightings.erase(enemy_id)
	var index: int = 0
	while index < _noises.size():
		if _now - _noises[index].heard_at > NOISE_SECONDS:
			_noises.remove_at(index)
		else:
			index += 1
