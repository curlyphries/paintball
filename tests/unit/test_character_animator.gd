extends GutTest
## CharacterAnimator: the right hand stays on the grip of the marker the body carries
## (standing, crouched, walking, running, in the air and while aiming up or down), and the
## left arm is left to the clips.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const ME := 1
## How close the palm has to be to the middle of the grip, in metres.
const ON_THE_GRIP := 0.03
const ARM_LEFT := "arm-left"
## Long enough for a crouch or a lean to finish moving.
const SETTLED := 0.6

var _field: RefCounted
var _body: Combatant
var _animator: CharacterAnimator
var _marker: MarkerModel


func before_each() -> void:
	_field = FieldKit.new(self)
	_field.add_floor()
	_body = _field.add_body(ME, FieldKit.RED, Vector3(3.0, 0.0, -2.0), false)
	_body.rotation.y = 0.7
	# The tests below say what the body is doing, so it must not overwrite that itself.
	_body.set_physics_process(false)
	_animator = _body.animator
	_marker = _body.weapon_mount.get_node(^"WeaponModel") as MarkerModel


func after_each() -> void:
	_field.close()


func test_the_right_hand_is_on_the_grip_of_a_standing_body() -> void:
	_animator.set_locomotion(0.0, false, true)
	await wait_seconds(SETTLED)
	assert_lt(_off_the_grip(), ON_THE_GRIP)
	var hand: Vector3 = _body.to_local(_animator.hand_position())
	assert_gt(hand.x, 0.4, "on the body's right")
	assert_lt(hand.z, 0.0, "and in front of it")


func test_the_hand_comes_down_with_the_marker_in_a_crouch() -> void:
	_animator.set_locomotion(0.0, false, true)
	await wait_seconds(SETTLED)
	var standing: float = _animator.hand_position().y
	_animator.set_locomotion(0.0, true, true)
	await wait_seconds(SETTLED)
	assert_lt(_body.model.scale.y, 0.7, "the body is squashed")
	assert_lt(_animator.hand_position().y, standing - 0.15, "and the hand is lower")
	assert_lt(_off_the_grip(), ON_THE_GRIP)


func test_the_hand_stays_on_the_grip_through_a_walk_a_run_and_a_jump() -> void:
	_animator.set_locomotion(3.0, false, true)
	await wait_seconds(0.3)
	assert_lt(await _worst_over_frames(40), ON_THE_GRIP, "walking, which bobs the torso")
	_animator.set_locomotion(CharacterAnimator.RUN_SPEED + 2.0, false, true)
	await wait_seconds(SETTLED)
	assert_lt(_body.model.rotation.x, -0.1, "a running body leans in")
	assert_lt(await _worst_over_frames(40), ON_THE_GRIP, "running")
	_animator.set_locomotion(2.0, false, false)
	await wait_seconds(SETTLED)
	assert_lt(await _worst_over_frames(40), ON_THE_GRIP, "in the air")


func test_the_hand_follows_the_grip_as_the_aim_tips_up_and_down() -> void:
	_animator.set_locomotion(0.0, false, true)
	await wait_seconds(SETTLED)
	var level: Vector3 = _body.to_local(_animator.hand_position())
	_aim(0.9)
	await wait_seconds(0.1)
	var up: Vector3 = _body.to_local(_animator.hand_position())
	assert_lt(_off_the_grip(), ON_THE_GRIP, "aiming up")
	assert_lt(up.z, level.z - 0.05, "the bottom of the grip swings forward")
	_aim(-0.9)
	await wait_seconds(0.1)
	var down: Vector3 = _body.to_local(_animator.hand_position())
	assert_lt(_off_the_grip(), ON_THE_GRIP, "aiming down")
	assert_gt(down.z, level.z + 0.05, "and back")


func test_the_left_arm_is_left_to_the_clips() -> void:
	var left: Node3D = _body.model.find_child(ARM_LEFT, true, false) as Node3D
	var rest: Vector3 = left.position
	_animator.set_locomotion(3.0, false, true)
	await wait_seconds(SETTLED)
	assert_almost_eq(left.position, rest, Vector3.ONE * 0.001)
	assert_almost_eq(left.scale, Vector3.ONE, Vector3.ONE * 0.001)


func test_a_reset_puts_the_hand_on_the_grip_at_once() -> void:
	_animator.set_locomotion(0.0, false, true)
	await wait_seconds(SETTLED)
	_animator.reset_pose()
	assert_lt(_off_the_grip(), ON_THE_GRIP)
	assert_almost_eq(_body.model.rotation.x, 0.0, 0.001, "and the body stands straight")


## Tips the head, and the marker that hangs from it, the way the body does when it aims.
func _aim(pitch: float) -> void:
	_body.head.rotation.x = pitch
	_animator.set_aim_pitch(pitch)


## Metres from the middle of the right palm to the middle of the marker's grip. The grip
## is found on the marker itself, not worked out the way the animator does it.
func _off_the_grip() -> float:
	var hold: Node3D = _marker.get_node(^"Hold") as Node3D
	var grip: Vector3 = (
		hold.global_position + hold.global_basis.orthonormalized() * CharacterAnimator.GRIP_MIDDLE
	)
	return _animator.hand_position().distance_to(grip)


func _worst_over_frames(frames: int) -> float:
	var worst: float = 0.0
	for _frame: int in frames:
		await wait_process_frames(1)
		worst = maxf(worst, _off_the_grip())
	return worst
