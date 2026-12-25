class_name MarkerModel
extends Node3D
## The marker a body is seen holding. It shows the model of whatever the body draws, raises
## it into view, drops it to the hip while the body is out, and gives it life: a kick and a
## puff on every shot, a lean for a reload, and in the player's own view the sway, bob and
## tuck of a thing held in two hands.
##
## A marker's model is a small scene like the ones in scenes/markers/: life size, with the
## top of the grip at its middle, the barrel toward -Z and a Marker3D called Muzzle at the
## tip of the barrel. Every mesh in it needs a material: that is the colour the part wears.
##
## PlayerCamera moves this node onto the camera for the first-person view, so everything
## here is done on children and nothing depends on who the parent is. Lengths below are
## metres: the node works out what its own scale makes of them.

const RAISE_SECONDS := 0.2
const HOLSTER_SECONDS := 0.25
## Where a freshly drawn marker starts from, measured from where it is held: low, muzzle
## down.
const LOWERED_POSITION := Vector3(0.0, -0.3, 0.1)
const LOWERED_TILT := -1.0
## Where the marker hangs while the body is out, measured the same way: dropped to the hip,
## muzzle at the ground.
const HOLSTER_POSITION := Vector3(-0.08, -0.12, 0.16)
const HOLSTER_TILT := -1.45
## Where the top of the grip sits in the player's own view, from the eye: right, up, back.
const VIEW_REST := Vector3(0.22, -0.33, -0.42)
## A held marker is turned a little so its near side shows: muzzle in, top out.
const VIEW_TURN := Vector3(0.0, 0.035, -0.07)
## Where the hand that holds the marker is on a standing body, from its feet: right, up,
## and back (so a negative last number is in front of it). The blocky model's arms hang at
## its sides, so the marker is carried at the right hip and tips up and down with the aim.
const HAND_POINT := Vector3(0.62, 0.74, -0.16)
## Where it sits for a marker with no body around it, from this node, in metres.
const HAND_REST := Vector3(0.0, -0.06, 0.12)
## A marker in a body's hands is drawn bigger than life, so it reads from across the field.
const HAND_SIZE := 1.5
## Flash width in metres: big enough to catch the eye across the map, small enough not to
## blot out the view when the marker is on the player's own camera.
const FLASH_WIDTH := 0.22
const FLASH_WIDTH_ON_CAMERA := 0.034
## A shot that kicks the aim this many radians shakes the marker by one normal kick.
const NORMAL_RECOIL := 0.014

## The model showing right now. Null until the body has drawn a marker.
var shape: Node3D

var _mount: WeaponMount
var _body: Combatant
var _palette: SkinPalette
var _hold: Node3D
var _grip: Node3D
var _sway: Node3D
var _flash: MuzzleFlash
var _motion := MarkerMotion.new()
var _tween: Tween
var _holstered: bool = false
var _on_camera: bool = false
var _current: WeaponDef
var _last_facing: Vector3 = Vector3.ZERO
## True if the last frame left the marker off its rest, so one more is needed to put it back.
var _moved: bool = false


func _ready() -> void:
	_mount = get_parent() as WeaponMount
	_body = owner as Combatant
	var ctx: MatchContext = _body.ctx if _body != null else null
	_palette = SkinPalette.under(ctx.world if ctx != null and ctx.world != null else self)
	# Hold is where the marker is carried, Grip swings it up and down from there, and Sway
	# is the small life on top: kick, bob and the rest.
	_hold = Node3D.new()
	_hold.name = "Hold"
	add_child(_hold)
	_grip = Node3D.new()
	_grip.name = "Grip"
	_hold.add_child(_grip)
	_sway = Node3D.new()
	_sway.name = "Sway"
	_grip.add_child(_sway)
	_flash = MuzzleFlash.new()
	_sway.add_child(_flash)
	if _mount != null:
		_mount.muzzle = _flash
		_mount.weapon_changed.connect(_on_weapon_changed)
		_mount.reload_started.connect(_on_reload_started)
		_mount.reload_finished.connect(_on_reload_finished)
		if _mount.current != null:
			_show(_mount.current)
	if _body != null:
		_body.status_changed.connect(_on_status_changed)
	if ctx != null:
		ctx.events.shot_fired.connect(_on_shot_fired)
	elif _mount != null:
		_mount.fired.connect(_on_fired_alone)
	_settle()


func _notification(what: int) -> void:
	# PlayerCamera moves this node between the hand and the camera.
	if what != NOTIFICATION_PARENTED or _grip == null:
		return
	_on_camera = get_parent() is Camera3D
	_last_facing = Vector3.ZERO
	_dress()
	_settle()


## The def of the marker showing. Null before the first one is drawn.
func shown() -> WeaponDef:
	return _current


## True while this marker is the one on the player's own camera.
func is_on_camera() -> bool:
	return _on_camera


func _process(delta: float) -> void:
	if _on_camera:
		_advance(delta)


func _physics_process(delta: float) -> void:
	# A marker in a body's hands is smoothed between physics frames along with the body,
	# so it may only be moved on those frames.
	if not _on_camera:
		_carry()
		if not _motion.is_still() or _moved:
			_advance(delta)


func _on_weapon_changed(def: WeaponDef) -> void:
	_motion.end_reload()
	_show(def)
	if not _holstered:
		_swing(LOWERED_POSITION, LOWERED_TILT, Vector3.ZERO, 0.0, RAISE_SECONDS)


func _on_status_changed(status: Combatant.Status) -> void:
	var out: bool = status == Combatant.Status.OUT
	if out == _holstered:
		return
	_holstered = out
	_motion.end_reload()
	if out:
		_swing(_grip.position, _grip.rotation.x, HOLSTER_POSITION, HOLSTER_TILT, HOLSTER_SECONDS)
	else:
		_swing(LOWERED_POSITION, LOWERED_TILT, Vector3.ZERO, 0.0, RAISE_SECONDS)


func _on_reload_started(seconds: float) -> void:
	_motion.start_reload(seconds)


func _on_reload_finished() -> void:
	_motion.end_reload()


func _on_shot_fired(
	shooter_id: int, weapon_key: StringName, _origin: Vector3, _directions: PackedVector3Array
) -> void:
	if shooter_id != _body.id or _holstered:
		return
	# A remote player's marker switches are not sent over the network, but every shot says
	# which marker fired it. Catch up here so the model in their hand is never the wrong one.
	if _current == null or _current.key != weapon_key:
		var carried: WeaponDef = _mount.find(weapon_key) if _mount != null else null
		if carried == null:
			carried = _body.ctx.catalog.find_weapon(weapon_key)
		if carried != null:
			_show(carried)
	_pop(_body.ctx.paint_color_for(shooter_id, _current))


## A body with no match around it (in a test or a showcase) still kicks and puffs.
func _on_fired_alone(def: WeaponDef, _origin: Vector3, _directions: PackedVector3Array) -> void:
	_pop(def.paint_color)


func _pop(color: Color) -> void:
	if _current == null:
		return
	var width: float = FLASH_WIDTH_ON_CAMERA if _on_camera else FLASH_WIDTH
	_flash.pop(color, width / maxf(_sway.global_basis.get_scale().x, 0.001))
	_motion.fire(clampf(_current.recoil_kick / NORMAL_RECOIL, 0.6, 1.7))


## Puts this marker's model in the hand.
func _show(def: WeaponDef) -> void:
	_current = def
	if shape != null:
		shape.free()
		shape = null
	_flash.position = Vector3.ZERO
	if def.model == null:
		return
	shape = def.model.instantiate() as Node3D
	shape.name = "Shape"
	shape.scale = def.model_scale
	_sway.add_child(shape)
	_flash.position = shape.transform * (shape.get_node(^"Muzzle") as Node3D).position
	_dress()


## Tints the marker with its holder's team colour. The one on the player's own camera casts
## no shadow.
func _dress() -> void:
	if shape == null:
		return
	var team: Color = Color.WHITE
	if _body != null and _body.ctx != null and _body.ctx.roster != null:
		team = _body.ctx.roster.team_color(_body.team_id)
	for node: Node in shape.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		part.material_override = _palette.marker_material(part, team, _on_camera)
		part.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if _on_camera
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		)


## Sizes the marker for where it is: life size in the player's own view (the camera shrinks
## the whole node), bigger than life in a body's hands.
func _fit() -> void:
	var own_scale: float = maxf(scale.x, 0.001)
	_hold.scale = Vector3.ONE * (1.0 if _on_camera else HAND_SIZE / own_scale)
	_hold.position = VIEW_REST if _on_camera else HAND_REST / own_scale
	_sway.rotation = _view_turn()
	_carry()


## Puts the marker at rest where it belongs, with no swing.
func _settle() -> void:
	_fit()
	if not _holstered:
		_swing(Vector3.ZERO, 0.0, Vector3.ZERO, 0.0, 0.0)


## Keeps a marker in a body's hands at that body's hip, however the head it hangs from is
## tipped. A crouching body is squashed, and its hand comes down with it.
func _carry() -> void:
	if _body == null or _on_camera or not is_inside_tree():
		return
	var squash: float = _body.model.scale.y if _body.model != null else 1.0
	var hand := Vector3(HAND_POINT.x, HAND_POINT.y * squash, HAND_POINT.z)
	_hold.global_position = _body.global_transform * hand


## One frame of life: asks the body what it is doing and moves the marker to suit.
func _advance(delta: float) -> void:
	var turn := Vector2.ZERO
	var speed: float = 0.0
	var climb: float = 0.0
	var on_floor: bool = true
	var sprinting: bool = false
	var aiming: bool = false
	if _on_camera and _body != null:
		var facing: Vector3 = global_rotation
		if _last_facing != Vector3.ZERO:
			turn = Vector2(
				-angle_difference(_last_facing.y, facing.y),
				angle_difference(_last_facing.x, facing.x)
			)
		_last_facing = facing
		speed = _body.mover.horizontal_speed()
		climb = _body.velocity.y
		on_floor = _body.is_on_floor()
		sprinting = _body.mover.is_sprinting and speed > 1.0
		aiming = _body.intent.aim and _current != null and _current.has_zoom()
	_motion.step(delta, turn, speed, climb, on_floor, sprinting, aiming)
	_moved = not _motion.is_still()
	var pose: Transform3D = _motion.pose()
	_sway.transform = Transform3D(pose.basis * Basis.from_euler(_view_turn()), pose.origin)


func _view_turn() -> Vector3:
	return VIEW_TURN if _on_camera else Vector3.ZERO


## Moves the marker from one pose to another. Positions are in this node's own units and
## tilts are radians about the side-to-side axis.
func _swing(
	from_position: Vector3, from_tilt: float, to_position: Vector3, to_tilt: float, seconds: float
) -> void:
	if _tween != null:
		_tween.kill()
	if not is_inside_tree() or seconds <= 0.0:
		_grip.position = to_position
		_grip.rotation.x = to_tilt
		return
	_grip.position = from_position
	_grip.rotation.x = from_tilt
	_tween = create_tween().set_parallel(true)
	_tween.set_process_mode(Tween.TWEEN_PROCESS_IDLE if _on_camera else Tween.TWEEN_PROCESS_PHYSICS)
	_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK if _on_camera else Tween.TRANS_CUBIC)
	_tween.tween_property(_grip, ^"position", to_position, seconds)
	_tween.tween_property(_grip, ^"rotation:x", to_tilt, seconds)
