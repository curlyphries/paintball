extends GutTest
## Mover: how fast a body gets around, the slide and how markers change the pace.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const ME := 1
const SETTLE_FRAMES := 45

var _field: RefCounted
var _body: Combatant
var _brain: PuppetBrain


## Does whatever the test last wrote into it.
class PuppetBrain:
	extends Brain
	var move := Vector2.ZERO
	var sprint: bool = false
	var crouch: bool = false
	var jump: bool = false

	func think(_delta: float, intent: CombatantIntent) -> void:
		intent.move = move
		intent.sprint = sprint
		intent.crouch = crouch
		intent.jump = jump
		jump = false


func before_each() -> void:
	_field = FieldKit.new(self)
	_field.add_floor()
	_body = _field.add_body(ME, FieldKit.RED, Vector3(0.0, 0.05, 0.0), false)
	_brain = PuppetBrain.new()
	_body.set_brain(_brain)


func after_each() -> void:
	_field.close()


func test_a_sprint_is_faster_than_a_walk_and_both_reach_their_speed_quickly() -> void:
	# Land first: the body starts a hair above the floor and speeds up slower in the air.
	await wait_physics_frames(SETTLE_FRAMES)
	_brain.move = Vector2(0.0, 1.0)
	await wait_physics_frames(12)
	assert_almost_eq(_body.mover.horizontal_speed(), Mover.WALK_SPEED, 0.2, "up to speed in 0.2 s")
	_brain.sprint = true
	await wait_physics_frames(12)
	assert_almost_eq(_body.mover.horizontal_speed(), Mover.SPRINT_SPEED, 0.2)
	assert_gt(Mover.SPRINT_SPEED, Mover.WALK_SPEED * 1.4)


func test_a_light_marker_runs_faster_than_a_heavy_one() -> void:
	var smg: WeaponDef = _field.marker(&"smg")
	var sniper: WeaponDef = _field.marker(&"sniper")
	assert_gt(smg.move_scale, sniper.move_scale)
	_brain.move = Vector2(0.0, 1.0)
	_brain.sprint = true
	_body.weapon_mount.set_loadout([smg], &"smg")
	await wait_physics_frames(SETTLE_FRAMES)
	var light: float = _body.mover.horizontal_speed()
	_body.weapon_mount.set_loadout([sniper], &"sniper")
	await wait_physics_frames(SETTLE_FRAMES)
	var heavy: float = _body.mover.horizontal_speed()
	assert_almost_eq(light, Mover.SPRINT_SPEED * smg.move_scale, 0.2)
	assert_almost_eq(heavy, Mover.SPRINT_SPEED * sniper.move_scale, 0.2)


func test_crouching_at_a_sprint_starts_a_slide_that_beats_the_sprint() -> void:
	await _sprint()
	_brain.crouch = true
	await wait_physics_frames(3)
	assert_true(_body.mover.is_sliding)
	assert_true(_body.mover.is_crouching, "a slide is low")
	assert_gt(_body.mover.horizontal_speed(), Mover.SPRINT_SPEED)


func test_a_slide_runs_out_and_leaves_you_crouched() -> void:
	await _sprint()
	_brain.crouch = true
	await wait_physics_frames(int(Mover.SLIDE_SECONDS * 60.0) + 20)
	assert_false(_body.mover.is_sliding)
	assert_true(_body.mover.is_crouching)
	assert_lt(_body.mover.horizontal_speed(), Mover.WALK_SPEED)


func test_letting_go_of_crouch_ends_the_slide() -> void:
	await _sprint()
	_brain.crouch = true
	await wait_physics_frames(6)
	_brain.crouch = false
	await wait_physics_frames(3)
	assert_false(_body.mover.is_sliding)
	assert_false(_body.mover.is_crouching)


func test_a_walk_does_not_slide() -> void:
	_brain.move = Vector2(0.0, 1.0)
	await wait_physics_frames(SETTLE_FRAMES)
	_brain.crouch = true
	await wait_physics_frames(3)
	assert_false(_body.mover.is_sliding)
	assert_true(_body.mover.is_crouching)


func test_a_body_told_not_to_slide_never_does() -> void:
	_body.mover.can_slide = false
	await _sprint()
	_brain.crouch = true
	await wait_physics_frames(3)
	assert_false(_body.mover.is_sliding)


func test_you_cannot_chain_slides_without_a_breath_between() -> void:
	await _sprint()
	_brain.crouch = true
	await wait_physics_frames(4)
	_brain.crouch = false
	await wait_physics_frames(2)
	_brain.crouch = true
	await wait_physics_frames(2)
	assert_false(_body.mover.is_sliding, "the second press came too soon")


func test_the_jump_still_clears_what_it_always_cleared() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	_brain.jump = true
	var top: float = await _highest_over(60)
	assert_between(top, 0.95, 1.25, "the maps were built around a jump of about a metre")
	assert_true(_body.is_on_floor(), "and it is over inside a second")


func test_a_jump_pressed_just_before_landing_is_not_lost() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	_brain.jump = true
	# Ride the first jump until the body is coming down and nearly home, then press again.
	await wait_physics_frames(8)
	while _body.velocity.y > 0.0 or _body.global_position.y > 0.12:
		await wait_physics_frames(1)
	assert_false(_body.is_on_floor(), "still in the air when the button goes down")
	_brain.jump = true
	var top: float = await _highest_over(40)
	assert_gt(top, 0.9, "the press was remembered and the second jump happened")


func test_a_jump_long_after_leaving_the_ground_does_nothing() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	_brain.jump = true
	await wait_physics_frames(12)
	var rising: float = _body.velocity.y
	_brain.jump = true
	await wait_physics_frames(2)
	assert_lt(_body.velocity.y, rising, "no second jump in mid-air")


func _highest_over(frames: int) -> float:
	var top: float = 0.0
	for frame: int in frames:
		await wait_physics_frames(1)
		top = maxf(top, _body.global_position.y)
	return top


func _sprint() -> void:
	_brain.move = Vector2(0.0, 1.0)
	_brain.sprint = true
	await wait_physics_frames(SETTLE_FRAMES)
