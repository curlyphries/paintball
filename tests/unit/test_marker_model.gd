extends GutTest
## MarkerModel: the marker in a body's hands follows what the body draws, tells the mount
## where the muzzle is, and sits clear of the crosshair in the player's own view.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const ME := 1
## Nothing of the marker may come this close to the middle of the screen, as a share of
## the way from the middle to the top edge.
const CROSSHAIR_CLEAR := 0.1
## The same while aiming, when the view is narrower and the marker is tucked in.
const AIM_CLEAR := 0.25
const WIDE_SCREEN := 16.0 / 9.0
## Long enough for a freshly drawn marker to finish coming up.
const RAISED := MarkerModel.RAISE_SECONDS + 0.1

var _field: RefCounted
var _ctx: MatchContext
var _body: Combatant
var _model: MarkerModel


func before_each() -> void:
	_field = FieldKit.new(self)
	_ctx = _field.ctx
	_field.add_floor()
	_body = _field.add_body(ME, FieldKit.RED, Vector3.ZERO, false)
	_model = _marker_of(_body)


func after_each() -> void:
	_field.close()


func test_the_marker_in_the_hand_is_the_one_the_body_drew() -> void:
	assert_eq(_model.shown().key, &"rifle")
	_assert_holds(_ctx.catalog.weapon(&"rifle"))
	_body.weapon_mount.equip(&"pistol")
	assert_eq(_model.shown().key, &"pistol")
	_assert_holds(_ctx.catalog.weapon(&"pistol"))


func test_adopting_a_marker_that_is_not_in_the_hand_leaves_the_hand_alone() -> void:
	var sniper: WeaponDef = _ctx.catalog.weapon(&"sniper")
	_body.weapon_mount.adopt(sniper)
	assert_eq(_model.shown().key, &"rifle")
	_body.weapon_mount.equip(&"sniper")
	assert_same(_model.shown(), sniper, "drawing it shows it")


func test_a_marker_with_no_model_leaves_the_hand_empty() -> void:
	var bare: WeaponDef = _field.marker(&"sniper")
	bare.model = null
	_body.weapon_mount.adopt(bare)
	_body.weapon_mount.equip(&"sniper")
	assert_same(_model.shown(), bare)
	assert_null(_model.shape)
	_body.weapon_mount.equip(&"rifle")
	_assert_holds(_ctx.catalog.weapon(&"rifle"))


func test_every_part_takes_a_hint_of_the_holders_team_colour() -> void:
	var mate: Combatant = _field.add_body(2, FieldKit.RED, Vector3(4.0, 0.0, 0.0), false)
	var rival: Combatant = _field.add_body(3, FieldKit.BLUE, Vector3(8.0, 0.0, 0.0), false)
	var mine: Array[StandardMaterial3D] = _paint_on(_model)
	assert_eq(_paint_on(_marker_of(mate)), mine, "teammates share the materials")
	var theirs: Array[StandardMaterial3D] = _paint_on(_marker_of(rival))
	for index: int in mine.size():
		var paint: StandardMaterial3D = mine[index]
		assert_ne(theirs[index].albedo_color, paint.albedo_color)
		assert_ne(paint.distance_fade_mode, BaseMaterial3D.DISTANCE_FADE_DISABLED)
		assert_gt(paint.distance_fade_min_distance, SkinPalette.BODY_FADE_NEAR, "gone before it")


func test_a_plain_part_keeps_its_own_colour_whoever_holds_it() -> void:
	var hopper := _model.shape.get_node(^"Hopper") as MeshInstance3D
	var own := hopper.mesh.surface_get_material(0) as StandardMaterial3D
	var worn := hopper.material_override as StandardMaterial3D
	assert_null(worn.albedo_texture, "the picture on the other parts is not spread over it")
	assert_almost_eq(worn.albedo_color.h, own.albedo_color.h, 0.08, "still green in red hands")
	assert_true(worn.emission.is_equal_approx(worn.albedo_color), "and it glows in that colour")


func test_a_shot_from_a_marker_not_in_the_hand_puts_that_marker_in_it() -> void:
	# What another machine's player looks like here: no switch was sent, only the shot.
	var shots := PackedVector3Array([Vector3.FORWARD])
	_ctx.events.shot_fired.emit(ME, &"shotgun", Vector3.ZERO, shots)
	assert_eq(_model.shown().key, &"shotgun")


func test_the_mount_is_told_where_the_muzzle_is() -> void:
	await wait_seconds(RAISED)
	var muzzle: Vector3 = _body.to_local(_body.weapon_mount.muzzle_position())
	assert_lt(muzzle.z, -0.6, "out in front of the body")
	assert_between(muzzle.y, 0.3, 1.4, "between the knees and the eyes")
	assert_gt(muzzle.x, 0.2, "on the side the marker is carried")
	_body.weapon_mount.equip(&"pistol")
	await wait_seconds(RAISED)
	var short: Vector3 = _body.to_local(_body.weapon_mount.muzzle_position())
	assert_gt(short.z, muzzle.z + 0.15, "a shorter marker has its muzzle further back")


func test_the_marker_is_carried_at_the_hip_and_comes_down_in_a_crouch() -> void:
	await wait_seconds(RAISED)
	var standing: Vector3 = _body.to_local(_model.shape.global_position)
	assert_almost_eq(standing, MarkerModel.HAND_POINT, Vector3.ONE * 0.02)
	_body.intent.look_pitch = 0.9
	await wait_physics_frames(3)
	var looking_up: Vector3 = _body.to_local(_model.shape.global_position)
	assert_almost_eq(looking_up, standing, Vector3.ONE * 0.02, "the hand stays put as the aim tips")
	var tip: Vector3 = _body.to_local(_body.weapon_mount.muzzle_position())
	assert_gt(tip.y, standing.y + 0.3, "but the muzzle goes up with it")
	_body.intent.look_pitch = 0.0
	_body.mover.set_crouch(true)
	await wait_seconds(0.6)
	var crouched: Vector3 = _body.to_local(_model.shape.global_position)
	assert_lt(crouched.y, standing.y - 0.15, "a crouching body carries it lower")


func test_it_is_bigger_than_life_in_another_bodys_hands() -> void:
	await wait_physics_frames(1)
	var hand: Node3D = _model.get_node(^"Hold/Grip/Sway") as Node3D
	assert_almost_eq(hand.global_basis.get_scale().x, MarkerModel.HAND_SIZE, 0.001)


func test_going_out_hangs_the_marker_down_and_coming_back_raises_it() -> void:
	_ctx.tags.apply_tag(ME, 99, _body.chest_position())
	await wait_seconds(MarkerModel.HOLSTER_SECONDS + 0.1)
	var grip: Node3D = _model.get_node(^"Hold/Grip") as Node3D
	assert_almost_eq(grip.rotation.x, MarkerModel.HOLSTER_TILT, 0.02, "muzzle at the ground")
	_body.put_in_play(Vector3.ZERO, 0.0)
	await wait_seconds(RAISED)
	assert_almost_eq(grip.rotation.x, 0.0, 0.02, "level again")


func test_a_shot_kicks_the_marker_and_pops_at_the_muzzle() -> void:
	var sway: Node3D = _model.get_node(^"Hold/Grip/Sway") as Node3D
	var flash: MuzzleFlash = sway.get_node(^"MuzzleFlash") as MuzzleFlash
	assert_true(_body.weapon_mount.try_fire(_body.eye_position(), Vector3.FORWARD, _ctx.rng))
	assert_true(flash.is_popping(), "a puff at the muzzle")
	assert_true(flash.visible)
	await wait_physics_frames(1)
	assert_gt(sway.position.z, 0.02, "kicked back")
	await wait_seconds(0.6)
	assert_almost_eq(sway.position.z, 0.0, 0.002, "and settled")
	assert_false(flash.visible, "with the puff gone")


func test_a_reload_leans_the_marker_over_and_puts_it_back() -> void:
	var sway: Node3D = _model.get_node(^"Hold/Grip/Sway") as Node3D
	_body.weapon_mount.try_fire(_body.eye_position(), Vector3.FORWARD, _ctx.rng)
	_body.weapon_mount.start_reload()
	var seconds: float = _body.weapon_mount.current.reload_time
	await wait_seconds(seconds * 0.4)
	assert_gt(sway.rotation.z, 0.2, "leant over")
	_body.weapon_mount.tick(seconds)
	await wait_physics_frames(2)
	assert_almost_eq(sway.rotation.z, 0.0, 0.01, "upright when the reload is done")


func test_on_the_players_camera_every_marker_sits_low_right_and_clear_of_the_crosshair() -> void:
	var rig: PlayerCamera = _first_person()
	var camera: Camera3D = rig.get_node(^"Arm/Camera") as Camera3D
	assert_same(_model.get_parent(), camera, "in first person the marker rides the camera")
	assert_true(_model.is_on_camera())
	for paint: StandardMaterial3D in _paint_on(_model):
		assert_eq(paint.distance_fade_mode, BaseMaterial3D.DISTANCE_FADE_DISABLED)
	var edge: float = tan(deg_to_rad(PlayerCamera.BASE_FOV * 0.5))
	for def: WeaponDef in _ctx.catalog.weapons:
		_body.weapon_mount.adopt(def)
		_body.weapon_mount.equip(def.key)
		await wait_seconds(RAISED)
		var seen: Dictionary = _on_screen(camera)
		var what: String = String(def.key)
		assert_gt(seen["nearest"], edge * CROSSHAIR_CLEAR, "%s keeps off the crosshair" % what)
		assert_gt(seen["middle"].x, 0.0, "%s is on the right" % what)
		assert_lt(seen["middle"].y, 0.0, "%s is in the lower half" % what)
		assert_lt(seen["reach"], 0.4, "%s stays inside the player's own body" % what)
		assert_lt(seen["lowest"], -edge, "%s runs off the bottom, it does not float" % what)
		assert_gt(seen["closest"], camera.near, "%s is never cut open by the camera" % what)
	rig.set_first_person(false)
	assert_same(_model.get_parent(), _body.weapon_mount, "third person puts it back in the hand")
	assert_false(_model.is_on_camera())
	rig.release()
	rig.free()


func test_aiming_and_shooting_leave_the_middle_of_the_view_free() -> void:
	var rig: PlayerCamera = _first_person()
	var camera: Camera3D = rig.get_node(^"Arm/Camera") as Camera3D
	_body.intent.aim = true
	for def: WeaponDef in _ctx.catalog.weapons:
		# Down a scope the marker is hidden behind the ring.
		if def.scope:
			continue
		_body.weapon_mount.adopt(def)
		_body.weapon_mount.equip(def.key)
		await wait_seconds(RAISED)
		var edge: float = tan(deg_to_rad(def.zoom_fov * 0.5))
		for shot: int in 3:
			var when: String = "%s after %d shots" % [def.key, shot]
			assert_gt(_on_screen(camera)["nearest"], edge * AIM_CLEAR, when)
			assert_eq(_cut_open(camera, edge), 0, "%s: no part you see is cut open" % when)
			_ctx.events.shot_fired.emit(ME, def.key, Vector3.ZERO, PackedVector3Array())
			await wait_process_frames(2)
	rig.release()
	rig.free()


## Puts the player's camera on the body, the way HumanBrain does.
func _first_person() -> PlayerCamera:
	var rig := PlayerCamera.new()
	_body.head.add_child(rig)
	rig.setup(_body.head, _body.model, _model, _body)
	rig.aim(0.0, 0.0)
	return rig


func _assert_holds(def: WeaponDef) -> void:
	assert_eq(_model.shape.scene_file_path, def.model.resource_path, "the %s's model" % def.key)
	assert_eq(_model.shape.scale, def.model_scale, "in its own size")


func _marker_of(body: Combatant) -> MarkerModel:
	return body.weapon_mount.get_node(^"WeaponModel") as MarkerModel


## What each part of the marker is painted with, in the order the parts are in.
func _paint_on(marker: MarkerModel) -> Array[StandardMaterial3D]:
	var paints: Array[StandardMaterial3D] = []
	for part: Node in marker.shape.find_children("*", "MeshInstance3D", true, false):
		paints.append((part as MeshInstance3D).material_override as StandardMaterial3D)
	return paints


## Where the marker falls on the screen: the nearest any corner comes to the middle, the
## lowest corner and the middle of them all (as slopes away from straight ahead), how many
## metres the furthest corner is from the eye and how far ahead of it the closest one is.
func _on_screen(camera: Camera3D) -> Dictionary:
	var nearest: float = INF
	var lowest: float = INF
	var closest: float = INF
	var reach: float = 0.0
	var sum := Vector2.ZERO
	var count: int = 0
	for corner: Vector3 in _corners(camera):
		reach = maxf(reach, corner.length())
		closest = minf(closest, -corner.z)
		if corner.z >= -0.001:
			continue
		var slope := Vector2(corner.x, corner.y) / -corner.z
		nearest = minf(nearest, maxf(absf(slope.x), absf(slope.y)))
		lowest = minf(lowest, slope.y)
		sum += slope
		count += 1
	return {
		"nearest": nearest,
		"lowest": lowest,
		"middle": sum / float(maxi(count, 1)),
		"reach": reach,
		"closest": closest,
	}


## How many corners are inside the view but too close to the eye to be drawn. edge is the
## slope to the top of the view.
func _cut_open(camera: Camera3D, edge: float) -> int:
	var cut: int = 0
	for corner: Vector3 in _corners(camera):
		if corner.z >= -0.001 or -corner.z > camera.near:
			continue
		var slope := Vector2(corner.x / WIDE_SCREEN, corner.y) / -corner.z
		cut += int(maxf(absf(slope.x), absf(slope.y)) < edge)
	return cut


## Every corner of the marker as the camera has it: right, up and (below zero) ahead.
func _corners(camera: Camera3D) -> PackedVector3Array:
	var corners := PackedVector3Array()
	for node: Node in _model.shape.find_children("*", "MeshInstance3D", true, false):
		var piece := node as MeshInstance3D
		var to_eye: Transform3D = camera.global_transform.affine_inverse() * piece.global_transform
		var points: PackedVector3Array = piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		corners.append_array(to_eye * points)
	return corners
