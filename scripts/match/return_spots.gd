class_name ReturnSpots
extends RefCounted
## Picks where a tagged body comes back in when it comes back "somewhere new", and says
## whether another machine's claim to have come back at a place is one this machine
## would have allowed.

## How many returns let go of each rule, by ReturnChooser.Level. The soak and pacing
## runs print it: nearly all of them should be at Level.EVERYTHING.
var relaxed_counts: Dictionary[int, int] = {}

var _ctx: MatchContext
var _chooser: ReturnChooser
var _places: Array[Vector3] = []
var _places_ready: bool = false
## Where each body was last tagged.
var _tagged_at: Dictionary[int, Vector3] = {}
## Places handed out a moment ago, how many seconds each stays taken, and who took it.
var _claims: Array[Vector3] = []
var _claim_left: Array[float] = []
var _claim_by: Array[int] = []
## Bodies this machine put back in a moment ago: id to the seconds that stays news.
var _own_returns: Dictionary[int, float] = {}


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	_chooser = ReturnChooser.new(ctx.return_rules())
	ctx.events.combatant_tagged.connect(_on_tagged)
	ctx.events.combatant_back_in.connect(_on_back_in)
	ctx.events.round_started.connect(_on_round_started)


## Call every physics frame: places handed out stop being taken after a moment.
func advance(delta: float) -> void:
	for index: int in range(_claims.size() - 1, -1, -1):
		_claim_left[index] -= delta
		if _claim_left[index] <= 0.0:
			_claims.remove_at(index)
			_claim_left.remove_at(index)
			_claim_by.remove_at(index)
	for id: int in _own_returns.keys():
		_own_returns[id] -= delta
		if _own_returns[id] <= 0.0:
			_own_returns.erase(id)


## Every place a body could come back at on this map, each one on the floor.
func places() -> Array[Vector3]:
	if not _places_ready:
		_read_places()
	return _places


## Where this body comes back in, facing the way it will want to go. Never fails: a map
## with no places at all hands back a spawn spot.
func pick(combatant: Combatant) -> Transform3D:
	var scene: ReturnScene = scene_for(combatant)
	var index: int = _chooser.pick(scene, _ctx.rng)
	if index < 0:
		return Spawner.pick_spawn(_ctx, combatant)
	relaxed_counts[_chooser.relaxed] = relaxed_counts.get(_chooser.relaxed, 0) + 1
	var origin: Vector3 = scene.places[index]
	if _chooser.relaxed >= ReturnChooser.Level.TAKEN:
		origin = Spawner.step_aside(_ctx, origin)
	_claim(origin, combatant.id)
	_own_returns[combatant.id] = _ctx.return_rules().claim_seconds
	var away: float = Navigator.yaw_toward(origin, _ctx.map.middle())
	var yaw: float = Spawner.facing_toward(_ctx, origin, _goal_for(combatant), away)
	return Transform3D(Basis(Vector3.UP, yaw), origin)


## The field as the chooser needs it for this body, right now.
func scene_for(combatant: Combatant) -> ReturnScene:
	var scene := ReturnScene.new()
	scene.places = places()
	var eyes: Array[Vector3] = []
	for body: Combatant in _ctx.combatants.in_play():
		scene.taken.append(body.global_position)
		if body.id != combatant.id and _ctx.roster.are_enemies(combatant.id, body.id):
			scene.enemies.append(body.global_position)
			eyes.append(body.eye_position())
	# A place an enemy was given a moment ago has an enemy on it, or will in a blink: it
	# counts as one, so two sides coming back together are kept a safe distance apart.
	for index: int in _claims.size():
		scene.taken.append(_claims[index])
		var by: int = _claim_by[index]
		if by != combatant.id and _ctx.roster.are_enemies(combatant.id, by):
			scene.enemies.append(_claims[index])
			eyes.append(_claims[index] + Vector3.UP * Combatant.EYE_HEIGHT_STAND)
	scene.tag_spot = _tagged_at.get(combatant.id, Vector3.INF)
	_bar_bases(scene, combatant.team_id)
	scene.sees = _sees.bind(eyes)
	return scene


## Why this machine does not believe a body came back in at a place, or "" if it does.
## The place has to be one of the map's, give or take a step, and outside the other team's
## base. Where the enemies stand is not checked: two machines never see that in quite the
## same way, and an honest return must never be refused.
func problem_with(combatant: Combatant, position: Vector3) -> String:
	var rules: ReturnRules = _ctx.return_rules()
	var nearest: float = INF
	for place: Vector3 in places():
		nearest = minf(nearest, place.distance_to(position))
	if not places().is_empty() and nearest > rules.claim_slack:
		return "%.1f m from anywhere a body comes back in" % nearest
	return barred_problem(combatant, position)


## The same where this body comes back at its own base: it has to be on one of the base's
## spawn spots, give or take a step.
func base_problem(combatant: Combatant, position: Vector3) -> String:
	var spots: Array[Transform3D] = _ctx.map.base_spawns(combatant.team_id)
	var nearest: float = INF
	for spot: Transform3D in spots:
		nearest = minf(nearest, spot.origin.distance_to(position))
	if spots.is_empty() or nearest <= _ctx.return_rules().claim_slack:
		return ""
	return "%.1f m from its own base's spawn spots" % nearest


## The same, for the other team's base only.
func barred_problem(combatant: Combatant, position: Vector3) -> String:
	var scene := ReturnScene.new()
	_bar_bases(scene, combatant.team_id)
	if scene.is_barred(position, _ctx.return_rules().claim_slack):
		return "inside the other team's base"
	return ""


## Bars the other team's base on the scene. Both the machine that picks a place and the
## ones that check it use this. Does nothing where everyone is on their own: with no
## sides there is no base that is somebody else's.
func _bar_bases(scene: ReturnScene, team_id: int) -> void:
	if _ctx.map == null or _ctx.config == null or not _ctx.config.is_team_mode():
		return
	var margin: float = _ctx.return_rules().base_margin
	for other: int in _ctx.map.base_team_ids():
		if other != team_id:
			scene.bar(_ctx.map.base_position(other), _ctx.map.base_radius(other) + margin)


func _read_places() -> void:
	if _ctx.map == null or _ctx.world == null or not _ctx.world.is_inside_tree():
		return
	var marked: Array[Vector3] = ReturnPlaces.marked(_ctx.map)
	var spacing: float = _ctx.return_rules().place_spacing
	var world: World3D = _ctx.world.get_world_3d()
	if NavigationServer3D.map_get_iteration_id(world.navigation_map) == 0:
		# No walkable floor has been worked out (a test with a bare field): take the
		# places as the map marks them. A real match waits for the floor before it starts.
		_places = ReturnPlaces.spaced(marked, spacing)
		return
	_places_ready = true
	_places = ReturnPlaces.on_floor(
		marked, world.navigation_map, _anchor(), spacing, world.direct_space_state
	)
	if _places.is_empty() and not marked.is_empty():
		# Better a place that may be a little off the floor than no place at all.
		push_warning("ReturnSpots: none of this map's places is on its walkable floor")
		_places = ReturnPlaces.spaced(marked, spacing)


## Somewhere everybody can walk to: the first team's base, or the middle of the map.
func _anchor() -> Vector3:
	var ids: Array[int] = _ctx.map.base_team_ids()
	return _ctx.map.base_position(ids[0]) if not ids.is_empty() else _ctx.map.middle()


## Where a body that has just come back will want to go: the other team's end.
func _goal_for(combatant: Combatant) -> Vector3:
	if _ctx.config.is_team_mode() and _ctx.map.has_base(combatant.team_id):
		return _ctx.map.enemy_base_position(combatant.team_id)
	return _ctx.map.middle()


## True if the enemy whose eyes are at this place in the list has a clear line to the
## head or the chest of a body standing at a place.
func _sees(enemy: int, place: Vector3, eyes: Array[Vector3]) -> bool:
	var space: PhysicsDirectSpaceState3D = _ctx.world.get_world_3d().direct_space_state
	if space == null:
		return false
	var heights: Array[float] = [Combatant.EYE_HEIGHT_STAND, _ctx.return_rules().sight_height]
	for height: float in heights:
		var query := PhysicsRayQueryParameters3D.create(
			eyes[enemy], place + Vector3.UP * height, PhysicsLayers.WORLD
		)
		if space.intersect_ray(query).is_empty():
			return true
	return false


func _claim(place: Vector3, by: int) -> void:
	_claims.append(place)
	_claim_left.append(_ctx.return_rules().claim_seconds)
	_claim_by.append(by)


func _on_tagged(victim_id: int, _shooter_id: int, _position: Vector3) -> void:
	var victim: Combatant = _ctx.combatants.find(victim_id)
	if victim != null:
		_tagged_at[victim_id] = victim.global_position


## Somebody came back in. Their place is taken for a moment. If another machine put its
## body on the place this machine had just given one of its own, the one with the higher
## id steps to the side: both machines work that out the same way, so only one moves.
func _on_back_in(id: int, position: Vector3) -> void:
	var gap: float = _ctx.return_rules().crowd_distance
	for own_id: int in _own_returns:
		var body: Combatant = _ctx.combatants.find(own_id)
		if own_id == id or own_id < id or body == null or not body.is_locally_owned:
			continue
		if body.is_in_play() and body.global_position.distance_to(position) < gap:
			body.teleport(Spawner.step_aside(_ctx, body.global_position), body.rotation.y)
	_claim(position, id)


func _on_round_started(_number: int) -> void:
	_claims.clear()
	_claim_left.clear()
	_claim_by.clear()
	_own_returns.clear()
	_tagged_at.clear()
