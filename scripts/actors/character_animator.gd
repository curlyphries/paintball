class_name CharacterAnimator
extends Node
## Drives the character model. Gameplay code only calls the methods here, so real
## animation clips can replace the procedural stand-ins without touching anything else.
## On top of the clips it keeps the right hand on the grip of the marker the body carries.

const LEAN_RUN := 0.18
const CROUCH_SQUASH := 0.62
const BLEND_SPEED := 10.0
## Above this ground speed the body is running: lean in and play the walk faster.
const RUN_SPEED := 6.0
const RUN_CLIP_SPEED := 1.6
## The right hand closes round the grip of the marker the body carries. This is the middle
## of that grip, in metres from the point the marker is held by (MarkerModel.HAND_POINT):
## right, up and back. It tips with the marker as the body aims up and down.
const GRIP_MIDDLE := Vector3(0.0, -0.12, 0.03)
## The middle of the right palm, in that arm's own units from its shoulder. The arm grows
## toward -X, and its centre line runs a little above the shoulder.
const PALM := Vector3(-0.24, 0.055, 0.0)
## The arm is made shorter or longer to put the palm on the grip, within these limits.
const REACH_SHORTEST := 0.4
const REACH_LONGEST := 1.35
const ARM_RIGHT := "arm-right"
const LOOPING_CLIPS: Array[StringName] = [&"idle", &"walk"]

var _model: Node3D
var _player: AnimationPlayer
var _crouched: bool = false
var _speed: float = 0.0
var _on_floor: bool = true
var _current_clip: StringName = &""
var _arm_right: Node3D
var _arm_right_rest: Vector3 = Vector3.ZERO
var _aim_pitch: float = 0.0


func bind(model: Node3D) -> void:
	_model = model
	_player = _find_player(model)
	_arm_right = model.find_child(ARM_RIGHT, true, false) as Node3D
	if _arm_right != null:
		_arm_right_rest = _arm_right.position
	if _player != null:
		# The clips turn the arms every frame. Posing the right one straight after the
		# clip has been applied means the marker hand always wins, whatever order the
		# nodes are processed in.
		_player.mixer_applied.connect(_hold_marker)
		for clip: StringName in LOOPING_CLIPS:
			if _player.has_animation(clip):
				_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR


func set_locomotion(speed: float, crouched: bool, on_floor: bool) -> void:
	_speed = speed
	_crouched = crouched
	_on_floor = on_floor


## Says how far up or down the body is aiming, in radians. The marker tips that far, and
## the hand on its grip goes with it.
func set_aim_pitch(radians: float) -> void:
	_aim_pitch = clampf(radians, -Mover.PITCH_LIMIT, Mover.PITCH_LIMIT)


## Where the middle of the right palm is in the world: on the grip of its marker.
func hand_position() -> Vector3:
	if _arm_right == null:
		return Vector3.ZERO
	return _arm_right.global_transform * PALM


func play_fire() -> void:
	pass


func reset_pose() -> void:
	_hold_marker()
	if _model != null:
		_model.rotation = Vector3.ZERO
		_model.scale = Vector3.ONE


func _process(delta: float) -> void:
	if _model == null:
		return
	_play_clip(_pick_clip())
	var blend: float = clampf(BLEND_SPEED * delta, 0.0, 1.0)
	var lean: float = -LEAN_RUN if _speed > RUN_SPEED else 0.0
	_model.rotation.x = lerpf(_model.rotation.x, lean, blend)
	var squash: float = CROUCH_SQUASH if _crouched else 1.0
	_model.scale.y = lerpf(_model.scale.y, squash, blend)
	if _player == null or not _player.is_playing():
		_hold_marker()


## Puts the right hand on the marker. Runs straight after the clip has moved the arm.
func _hold_marker() -> void:
	if _arm_right != null:
		_arm_right.transform = _marker_hold()


## The right arm's place in its parent's space with its palm on the marker's grip. The
## marker stays at the body's hip whatever the clip does to the torso (it bobs on a walk
## and leans on a run), so this is worked out again every frame.
func _marker_hold() -> Transform3D:
	var held_at: Vector3 = MarkerModel.HAND_POINT
	# A crouching body is squashed, and MarkerModel lowers the marker by the same share.
	held_at.y *= _model.scale.y
	var grip: Vector3 = held_at + Basis(Vector3.RIGHT, _aim_pitch) * GRIP_MIDDLE
	var reach: Vector3 = _shoulder_space().affine_inverse() * grip - _arm_right_rest
	return Transform3D(_aimed(reach), _arm_right_rest)


## The space the right arm hangs in, measured from the body the model stands on.
func _shoulder_space() -> Transform3D:
	var space := Transform3D.IDENTITY
	var node: Node3D = _arm_right.get_parent() as Node3D
	while node != null:
		space = node.transform * space
		if node == _model:
			break
		node = node.get_parent() as Node3D
	return space


## Turns and stretches the right arm so its palm lands reach away from its shoulder.
func _aimed(reach: Vector3) -> Basis:
	var distance: float = reach.length()
	if distance < 0.001:
		return Basis.IDENTITY
	var along: float = sqrt(maxf(distance * distance - PALM.y * PALM.y, 0.0001))
	var stretch: float = clampf(along / absf(PALM.x), REACH_SHORTEST, REACH_LONGEST)
	var toward: Vector3 = reach / distance
	# The top of the arm stays as near to straight up as the reach allows.
	var top: Vector3 = Vector3.UP - toward * toward.y
	if top.length_squared() < 0.01:
		top = Vector3.BACK - toward * toward.z
	top = top.normalized()
	# The palm is higher than the shoulder the arm turns on, so the arm points a little
	# under the grip.
	var lift: float = atan2(PALM.y, stretch * absf(PALM.x))
	var length: Vector3 = toward * cos(lift) - top * sin(lift)
	top = top * cos(lift) + toward * sin(lift)
	var side: Vector3 = -length
	return Basis(side * stretch, top, side.cross(top))


func _pick_clip() -> StringName:
	if not _on_floor:
		return &"jump"
	if _speed > 0.6:
		return &"walk"
	return &"idle"


func _play_clip(clip: StringName) -> void:
	if _player == null:
		return
	_player.speed_scale = RUN_CLIP_SPEED if _speed > RUN_SPEED else 1.0
	if clip == _current_clip or not _player.has_animation(clip):
		return
	_current_clip = clip
	_player.play(clip, 0.15)


func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child: Node in node.get_children():
		var found: AnimationPlayer = _find_player(child)
		if found != null:
			return found
	return null
