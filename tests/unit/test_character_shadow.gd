extends GutTest
## PlayerCamera and the player's own shadow: in first person the model is hidden, and a
## stand-in that is never drawn casts its shadow in its place, part for part and pose for
## pose. In third person the model casts its own.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const ME := 1
const BODY_PARTS: Array[String] = [
	"leg-left", "leg-right", "torso", "arm-left", "arm-right", "antenna"
]

var _field: RefCounted
var _body: Combatant
var _camera: PlayerCamera


func before_each() -> void:
	_field = FieldKit.new(self)
	_field.add_floor()
	_body = _field.add_body(ME, FieldKit.RED, Vector3(2.0, 0.0, 5.0), false)
	_body.set_physics_process(false)
	# The way HumanBrain puts a camera on its body.
	_camera = PlayerCamera.new()
	_body.head.add_child(_camera)
	var marker: Node3D = _body.weapon_mount.get_node(^"WeaponModel") as Node3D
	_camera.setup(_body.head, _body.model, marker, _body)


func after_each() -> void:
	_field.close()


func test_in_first_person_the_model_is_hidden_and_a_stand_in_casts_its_shadow() -> void:
	assert_false(_body.model.visible, "nothing of the body is drawn in the player's own view")
	var shadow: Node3D = _shadow()
	assert_not_null(shadow, "but something stands in for it")
	assert_true(shadow.is_visible_in_tree())
	assert_eq(shadow.get_child_count(), BODY_PARTS.size(), "one piece for each part of the body")
	for part_name: String in BODY_PARTS:
		var real: MeshInstance3D = _body.model.find_child(part_name, true, false) as MeshInstance3D
		var copy: MeshInstance3D = shadow.get_node_or_null(part_name) as MeshInstance3D
		assert_not_null(copy, part_name)
		if copy == null:
			continue
		assert_same(copy.mesh, real.mesh, "%s is the same shape" % part_name)
		assert_eq(
			copy.cast_shadow,
			GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
			"%s casts a shadow and is never drawn" % part_name
		)


func test_the_glow_and_the_name_tag_cast_nothing() -> void:
	var shadow: Node3D = _shadow()
	for extra: String in ["Glow", "Chevron", "Pill"]:
		assert_not_null(_body.model.find_child(extra, true, false), "the body has a %s" % extra)
		assert_null(shadow.find_child(extra, true, false), "%s has no stand-in" % extra)


func test_the_stand_in_moves_the_way_the_body_does() -> void:
	_body.animator.set_locomotion(3.0, false, true)
	await wait_seconds(0.4)
	assert_lt(_furthest_apart(), 0.001, "walking")
	_body.animator.set_locomotion(0.0, true, true)
	await wait_seconds(0.6)
	assert_lt(_body.model.scale.y, 0.7, "the body is squashed")
	assert_lt(_furthest_apart(), 0.001, "crouched")


func test_in_third_person_the_model_casts_its_own_shadow() -> void:
	_camera.set_first_person(false)
	assert_true(_body.model.visible)
	assert_false(_shadow().is_visible_in_tree(), "so the stand-in is put away")
	_camera.set_first_person(true)
	assert_false(_body.model.visible)
	assert_true(_shadow().is_visible_in_tree(), "and brought back with the first-person view")
	assert_lt(_furthest_apart(), 0.001, "already in place")


func test_a_hidden_body_casts_no_shadow() -> void:
	_body.visible = false
	assert_false(_shadow().is_visible_in_tree())


func test_letting_go_of_the_body_takes_the_stand_in_away() -> void:
	_camera.release()
	await wait_process_frames(2)
	assert_true(_body.model.visible)
	assert_null(_shadow())


func _shadow() -> Node3D:
	return _body.get_node_or_null(PlayerCamera.SHADOW_NAME) as Node3D


## The most any piece of the stand-in is away from the part of the body it copies, in metres.
func _furthest_apart() -> float:
	var shadow: Node3D = _shadow()
	var worst: float = 0.0
	for part_name: String in BODY_PARTS:
		var real: Node3D = _body.model.find_child(part_name, true, false) as Node3D
		var copy: Node3D = shadow.get_node(part_name) as Node3D
		for corner: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			var there: Vector3 = real.global_transform * corner
			worst = maxf(worst, there.distance_to(copy.global_transform * corner))
	return worst
