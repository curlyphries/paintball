extends GutTest
## Mover: a slide is sprint + crouch. It starts whichever of the two is pressed first, as
## long as they land close together, and it never starts from a crouch-walk or a standstill.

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
	var aim: bool = false

	func think(_delta: float, intent: CombatantIntent) -> void:
		intent.move = move
		intent.sprint = sprint
		intent.crouch = crouch
		intent.aim = aim


func before_each() -> void:
	_field = FieldKit.new(self)
	_field.add_floor()
	_body = _field.add_body(ME, FieldKit.RED, Vector3(0.0, 0.05, 0.0), false)
	_brain = PuppetBrain.new()
	_body.set_brain(_brain)


func after_each() -> void:
	_field.close()


func _walk(move: Vector2 = Vector2(0.0, 1.0)) -> void:
	_brain.move = move
	await wait_physics_frames(SETTLE_FRAMES)


func test_sprint_then_crouch_slides() -> void:
	await _walk()
	_brain.sprint = true
	await wait_physics_frames(20)
	_brain.crouch = true
	await wait_physics_frames(3)
	assert_true(_body.mover.is_sliding)
	assert_gt(_body.mover.horizontal_speed(), Mover.SPRINT_SPEED)


func test_sprint_and_crouch_pressed_on_the_same_step_slide_from_a_walk() -> void:
	await _walk()
	_brain.sprint = true
	_brain.crouch = true
	await wait_physics_frames(3)
	assert_true(_body.mover.is_sliding, "both keys at once is the slide")
	assert_gt(_body.mover.horizontal_speed(), Mover.SPRINT_SPEED)


func test_sprint_one_step_before_crouch_slides() -> void:
	await _walk()
	_brain.sprint = true
	await wait_physics_frames(1)
	_brain.crouch = true
	await wait_physics_frames(3)
	assert_true(_body.mover.is_sliding, "the sprint had no time to get going, and that is fine")


func test_crouch_a_moment_before_sprint_slides() -> void:
	await _walk()
	_brain.crouch = true
	await wait_physics_frames(4)
	assert_false(_body.mover.is_sliding, "crouch alone at a walk is a crouch")
	_brain.sprint = true
	await wait_physics_frames(3)
	assert_true(_body.mover.is_sliding, "Ctrl landed first, Shift a moment later: still a slide")
	assert_gt(_body.mover.horizontal_speed(), Mover.SPRINT_SPEED)


func test_a_crouch_walk_does_not_turn_into_a_slide() -> void:
	await _walk()
	_brain.crouch = true
	await wait_physics_frames(int(Mover.SLIDE_TOGETHER_SECONDS * 60.0) + 6)
	_brain.sprint = true
	await wait_physics_frames(6)
	assert_false(_body.mover.is_sliding, "the two presses were too far apart")
	assert_true(_body.mover.is_crouching)
	assert_lt(_body.mover.horizontal_speed(), Mover.WALK_SPEED)


func test_standing_still_does_not_slide() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	_brain.sprint = true
	_brain.crouch = true
	await wait_physics_frames(3)
	assert_false(_body.mover.is_sliding)
	assert_true(_body.mover.is_crouching)
	_brain.move = Vector2(0.0, 1.0)
	await wait_physics_frames(3)
	assert_false(_body.mover.is_sliding, "nor does setting off while both are held")


func test_a_slide_works_on_the_diagonal_and_goes_the_way_you_were_running() -> void:
	await _walk(Vector2(1.0, 1.0))
	_brain.sprint = true
	await wait_physics_frames(20)
	var before: Vector3 = _body.velocity.normalized()
	_brain.crouch = true
	await wait_physics_frames(3)
	assert_true(_body.mover.is_sliding, "W with D held")
	assert_gt(_body.velocity.normalized().dot(before), 0.99, "same heading")


func test_a_plain_strafe_or_a_step_back_does_not_slide() -> void:
	for move: Vector2 in [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, -1.0)]:
		_brain.sprint = false
		_brain.crouch = false
		await _walk(move)
		_brain.sprint = true
		_brain.crouch = true
		await wait_physics_frames(3)
		assert_false(_body.mover.is_sliding, "moving %s" % move)
		# Long enough for the last slide's rest to be over, had there been one.
		await wait_physics_frames(40)


func test_aiming_does_not_get_in_the_way_of_a_slide() -> void:
	_brain.aim = true
	await _walk()
	_brain.sprint = true
	_brain.crouch = true
	await wait_physics_frames(3)
	assert_true(_body.mover.is_sliding)


func test_the_heaviest_marker_can_still_slide_from_a_sprint() -> void:
	var slowest: WeaponDef = null
	for def: WeaponDef in _field.ctx.catalog.weapons:
		if slowest == null or def.move_scale < slowest.move_scale:
			slowest = def
	_body.weapon_mount.set_loadout([slowest], slowest.key)
	await _walk()
	_brain.sprint = true
	await wait_physics_frames(SETTLE_FRAMES)
	_brain.crouch = true
	await wait_physics_frames(3)
	assert_true(_body.mover.is_sliding, "%s at %.2f" % [slowest.key, slowest.move_scale])


func test_slide_press_remembers_the_order_and_forgets_a_stale_press() -> void:
	var press := SlidePress.new()
	press.note(true, false, 5.6, 0.016)
	assert_true(press.crouch_just_pressed())
	assert_false(press.together(0.2), "only one of the two is down")
	press.note(true, true, 3.2, 0.016)
	assert_false(press.crouch_just_pressed(), "that was last step")
	assert_true(press.together(0.2))
	assert_almost_eq(press.entry_speed(3.2), 5.6, 0.001, "the speed crouch was pressed at")
	for step: int in 20:
		press.note(true, true, 3.2, 0.016)
	assert_false(press.together(0.2), "held for a third of a second: no longer a fresh press")
	press.note(false, true, 3.2, 0.016)
	press.note(true, true, 6.0, 0.016)
	assert_false(press.together(0.2), "sprint has been down far longer than crouch")
	assert_true(press.crouch_just_pressed())
	press.clear()
	assert_false(press.crouch_just_pressed())
