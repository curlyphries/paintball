class_name ProjectileService
extends Node3D
## The only thing that creates paintballs. They are plain data moved by ray casts and
## drawn with one MultiMesh, so a hundred in the air cost about the same as ten.

const MAX_SHOTS := 220
## Long enough for the slowest lobbed ball to come down at the end of its range.
const LIFETIME := 6.0
## Past its marker's range a ball is spent: it falls this much harder and its forward
## speed dies away over about this many metres, so it dives into the ground just beyond.
const SPENT_DROP := 40.0
const SPENT_METRES := 5.0
## How wide a paintball is drawn, in metres. Bigger than a real one so it can be followed.
const BALL_WIDTH := 0.18
## The tail trails this many seconds of flight behind the ball: two physics steps, so a
## fast ball reads as an unbroken streak and a lobbed one shows which way its arc is bending.
const TAIL_SECONDS := 2.0 / 60.0
## A ball is never drawn smaller than this share of the screen's height, however far off it
## is, so a long shot can be followed all the way along its arc.
const FAR_BALL_SHARE := 0.0075
## A ball starts small and reaches full size after this long, so the shooter's own shot
## does not flash across their view as it leaves.
const GROW_SECONDS := 0.07
const START_SIZE := 0.3
## Shots are worked out from the eye but drawn leaving the marker. The picture slides onto
## the true path over this long.
const MUZZLE_SECONDS := 0.12
## Bodies in this group stop a paintball without being painted: walls nobody can see.
const UNSEEN_GROUP := &"unseen"
const BALL_SHADER: Shader = preload("res://assets/shaders/paintball.gdshader")

var _ctx: MatchContext
var _shots: Array[Dictionary] = []
var _mesh: MultiMesh


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	_mesh = MultiMesh.new()
	_mesh.transform_format = MultiMesh.TRANSFORM_3D
	_mesh.use_colors = true
	# The custom value carries each ball's tail length to the shader.
	_mesh.use_custom_data = true
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 8
	ball.rings = 4
	var material := ShaderMaterial.new()
	material.shader = BALL_SHADER
	ball.material = material
	_mesh.mesh = ball
	_mesh.instance_count = MAX_SHOTS
	_mesh.visible_instance_count = 0
	var instance := MultiMeshInstance3D.new()
	instance.name = "Paintballs"
	# Slots get reused for different paintballs, so never blend a slot between frames.
	instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	instance.multimesh = _mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The balls move all over the map, so never let the engine cull the batch.
	instance.custom_aabb = AABB(Vector3(-500, -50, -500), Vector3(1000, 200, 1000))
	add_child(instance)


func fire(shooter_id: int, def: WeaponDef, origin: Vector3, directions: PackedVector3Array) -> void:
	var color: Color = _ctx.paint_color_for(shooter_id, def)
	var shooter: Combatant = _ctx.combatants.find(shooter_id)
	var from_marker: Vector3 = Vector3.ZERO
	if shooter != null and shooter.weapon_mount.is_inside_tree():
		from_marker = shooter.weapon_mount.muzzle_position() - origin
	for index: int in directions.size():
		if _shots.size() >= MAX_SHOTS:
			_shots.pop_front()
		(
			_shots
			. append(
				{
					"shooter": shooter_id,
					"position": origin,
					"velocity": directions[index] * def.muzzle_speed,
					"color": color,
					"age": 0.0,
					"from_marker": from_marker,
					"def": def,
					"flown": 0.0,
				}
			)
		)


func active_count() -> int:
	return _shots.size()


func clear() -> void:
	_shots.clear()
	_mesh.visible_instance_count = 0


func _physics_process(delta: float) -> void:
	if _ctx == null:
		return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var index: int = 0
	while index < _shots.size():
		if _advance(_shots[index], delta, space):
			index += 1
		else:
			_shots.remove_at(index)
	_draw()


## Moves one paintball. Returns false when it hit something or timed out.
func _advance(shot: Dictionary, delta: float, space: PhysicsDirectSpaceState3D) -> bool:
	shot["age"] += delta
	if shot["age"] > LIFETIME:
		return false
	var def: WeaponDef = shot["def"]
	var from: Vector3 = shot["position"]
	var velocity: Vector3 = Ballistics.velocity_after(shot["velocity"], def, delta)
	var to: Vector3 = from + Ballistics.travel(shot["velocity"], def, delta)
	if shot["flown"] > def.range_metres:
		velocity.y -= SPENT_DROP * delta
		var forward: float = Vector2(velocity.x, velocity.z).length() * delta
		var keep: float = maxf(1.0 - forward / SPENT_METRES, 0.0)
		velocity.x *= keep
		velocity.z *= keep
		to = from + velocity * delta
	shot["flown"] += from.distance_to(to)
	var query := PhysicsRayQueryParameters3D.create(
		from, to, PhysicsLayers.WORLD | PhysicsLayers.COMBATANT
	)
	var shooter: Combatant = _ctx.combatants.find(shot["shooter"])
	if shooter != null:
		query.exclude = [shooter.get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		shot["velocity"] = velocity
		shot["position"] = to
		return true
	# Only as far as what it struck counts as flown.
	shot["flown"] -= to.distance_to(hit["position"])
	_land(shot, hit)
	return false


## A paintball has struck something: tag who it hit, or leave its paint there.
func _land(shot: Dictionary, hit: Dictionary) -> void:
	var def: WeaponDef = shot["def"]
	var collider: Object = hit["collider"]
	var struck: Combatant = collider as Combatant
	if struck != null:
		_ctx.tags.report_hit(struck, shot["shooter"], hit["position"], def.key, shot["flown"])
	elif not (collider as Node).is_in_group(UNSEEN_GROUP):
		# The unseen wall above a boundary fence only stops the ball. It takes no paint.
		_ctx.paint.splat(hit["position"], hit["normal"], shot["color"], def.splat_scale)


func _draw() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	# Metres of width per metre of distance that fill the smallest share of the screen.
	var far_width: float = 0.0
	if camera != null and camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
		far_width = 2.0 * tan(deg_to_rad(camera.fov) * 0.5) * FAR_BALL_SHARE
	var drawn: int = 0
	for shot: Dictionary in _shots:
		var age: float = shot["age"]
		var velocity: Vector3 = shot["velocity"]
		var position: Vector3 = shot["position"]
		var from_marker: Vector3 = shot["from_marker"]
		var color: Color = shot["color"]
		var def: WeaponDef = shot["def"]
		position += from_marker * clampf(1.0 - age / MUZZLE_SECONDS, 0.0, 1.0)
		var width: float = BALL_WIDTH * def.ball_scale * clampf(age / GROW_SECONDS, START_SIZE, 1.0)
		if far_width > 0.0:
			width = maxf(width, far_width * camera.global_position.distance_to(position))
		var speed: float = velocity.length()
		var tail: float = speed * minf(TAIL_SECONDS, age) / width
		_mesh.set_instance_transform(drawn, Transform3D(_facing(velocity, speed) * width, position))
		_mesh.set_instance_color(drawn, color)
		_mesh.set_instance_custom_data(drawn, Color(tail, 0.0, 0.0, 0.0))
		drawn += 1
	_mesh.visible_instance_count = drawn


## A basis whose -Z points along the ball's flight.
func _facing(velocity: Vector3, speed: float) -> Basis:
	if speed < 0.01:
		return Basis.IDENTITY
	var forward: Vector3 = velocity / speed
	var up: Vector3 = Vector3.UP if absf(forward.y) < 0.99 else Vector3.RIGHT
	return Basis.looking_at(forward, up)
