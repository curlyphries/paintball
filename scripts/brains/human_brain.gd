class_name HumanBrain
extends Brain
## Turns the local player's keyboard, mouse or controller into an intent, and owns their camera.
## This is the only script that reads gameplay actions. Every action has a key and a pad
## binding, so the player can swap devices mid-match without a menu: whichever is touched works.
##
## Device differences that live here: crouch is hold on a key and toggle on a pad, and a
## click of the left stick keeps you sprinting until you stop pushing forward.
## Look comes from LookInput and is applied once per physics frame. The camera is pointed
## on every drawn frame so turning looks smooth on fast screens.

const WEAPON_ACTIONS: Array[StringName] = [
	&"weapon_1",
	&"weapon_2",
	&"weapon_3",
	&"weapon_4",
]
## How far the camera can tip while it orbits the spot where its body was tagged.
const ORBIT_PITCH_LIMIT := 1.0
## Pushing forward less than this ends a stick-click sprint.
const SPRINT_FORWARD_MIN := 0.1

var look := LookInput.new()
var glyphs: InputGlyphs
var camera: PlayerCamera

var _ctx: MatchContext
var _settings: LookSettings
var _slowdown := AimSlowdown.new()
var _slow_multiplier: float = 1.0
var _yaw: float = 0.0
var _pitch: float = 0.0
## Camera swing around the body while it is out: x yaw, y pitch.
var _orbit: Vector2 = Vector2.ZERO
var _wants_first_person: bool = true
var _zoomed: bool = false
var _pad := PadLatches.new()
## True from the click that re-captured the mouse until that button is let go.
var _fire_swallowed: bool = false
var _pad_lost: bool = false
var _capture := CaptureWatch.new()
var _watch := OutWatch.new()
var _was_blocked: bool = false


func configure(ctx: MatchContext) -> void:
	_ctx = ctx
	_settings = InputPrefs.look_settings()
	look.settings = _settings


func attach(p_body: Combatant) -> void:
	super.attach(p_body)
	_yaw = p_body.rotation.y
	glyphs = InputGlyphs.new()
	glyphs.name = "Glyphs"
	add_child(glyphs)
	camera = PlayerCamera.new()
	camera.name = "PlayerCamera"
	body.head.add_child(camera)
	var marker_model: Node3D = body.weapon_mount.get_node_or_null(^"WeaponModel") as Node3D
	camera.setup(body.head, body.model, marker_model, body)
	_watch.setup(_ctx, body)
	camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	body.weapon_mount.fired.connect(_on_fired)
	_ctx.events.combatant_tagged.connect(_on_tagged)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func detach() -> void:
	if body != null:
		body.weapon_mount.fired.disconnect(_on_fired)
		_ctx.events.combatant_tagged.disconnect(_on_tagged)
		Input.joy_connection_changed.disconnect(_on_joy_connection_changed)
	_set_pad_lost(false)
	if is_instance_valid(camera):
		camera.release()
		camera.queue_free()
	super.detach()


func on_status_changed(status: Combatant.Status) -> void:
	_orbit = Vector2.ZERO
	if status == Combatant.Status.OUT:
		return
	_watch.stop()
	camera.follow(body.head, body)
	_pad.clear()
	look.clear()
	camera.clear_recoil()


## True if the player is looking through the body's eyes right now.
func is_first_person() -> bool:
	return camera.first_person


## True while the player is looking down a scope.
func is_scoped() -> bool:
	return camera.scoped


## True while aim slowdown is holding the stick back.
func is_aim_slowed() -> bool:
	return _slowdown.is_slowing()


func _input(event: InputEvent) -> void:
	if body == null:
		return
	if _pad_lost and InputGlyphs.is_deliberate_press(event):
		_set_pad_lost(false)
	if _ctx.is_input_blocked():
		return
	var captured: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion:
		if captured:
			look.add_mouse_motion((event as InputEventMouseMotion).relative)
	elif event is InputEventMouseButton and event.is_pressed() and not captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_fire_swallowed = event.is_action(&"shoot")
	if event.is_action_pressed(&"toggle_camera") and not _is_out_view():
		_wants_first_person = not _wants_first_person
	_pad.note_event(event)


func think(delta: float, intent: CombatantIntent) -> void:
	_follow_placement()
	var blocked: bool = _ctx.is_input_blocked()
	var out_view: bool = _is_out_view()
	var turn: Vector2 = _take_turn(delta, blocked)
	if out_view:
		_swing_orbit(turn)
	else:
		_yaw = wrapf(_yaw + turn.x, -PI, PI)
		_pitch += turn.y
	_pitch = clampf(_pitch - camera.recover_recoil(delta), -Mover.PITCH_LIMIT, Mover.PITCH_LIMIT)
	intent.look_yaw = _yaw
	intent.look_pitch = _pitch
	_note_block_change(blocked)
	if blocked or out_view:
		intent.stop()
		return
	_read_actions(intent)
	# In third person the camera is off to one side, so tell the body what the crosshair is on.
	intent.has_aim_point = not camera.first_person
	if intent.has_aim_point:
		intent.aim_point = camera.crosshair_point()


## Housekeeping for menus opening and closing over the match.
func _note_block_change(blocked: bool) -> void:
	if _pad_lost and not _ctx.is_blocked_by(MatchContext.BLOCK_PAD_LOST):
		# The pause menu let play go on, so the pad counts as back.
		_pad_lost = false
	if _was_blocked and not blocked:
		_pad.clear()
	_was_blocked = blocked


func _physics_process(delta: float) -> void:
	if body == null:
		return
	# In the countdown and between rounds too: the pause menu knows when it may open.
	if _capture.lost(_ctx.is_input_blocked()):
		_ctx.events.pause_requested.emit()
	if _is_out_view():
		_watch_while_out(delta)
	if body.status != Combatant.Status.IN_PLAY and not _ctx.is_input_blocked():
		LoadoutPick.read(_ctx, body.id, WEAPON_ACTIONS, not _watch.is_riding())
		if body.status == Combatant.Status.OUT and Input.is_action_just_pressed(&"jump"):
			# "Put me back in." The match decides whether that is allowed yet.
			_ctx.events.return_requested.emit(body.id)
	_update_view()


func _process(_delta: float) -> void:
	if body == null:
		return
	# Show the turn that the next physics frame is about to make, so the view never waits.
	var ahead: Vector2 = Vector2.ZERO
	if not _ctx.is_input_blocked():
		var seconds: float = (
			Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
		)
		ahead = look.preview(seconds, camera.fov(), _zoomed, _slow_multiplier)
	if _is_out_view() and _watch.is_facing_shooter():
		camera.aim(_watch.shooter_yaw(), OutWatch.FACE_SHOOTER_PITCH)
	elif _is_out_view():
		var watched: Combatant = _watch.anchor()
		var pitch: float = clampf(_orbit.y + ahead.y, -ORBIT_PITCH_LIMIT, ORBIT_PITCH_LIMIT)
		camera.aim(watched.rotation.y + _orbit.x + ahead.x, pitch)
	else:
		var pitch: float = clampf(_pitch + ahead.y, -Mover.PITCH_LIMIT, Mover.PITCH_LIMIT)
		camera.aim(_yaw + ahead.x, pitch)


## The match places bodies (spawns, new rounds, coming back after a tag) without asking the
## brain. When the body is not facing where this brain last pointed it, face the new way.
func _follow_placement() -> void:
	if absf(angle_difference(_yaw, body.rotation.y)) <= 0.001:
		return
	_yaw = body.rotation.y
	_pitch = 0.0
	look.clear()


## This frame's look from whichever device moved, in radians.
func _take_turn(delta: float, blocked: bool) -> Vector2:
	look.pad_device = glyphs.pad_device
	if blocked:
		look.clear()
		_slow_multiplier = _slowdown.advance(delta, false, _settings.aim_slowdown_factor)
		return Vector2.ZERO
	_slow_multiplier = _slowdown.advance(
		delta, _crosshair_on_enemy(), _settings.aim_slowdown_factor
	)
	return look.take(delta, camera.fov(), _zoomed, _slow_multiplier)


func _read_actions(intent: CombatantIntent) -> void:
	intent.move = Input.get_vector(&"move_left", &"move_right", &"move_back", &"move_forward")
	if intent.move.y < SPRINT_FORWARD_MIN:
		_pad.sprint = false
	intent.sprint = _pad.sprint or Input.is_action_pressed(&"sprint")
	intent.jump = Input.is_action_just_pressed(&"jump")
	var key_crouch: bool = CrouchKeys.held() and not _pad.crouch_held
	if key_crouch or intent.jump:
		_pad.crouch = false
	intent.crouch = _pad.crouch or key_crouch
	var trigger: bool = Input.is_action_pressed(&"shoot")
	if not trigger:
		_fire_swallowed = false
	intent.fire = trigger and not _fire_swallowed
	intent.aim = Input.is_action_pressed(&"aim")
	intent.reload = Input.is_action_just_pressed(&"reload")
	for slot: int in WEAPON_ACTIONS.size():
		if Input.is_action_just_pressed(WEAPON_ACTIONS[slot]):
			# An empty slot gives an empty key, which the body ignores.
			intent.weapon_key = body.weapon_mount.slot_key(slot)
	if Input.is_action_just_pressed(&"next_weapon"):
		intent.weapon_cycle = 1
	elif Input.is_action_just_pressed(&"prev_weapon"):
		intent.weapon_cycle = -1


## Picks first or third person, the zoom and the field of view for the state the body is in.
func _update_view() -> void:
	var first: bool = _wants_first_person and not _is_out_view()
	camera.set_first_person(first)
	var marker: WeaponDef = body.weapon_mount.current
	_zoomed = first and body.intent.aim and marker != null and marker.has_zoom()
	camera.set_scoped(_zoomed and marker.scope)
	if _zoomed:
		camera.target_fov = marker.zoom_fov
	elif body.mover.is_sliding:
		camera.target_fov = PlayerCamera.SLIDE_FOV
	elif body.mover.is_sprinting and body.mover.horizontal_speed() > 1.0:
		camera.target_fov = PlayerCamera.SPRINT_FOV
	else:
		camera.target_fov = PlayerCamera.BASE_FOV


## True while the body is out: the camera pulls back to third person and looking only
## swings it around the spot.
func _is_out_view() -> bool:
	return body.status == Combatant.Status.OUT


## Out of play: hold on the shooter for a moment, then ride with a teammate if nobody
## comes back this round. The marker buttons step through teammates.
func _watch_while_out(delta: float) -> void:
	_watch.advance(delta)
	if not _ctx.is_input_blocked():
		if Input.is_action_just_pressed(&"next_weapon"):
			_watch.cycle(1)
		elif Input.is_action_just_pressed(&"prev_weapon"):
			_watch.cycle(-1)
	var watched: Combatant = _watch.anchor()
	camera.follow(watched.head, watched)


func _swing_orbit(turn: Vector2) -> void:
	_orbit.x = wrapf(_orbit.x + turn.x, -PI, PI)
	_orbit.y = clampf(_orbit.y + turn.y, -ORBIT_PITCH_LIMIT, ORBIT_PITCH_LIMIT)


## Aim slowdown's test: pad in hand, an enemy in play close to the crosshair, and nothing
## solid in the way. At most one ray per physics frame.
func _crosshair_on_enemy() -> bool:
	if not _settings.aim_slowdown_enabled or not glyphs.is_gamepad() or not body.is_in_play():
		return false
	var feet := PackedVector3Array()
	var heights := PackedFloat32Array()
	for enemy: Combatant in _ctx.combatants.enemies_of_team(body.team_id):
		feet.append(enemy.global_position)
		heights.append(Mover.CROUCH_HEIGHT if enemy.mover.is_crouching else Mover.STAND_HEIGHT)
	var origin: Vector3 = camera.aim_origin()
	var forward: Vector3 = camera.aim_forward()
	var index: int = AimSlowdown.pick(origin, forward, feet, heights)
	if index < 0:
		return false
	var point: Vector3 = AimSlowdown.aim_point(origin, forward, feet[index], heights[index])
	return camera.has_clear_view(point)


func _can_rumble() -> bool:
	return _settings.rumble_enabled and glyphs.is_gamepad()


func _on_fired(def: WeaponDef, _origin: Vector3, _directions: PackedVector3Array) -> void:
	# The kick moves the aim itself. Some of it drifts back.
	_pitch = clampf(_pitch + def.recoil_kick, -Mover.PITCH_LIMIT, Mover.PITCH_LIMIT)
	camera.add_recoil(def.recoil_kick)
	if _can_rumble():
		PadRumble.fire(glyphs.pad_device)


func _on_tagged(victim_id: int, shooter_id: int, _position: Vector3) -> void:
	if victim_id != body.id:
		return
	_watch.on_tagged(shooter_id)
	if _can_rumble():
		PadRumble.tagged(glyphs.pad_device)


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		_ctx.events.toast.emit("Controller connected: %s" % Input.get_joy_name(device))
		if glyphs.pad_device < 0:
			glyphs.pad_device = device
		return
	var was_in_use: bool = glyphs.is_gamepad() and glyphs.pad_device == device
	glyphs.forget_pad(device)
	_ctx.events.toast.emit("Controller disconnected")
	# Alone, the game waits for you. Online it cannot, so the toast is all you get.
	if was_in_use and _is_solo():
		_set_pad_lost(true)


## Blocks play after the pad in use drops out, until any key or button is pressed.
func _set_pad_lost(lost: bool) -> void:
	if lost == _pad_lost or _ctx == null:
		return
	_pad_lost = lost
	_ctx.block_input(MatchContext.BLOCK_PAD_LOST, lost)


func _is_solo() -> bool:
	for id: int in _ctx.roster.all_members():
		if id != _ctx.local_id and not _ctx.roster.is_bot(id):
			return false
	return true
