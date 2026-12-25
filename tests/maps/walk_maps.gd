extends Node3D
## Walks a real body (the bots' own Mover and Navigator) from each base to every
## defend point, around every patrol route and to the enemy base, on every map.
##   tools/validate_maps.sh walk=1 [map=key]
## Catches what the validator can't: a ramp lip a capsule won't ride over, a gap
## the mesh says is open but a body jams in. Exits 1 if any walker fails to arrive.

const Kit := preload("res://tests/maps/map_kit.gd")
const WALK_SPEED_SCALE := 0.9
const ARRIVE_FLAT := 1.0
const ARRIVE_HEIGHT := 1.2
const SLACK_SECONDS := 6.0
const SECONDS_PER_METRE := 0.5

var _walkers: Array[Dictionary] = []
var _failures: int = 0
var _walked: int = 0


func _ready() -> void:
	var args: Dictionary[String, String] = Kit.arguments()
	for info: MapInfo in Kit.infos(args):
		await _walk_map(info)
	print(
		(
			"[walk] %s: %d legs walked, %d failed"
			% ["PASS" if _failures == 0 else "FAILED", _walked, _failures]
		)
	)
	get_tree().quit(0 if _failures == 0 else 1)


func _walk_map(info: MapInfo) -> void:
	var map: Node = await Kit.mount(self, info.scene_path)
	if map == null:
		_failures += 1
		print("[walk] %s: could not load" % info.key)
		return
	var contract: MapContract = MapContract.from_map(map, 2)
	if contract.is_derived():
		print("[walk] %s: no team markers, skipped" % info.key)
	else:
		for team_id: int in 2:
			_add_team_walkers(String(info.key), contract, team_id)
	var free: Array[Vector3] = contract.free_spawns()
	for index: int in range(1, free.size()):
		_add_walker("%s free spawn 1 > %d" % [info.key, index + 1], free[0], [free[index]])
	while not _walkers.is_empty():
		await get_tree().physics_frame
		_step_walkers(get_physics_process_delta_time())
	await Kit.unmount(self, map)


func _add_team_walkers(key: String, contract: MapContract, team_id: int) -> void:
	var spawns: Array[Transform3D] = contract.base_spawns(team_id)
	var index: int = 0
	for post: DefendPoint in contract.defend_points(team_id):
		var start: Vector3 = spawns[index % spawns.size()].origin
		index += 1
		_add_walker(
			"%s team %d > post %s" % [key, team_id, post.name], start, [post.global_position]
		)
	var routes: Array[PackedVector3Array] = contract.patrol_routes(team_id)
	for route_index: int in routes.size():
		var stops: Array[Vector3] = []
		stops.assign(routes[route_index])
		stops.append(stops[0])
		_add_walker(
			"%s team %d route %d" % [key, team_id, route_index + 1],
			spawns[route_index % spawns.size()].origin,
			stops
		)
	_add_walker(
		"%s team %d > enemy base" % [key, team_id],
		spawns[0].origin,
		[contract.enemy_base_position(team_id)]
	)
	_add_walker(
		"%s team %d enemy base > home spawn" % [key, team_id],
		contract.enemy_base_position(team_id),
		[spawns[spawns.size() - 1].origin]
	)


func _add_walker(label: String, start: Vector3, goals: Array[Vector3]) -> void:
	var body := CharacterBody3D.new()
	body.collision_layer = 0
	body.collision_mask = PhysicsLayers.WORLD
	var shape_node := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = Mover.STAND_HEIGHT
	shape_node.shape = capsule
	shape_node.position.y = Mover.STAND_HEIGHT * 0.5
	body.add_child(shape_node)
	var agent := NavigationAgent3D.new()
	agent.path_height_offset = 0.1
	body.add_child(agent)
	var mover := Mover.new()
	body.add_child(mover)
	var navigator := Navigator.new()
	body.add_child(navigator)
	add_child(body)
	body.global_position = start
	mover.bind(body, shape_node)
	mover.speed_scale = WALK_SPEED_SCALE
	navigator.bind(body, agent)
	(
		_walkers
		. append(
			{
				"label": label,
				"body": body,
				"mover": mover,
				"navigator": navigator,
				"goals": goals,
				"leg": 0,
				"left": _allowance(start, goals[0]),
				"intent": CombatantIntent.new(),
			}
		)
	)


func _allowance(from: Vector3, to: Vector3) -> float:
	var path: PackedVector3Array = NavigationServer3D.map_get_path(
		get_world_3d().navigation_map, from, to, true
	)
	var length: float = from.distance_to(to)
	for index: int in range(1, path.size()):
		length += path[index].distance_to(path[index - 1])
	return SLACK_SECONDS + length * SECONDS_PER_METRE


func _step_walkers(delta: float) -> void:
	for index: int in range(_walkers.size() - 1, -1, -1):
		if _step_walker(_walkers[index], delta):
			(_walkers[index]["body"] as CharacterBody3D).queue_free()
			_walkers.remove_at(index)


## Moves one walker a frame. Returns true when it has finished or given up.
func _step_walker(walker: Dictionary, delta: float) -> bool:
	var body: CharacterBody3D = walker["body"]
	var goals: Array[Vector3] = walker["goals"]
	var leg: int = walker["leg"]
	var goal: Vector3 = goals[leg]
	var intent: CombatantIntent = walker["intent"]
	(walker["navigator"] as Navigator).go_to(goal)
	(walker["navigator"] as Navigator).steer(intent, delta)
	(walker["mover"] as Mover).step(intent, delta)
	walker["left"] = float(walker["left"]) - delta
	var offset: Vector3 = body.global_position - goal
	var flat: float = Vector2(offset.x, offset.z).length()
	if flat <= ARRIVE_FLAT and absf(offset.y) <= ARRIVE_HEIGHT:
		_walked += 1
		if leg + 1 >= goals.size():
			return true
		walker["leg"] = leg + 1
		walker["left"] = _allowance(body.global_position, goals[leg + 1])
		return false
	if float(walker["left"]) > 0.0:
		return false
	_failures += 1
	print(
		(
			"[walk] FAIL %s: leg %d stopped at %s, %.1f m short of %s"
			% [
				walker["label"],
				leg + 1,
				body.global_position.snapped(Vector3.ONE * 0.1),
				flat,
				goal.snapped(Vector3.ONE * 0.1)
			]
		)
	)
	return true
