class_name PlayerCamera
extends Node3D
## The local player's camera rig: first person at the eyes or third person over the
## shoulder, with a smooth field of view and the bookkeeping for recoil.
##
## HumanBrain makes one and parents it under the body's Head. This node is the pivot. The
## brain places it with aim() on every drawn frame, so the view turns at the screen's rate
## even though the body turns at the physics rate. The project smooths bodies between
## physics frames (physics interpolation). The rig opts out of that and follows the
## smoothed head itself, otherwise the view would always be a frame behind the mouse.
## A spring arm keeps the third-person camera from going through walls.

const BASE_FOV := 75.0
const SPRINT_FOV := 86.0
const SLIDE_FOV := 92.0
const FOV_LERP_SPEED := 12.0
## Third person: right and up from the eyes, then this far back.
const SHOULDER_OFFSET := Vector3(0.5, 0.4, 0.0)
const THIRD_PERSON_DISTANCE := 3.2
const ARM_MARGIN := 0.2
## Recoil the camera gives back after the shots stop, in radians per second.
const RECOIL_RECOVER_SPEED := 0.15
## The most recoil that is ever given back. Kick beyond this stays.
const RECOIL_CAP := 0.12
## In first person the marker is laid out life size around the eye (MarkerModel says
## where), then the whole of it is shrunk toward the eye by this much. The picture on
## screen is exactly the same, but the marker now fits inside the player's own body, so
## its barrel never pokes through a wall the player is standing against.
const FIRST_PERSON_MARKER_SHRINK := 0.22
const SHADOW_NAME := "OwnShadow"

## The field of view the camera is easing toward.
var target_fov: float = BASE_FOV
var first_person: bool = true
## True while the view is down a scope: the marker in the hand is hidden behind the ring.
var scoped: bool = false

var _arm: SpringArm3D
var _camera: Camera3D
var _anchor: Node3D
var _model: Node3D
var _marker_model: Node3D
var _marker_home: Node
var _marker_home_transform: Transform3D = Transform3D.IDENTITY
var _owner_rid: RID
## In first person the player's own model is hidden, and a hidden model casts no shadow.
## This stands in for it: a copy of each of its parts that is never drawn and only casts.
var _shadow: Node3D
var _shadow_parts: Dictionary[MeshInstance3D, MeshInstance3D] = {}
var _recoil: float = 0.0


func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_arm = SpringArm3D.new()
	_arm.name = "Arm"
	_arm.collision_mask = PhysicsLayers.WORLD
	_arm.margin = ARM_MARGIN
	_arm.spring_length = 0.0
	add_child(_arm)
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.fov = BASE_FOV
	_arm.add_child(_camera)


## anchor is the head the rig rides on. model is hidden in first person (it still casts
## its shadow) and shown in third. marker_model is the marker the player holds (may be
## null), moved onto the camera in first person. owner_body is the player's own body, which
## the camera's rays ignore.
func setup(
	anchor: Node3D, model: Node3D, marker_model: Node3D, owner_body: CollisionObject3D
) -> void:
	_anchor = anchor
	_model = model
	_marker_model = marker_model
	if _marker_model != null:
		_marker_home = _marker_model.get_parent()
		_marker_home_transform = _marker_model.transform
	_owner_rid = owner_body.get_rid()
	_arm.add_excluded_object(_owner_rid)
	global_position = _anchor.global_position
	_apply_view()


## Puts the body back the way other players' bodies look. Call before the rig is freed.
func release() -> void:
	if is_instance_valid(_model):
		_model.visible = true
	if is_instance_valid(_shadow):
		_shadow.queue_free()
	_shadow = null
	_shadow_parts.clear()
	_place_marker(false)


## Rides on a different head, such as a teammate being watched. owner_body is the body the
## camera's rays and spring arm should ignore.
func follow(anchor: Node3D, owner_body: CollisionObject3D) -> void:
	if anchor == _anchor:
		return
	_anchor = anchor
	_arm.clear_excluded_objects()
	_owner_rid = owner_body.get_rid()
	_arm.add_excluded_object(_owner_rid)


func make_current() -> void:
	_camera.current = true


func set_first_person(wanted: bool) -> void:
	if wanted == first_person:
		return
	first_person = wanted
	_apply_view()


## Looking down a scope hides the marker, which would otherwise fill the ring.
func set_scoped(wanted: bool) -> void:
	if wanted == scoped:
		return
	scoped = wanted
	if is_instance_valid(_marker_model):
		_marker_model.visible = not scoped


## Puts the rig at the head and points it. yaw and pitch are world angles in radians, the
## same ones an intent uses. Call once per drawn frame.
func aim(yaw: float, pitch: float) -> void:
	var eyes: Vector3 = _anchor.get_global_transform_interpolated().origin
	global_transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), eyes)


func fov() -> float:
	return _camera.fov


## Where the crosshair ray starts.
func aim_origin() -> Vector3:
	return _camera.global_position


## The direction the crosshair points.
func aim_forward() -> Vector3:
	return -_camera.global_transform.basis.z


## The spot in the world the crosshair is resting on: the first wall or body in front of
## the camera, or a point far ahead if there is nothing.
func crosshair_point(reach: float = 200.0) -> Vector3:
	# Start level with the eyes. From the camera itself (3 m back in third person) the ray
	# would hit a teammate standing behind the player and aim the shot backwards.
	var forward: Vector3 = aim_forward()
	var ahead: float = maxf((_anchor.global_position - aim_origin()).dot(forward), 0.0)
	var from: Vector3 = aim_origin() + forward * ahead
	var to: Vector3 = from + forward * reach
	var query := PhysicsRayQueryParameters3D.create(
		from, to, PhysicsLayers.WORLD | PhysicsLayers.COMBATANT
	)
	query.exclude = [_owner_rid]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return to if hit.is_empty() else hit["position"]


## True if nothing solid is between the camera and a point. One ray on the world layer.
func has_clear_view(point: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(aim_origin(), point, PhysicsLayers.WORLD)
	query.exclude = [_owner_rid]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Remembers a shot's kick so recover_recoil() can hand it back later.
func add_recoil(kick: float) -> void:
	_recoil = minf(_recoil + kick, RECOIL_CAP)


## How far the aim should drift back down this frame, in radians.
func recover_recoil(delta: float) -> float:
	var recover: float = minf(_recoil, RECOIL_RECOVER_SPEED * delta)
	_recoil -= recover
	return recover


func clear_recoil() -> void:
	_recoil = 0.0


func _process(delta: float) -> void:
	_camera.fov = lerpf(_camera.fov, target_fov, clampf(FOV_LERP_SPEED * delta, 0.0, 1.0))
	_pose_shadow()


func _apply_view() -> void:
	_arm.position = Vector3.ZERO if first_person else SHOULDER_OFFSET
	_arm.spring_length = 0.0 if first_person else THIRD_PERSON_DISTANCE
	# The arm only moves the camera on physics frames. Do it now so no frame shows the old view.
	_camera.position = Vector3(0.0, 0.0, _arm.spring_length)
	if _model != null:
		_model.visible = not first_person
		_cast_own_shadow(first_person)
	_place_marker(first_person)


## Turns the stand-in that casts the hidden model's shadow on or off, making it the first
## time it is wanted. It hangs beside the model, so it comes and goes with the body.
func _cast_own_shadow(on: bool) -> void:
	if on and not is_instance_valid(_shadow) and _model.get_parent() is Node3D:
		_shadow = Node3D.new()
		_shadow.name = SHADOW_NAME
		_model.get_parent().add_child(_shadow)
		for part: Node in _model.find_children("*", "MeshInstance3D", true, false):
			# Only the parts the model came with. What a script hung on it later (the
			# glow, the name tag) has no owner and is not part of the body.
			if part.owner != null:
				_shadow_parts[part as MeshInstance3D] = _shadow_part(part as MeshInstance3D)
	if is_instance_valid(_shadow):
		_shadow.visible = on
		_pose_shadow()


func _shadow_part(part: MeshInstance3D) -> MeshInstance3D:
	var copy := MeshInstance3D.new()
	copy.name = part.name
	copy.mesh = part.mesh
	copy.layers = part.layers
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_shadow.add_child(copy)
	return copy


## Moves every part of the stand-in to where the hidden model has that part now, so the
## shadow walks, crouches and holds its marker the way the body does.
func _pose_shadow() -> void:
	if not is_instance_valid(_shadow) or not _shadow.visible:
		return
	var body: Node = _shadow.get_parent()
	for part: MeshInstance3D in _shadow_parts:
		var placed: Transform3D = part.transform
		var above: Node3D = part.get_parent() as Node3D
		while above != null and above != body:
			placed = above.transform * placed
			above = above.get_parent() as Node3D
		_shadow_parts[part].transform = placed


## In first person the marker rides the camera, so it turns with the view at the screen's
## rate and never trails behind it. Otherwise it goes back in the body's hand.
func _place_marker(on_camera: bool) -> void:
	if not is_instance_valid(_marker_model) or not is_instance_valid(_marker_home):
		return
	var wanted_parent: Node = _camera if on_camera else _marker_home
	# Sized before it moves, so the marker knows its new scale the moment it arrives.
	if on_camera:
		_marker_model.transform = Transform3D(
			Basis.from_scale(Vector3.ONE * FIRST_PERSON_MARKER_SHRINK), Vector3.ZERO
		)
	else:
		_marker_model.transform = _marker_home_transform
	if _marker_model.get_parent() != wanted_parent:
		_marker_model.reparent(wanted_parent, false)
