class_name Combatant
extends CharacterBody3D
## One body on the field. People, bots and remote players all use this scene.
## What makes them different is the Brain plugged in.

signal status_changed(status: Status)

enum Status { HOLD, IN_PLAY, OUT }

const EYE_HEIGHT_STAND := 1.6
const EYE_HEIGHT_CROUCH := 1.0
const EYE_LERP_SPEED := 12.0

var id: int = -1
var display_name: String = ""
var team_id: int = TeamRoster.NO_TEAM
var status: Status = Status.HOLD
var ctx: MatchContext
var intent := CombatantIntent.new()
var brain: Brain
## True if this machine decides when this body is tagged.
var is_locally_owned: bool = true
var last_shooter_id: int = -1

var _protected_left: float = 0.0

@onready var mover: Mover = $Mover
@onready var navigator: Navigator = $Navigator
@onready var head: Node3D = $Head
@onready var weapon_mount: WeaponMount = $Head/WeaponMount
@onready var model: Node3D = $Model
@onready var animator: CharacterAnimator = $CharacterAnimator
@onready var skin: TeamSkin = $TeamSkin
@onready var _shape_node: CollisionShape3D = $CollisionShape3D
@onready var _agent: NavigationAgent3D = $NavigationAgent3D


func _ready() -> void:
	mover.bind(self, _shape_node)
	navigator.bind(self, _agent)
	animator.bind(model)
	skin.bind(self)
	weapon_mount.fired.connect(_on_weapon_fired)
	_apply_layers()


func setup(
	p_ctx: MatchContext, p_id: int, p_name: String, p_team_id: int, locally_owned: bool
) -> void:
	ctx = p_ctx
	id = p_id
	display_name = p_name
	team_id = p_team_id
	is_locally_owned = locally_owned
	name = "Combatant%d" % id


func set_brain(new_brain: Brain) -> void:
	if brain != null:
		brain.detach()
		brain.queue_free()
	brain = new_brain
	if brain != null:
		add_child(brain)
		brain.attach(self)
		brain.on_status_changed(status)


func is_in_play() -> bool:
	return status == Status.IN_PLAY


func is_protected() -> bool:
	return _protected_left > 0.0


func eye_position() -> Vector3:
	return head.global_position


func aim_direction() -> Vector3:
	return -head.global_transform.basis.z


func chest_position() -> Vector3:
	return global_position + Vector3.UP * (0.65 if mover.is_crouching else 1.0)


## Takes this body out of play. Only TagAuthority calls this. The body is gone at once:
## nothing is left standing to hide behind. PoofService marks the spot with a puff.
func tag_out(shooter_id: int, _hit_position: Vector3) -> void:
	if status != Status.IN_PLAY:
		return
	last_shooter_id = shooter_id
	_set_status(Status.OUT)
	intent.stop()
	visible = false


## Puts this body back in play at a spot, facing yaw.
func put_in_play(position: Vector3, yaw: float) -> void:
	_place(position, yaw)
	_take_loadout()
	weapon_mount.refill_all()
	visible = true
	_protected_left = ctx.return_rules().protection_seconds
	_set_status(Status.IN_PLAY)


## Moves this body somewhere without changing whether it is in play, out or held.
func teleport(position: Vector3, yaw: float) -> void:
	_place(position, yaw)


## Freezes this body at a spot, for countdowns.
func hold_at(position: Vector3, yaw: float) -> void:
	_place(position, yaw)
	_take_loadout()
	weapon_mount.refill_all()
	visible = true
	_set_status(Status.HOLD)


func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	_protected_left = maxf(_protected_left - delta, 0.0)
	if brain != null:
		brain.think(delta, intent)
		if status == Status.HOLD:
			# Frozen for a countdown: you can look around but nothing else.
			intent.stop()
		if brain.drives_transform():
			mover.set_crouch(intent.crouch)
		else:
			mover.step(intent, delta)
	_update_head(delta)
	_update_weapon(delta)
	var grounded: bool = is_on_floor()
	if brain != null and brain.drives_transform():
		grounded = brain.reports_on_floor()
	animator.set_locomotion(mover.horizontal_speed(), mover.is_crouching, grounded)
	animator.set_aim_pitch(intent.look_pitch)


func _update_head(delta: float) -> void:
	var eye: float = EYE_HEIGHT_CROUCH if mover.is_crouching else EYE_HEIGHT_STAND
	head.position.y = lerpf(head.position.y, eye, clampf(EYE_LERP_SPEED * delta, 0.0, 1.0))
	head.rotation.x = clampf(intent.look_pitch, -Mover.PITCH_LIMIT, Mover.PITCH_LIMIT)


## Picks up the markers chosen for this life, if they are not the ones already carried.
func _take_loadout() -> void:
	var defs: Array[WeaponDef] = ctx.loadouts.defs_for(id)
	if not defs.is_empty() and not weapon_mount.holds(defs):
		weapon_mount.set_loadout(defs, defs[0].key)


func _update_weapon(delta: float) -> void:
	weapon_mount.tick(delta)
	if status == Status.HOLD:
		# Waiting for the whistle: a change of mind shows in your hands straight away.
		_take_loadout()
	var held: WeaponDef = weapon_mount.current
	# A light marker runs faster.
	mover.marker_scale = held.move_scale if held != null else 1.0
	if intent.weapon_key != &"":
		weapon_mount.equip(intent.weapon_key)
		intent.weapon_key = &""
	if intent.weapon_cycle != 0:
		weapon_mount.cycle(intent.weapon_cycle)
		intent.weapon_cycle = 0
	if status != Status.IN_PLAY or not ctx.is_playing():
		return
	if intent.reload:
		weapon_mount.start_reload()
	if intent.fire:
		# Paintballs start at the eye, not ahead of it, so hugging a thin wall can't shoot
		# through it.
		weapon_mount.try_fire(eye_position(), _fire_direction(), ctx.rng)


## Straight out of the eyes, unless the brain says the crosshair is resting somewhere else
## (the third-person camera sits off to one side, so "forward" would miss what it points at).
func _fire_direction() -> Vector3:
	if not intent.has_aim_point:
		return aim_direction()
	var toward: Vector3 = intent.aim_point - eye_position()
	return toward.normalized() if toward.length_squared() > 0.25 else aim_direction()


func _on_weapon_fired(def: WeaponDef, origin: Vector3, directions: PackedVector3Array) -> void:
	# Shooting gives up your spawn protection.
	_protected_left = 0.0
	animator.play_fire()
	ctx.report_shot(self, def, origin, directions)


func _place(position: Vector3, yaw: float) -> void:
	global_position = position
	rotation.y = yaw
	intent.stop()
	intent.look_yaw = yaw
	intent.look_pitch = 0.0
	intent.crouch = false
	mover.reset()
	animator.reset_pose()
	if brain != null:
		brain.on_placed(yaw)
	# A teleport, not a move: don't let the renderer slide us across the map.
	reset_physics_interpolation()


func _set_status(new_status: Status) -> void:
	if new_status == status:
		return
	status = new_status
	_apply_layers()
	status_changed.emit(status)
	if brain != null:
		brain.on_status_changed(status)


func _apply_layers() -> void:
	collision_layer = PhysicsLayers.OUT if status == Status.OUT else PhysicsLayers.COMBATANT
	collision_mask = PhysicsLayers.WORLD
