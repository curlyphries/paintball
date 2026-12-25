class_name Mover
extends Node
## Turns an intent into movement for a Combatant: walk, sprint, crouch, jump, gravity.

const WALK_SPEED := 5.6
const SPRINT_SPEED := 8.5
const CROUCH_SPEED := 3.2
## Jump and gravity go up together: the jump is as high as it was, it just takes less time.
const JUMP_VELOCITY := 7.0
const GRAVITY := 23.0
const GROUND_ACCEL := 70.0
const GROUND_FRICTION := 60.0
const AIR_ACCEL := 20.0
## Crouching at a sprint turns into a slide: a burst of speed that bleeds off.
const SLIDE_SPEED := 11.5
const SLIDE_END_SPEED := 5.0
const SLIDE_SECONDS := 0.7
const SLIDE_MIN_ENTRY_SPEED := 7.0
const SLIDE_REST_SECONDS := 0.5
## Sprint and crouch pressed this close together are one press, whichever landed first.
## Pressed like that, a walk is fast enough: the sprint had no time to get going.
const SLIDE_TOGETHER_SECONDS := 0.2
const SLIDE_TOGETHER_ENTRY_SPEED := 4.5
## A jump pressed this long before landing still happens, and so does one pressed this
## long after running off an edge. Without them a jump a hair early or late is just lost.
const JUMP_BUFFER_SECONDS := 0.12
const COYOTE_SECONDS := 0.1
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.0
const PITCH_LIMIT := 1.2

## Multiplies every speed. Bots run a touch slower than people.
var speed_scale: float = 1.0
## Multiplies every speed again, for the marker in hand. Light markers run faster.
var marker_scale: float = 1.0
## Off for bodies that should never slide, such as bots holding a crouch at a post.
var can_slide: bool = true
var is_sprinting: bool = false
var is_crouching: bool = false
var is_sliding: bool = false

var _body: CharacterBody3D
var _shape: CapsuleShape3D
var _shape_node: CollisionShape3D
var _slide_left: float = 0.0
var _slide_rest: float = 0.0
var _slide_direction: Vector3 = Vector3.ZERO
var _press := SlidePress.new()
var _jump_wanted_left: float = 0.0
var _floor_grace_left: float = 0.0


func bind(body: CharacterBody3D, shape_node: CollisionShape3D) -> void:
	_body = body
	_shape_node = shape_node
	# Each body needs its own capsule or crouching one would shrink them all.
	_shape = (shape_node.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
	shape_node.shape = _shape


func step(intent: CombatantIntent, delta: float) -> void:
	_body.rotation.y = intent.look_yaw
	var on_floor: bool = _body.is_on_floor()
	_update_slide(intent, on_floor, delta)
	set_crouch(intent.crouch or is_sliding)
	is_sprinting = intent.sprint and not is_crouching and intent.move.y > 0.1

	if not on_floor:
		_body.velocity.y -= GRAVITY * delta
	if _wants_jump(intent, on_floor, delta):
		_body.velocity.y = JUMP_VELOCITY
	if is_sliding:
		_slide_step()
		return

	var wish: Vector2 = intent.move.limit_length(1.0)
	var direction: Vector3 = _body.global_transform.basis * Vector3(wish.x, 0.0, -wish.y)
	var target: Vector3 = direction * current_speed()
	var rate: float = AIR_ACCEL
	if on_floor:
		rate = GROUND_ACCEL if wish != Vector2.ZERO else GROUND_FRICTION
	_body.velocity.x = move_toward(_body.velocity.x, target.x, rate * delta)
	_body.velocity.z = move_toward(_body.velocity.z, target.z, rate * delta)
	_body.move_and_slide()


func current_speed() -> float:
	var scale: float = speed_scale * marker_scale
	if is_crouching:
		return CROUCH_SPEED * scale
	if is_sprinting:
		return SPRINT_SPEED * scale
	return WALK_SPEED * scale


## True on the frame a jump should start: a press that is still fresh, with the floor
## underfoot or only just left behind.
func _wants_jump(intent: CombatantIntent, on_floor: bool, delta: float) -> bool:
	_jump_wanted_left = JUMP_BUFFER_SECONDS if intent.jump else _jump_wanted_left - delta
	_floor_grace_left = COYOTE_SECONDS if on_floor else _floor_grace_left - delta
	if _jump_wanted_left <= 0.0 or _floor_grace_left <= 0.0:
		return false
	_jump_wanted_left = 0.0
	_floor_grace_left = 0.0
	return true


## Starts a slide when the player asks for one, and ends it when it runs out, the player
## lets go of crouch, jumps or leaves the ground.
func _update_slide(intent: CombatantIntent, on_floor: bool, delta: float) -> void:
	_slide_rest = maxf(_slide_rest - delta, 0.0)
	_press.note(intent.crouch, intent.sprint, horizontal_speed(), delta)
	if is_sliding:
		_slide_left -= delta
		if _slide_left <= 0.0 or not intent.crouch or intent.jump or not on_floor:
			_end_slide()
		return
	if can_slide and on_floor and _slide_rest <= 0.0 and _wants_slide(intent):
		is_sliding = true
		_slide_left = SLIDE_SECONDS
		_slide_direction = _heading(intent)


## True when the player asks for a slide: crouch pressed at a sprint, or sprint and crouch
## pressed together while running forward. Crouch-walking and then pressing sprint is not
## one: stand up first.
func _wants_slide(intent: CombatantIntent) -> bool:
	if not intent.crouch or not intent.sprint or intent.move.y <= 0.1:
		return false
	if _press.together(SLIDE_TOGETHER_SECONDS):
		var entry: float = _press.entry_speed(horizontal_speed())
		return entry >= SLIDE_TOGETHER_ENTRY_SPEED * speed_scale
	var fast_enough: bool = horizontal_speed() >= SLIDE_MIN_ENTRY_SPEED * speed_scale
	return _press.crouch_just_pressed() and is_sprinting and fast_enough


## The way the body is going along the ground, or the way it is being pushed if it has
## all but stopped.
func _heading(intent: CombatantIntent) -> Vector3:
	var going := Vector3(_body.velocity.x, 0.0, _body.velocity.z)
	if going.length() > 1.0:
		return going.normalized()
	var wish: Vector2 = intent.move.limit_length(1.0)
	return (_body.global_transform.basis * Vector3(wish.x, 0.0, -wish.y)).normalized()


func _slide_step() -> void:
	var done: float = 1.0 - clampf(_slide_left / SLIDE_SECONDS, 0.0, 1.0)
	var speed: float = lerpf(SLIDE_SPEED, SLIDE_END_SPEED, done) * speed_scale * marker_scale
	_body.velocity.x = _slide_direction.x * speed
	_body.velocity.z = _slide_direction.z * speed
	_body.move_and_slide()


func _end_slide() -> void:
	is_sliding = false
	_slide_left = 0.0
	_slide_rest = SLIDE_REST_SECONDS


func horizontal_speed() -> float:
	return Vector2(_body.velocity.x, _body.velocity.z).length()


func reset() -> void:
	_body.velocity = Vector3.ZERO
	is_sliding = false
	_slide_left = 0.0
	_slide_rest = 0.0
	_press.clear()
	_jump_wanted_left = 0.0
	_floor_grace_left = 0.0
	set_crouch(false)
	is_sprinting = false


## Crouches or stands, resizing the capsule. Standing is refused when there is no headroom.
func set_crouch(wanted: bool) -> void:
	if wanted == is_crouching:
		return
	if not wanted and not _has_headroom():
		return
	is_crouching = wanted
	var height: float = CROUCH_HEIGHT if wanted else STAND_HEIGHT
	_shape.height = height
	_shape_node.position.y = height * 0.5


func _has_headroom() -> bool:
	var from: Vector3 = _body.global_position + Vector3.UP * CROUCH_HEIGHT
	var to: Vector3 = _body.global_position + Vector3.UP * (STAND_HEIGHT + 0.05)
	var query := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD)
	return _body.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
