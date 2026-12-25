extends Node
## Shared plumbing for the input drive tests: starts a small match with a local human,
## feeds fake pad, key and mouse events, and keeps the PASS / FAIL tally.

const MATCH_SCENE: PackedScene = preload("res://scenes/match.tscn")
const NUMBER_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4]
## Faster than any walk and slower than any sprint, whichever marker is in hand.
const HALF_WAY_TO_A_SPRINT := (Mover.WALK_SPEED + Mover.SPRINT_SPEED) * 0.5
const PAD := 0
const START_TIMEOUT_FRAMES := 1200
## A bare floor high above the map, so no wall or crate decides whether a check passes.
const FLOOR_CENTRE := Vector3(0.0, 80.0, 0.0)
const FLOOR_SIZE := Vector3(80.0, 1.0, 80.0)

var options := MatchOptions.new()
## The markers the driven body carries, in number-key order.
var kit: Array[WeaponDef] = []
var game: Match
var ctx: MatchContext
var body: Combatant
var brain: HumanBrain
var shots: int = 0
var toasts: Array[String] = []
## True when this run has a real display, so the mouse can be captured.
var has_display: bool = false

## Where the match first put the player, for going back to the real map.
var home: Transform3D

var _failures: int = 0
var _passes: int = 0
var _tag: String = "input"


## Starts the match and waits until play is live. Returns false if that never happens.
func start_match(tag: String) -> bool:
	_tag = tag
	options.team_size = 1
	options.fill_bots = true
	options.seed_value = 20261223
	# This test is about the brain. The HUD has its own (tests/ui), and its pause menu
	# would open over the hot-plug checks and stop the match.
	options.show_hud = false
	GameSettings.next_match = options
	game = MATCH_SCENE.instantiate() as Match
	add_child(game)
	for i: int in START_TIMEOUT_FRAMES:
		await get_tree().physics_frame
		if game.ctx != null and game.ctx.phase == MatchStage.Phase.PLAYING:
			break
	ctx = game.ctx
	if ctx == null or ctx.phase != MatchStage.Phase.PLAYING:
		check("match went live", false, "still not playing after %d frames" % START_TIMEOUT_FRAMES)
		return false
	body = ctx.local_combatant()
	brain = body.brain as HumanBrain if body != null else null
	if brain == null:
		check("local player has a HumanBrain", false, "local_combatant() or its brain is missing")
		return false
	_use_known_settings()
	_carry_a_marker_for_every_key()
	ctx.events.shot_fired.connect(_on_shot)
	ctx.events.toast.connect(func(text: String) -> void: toasts.append(text))
	freeze_bots()
	home = body.global_transform
	_build_floor()
	body.put_in_play(FLOOR_CENTRE + Vector3.UP * (FLOOR_SIZE.y * 0.5 + 0.05), 0.0)
	await frames(20)
	print(
		(
			"[%s] live: map=%s mode=%s display=%s"
			% [_tag, options.map_key, options.mode_key, has_display]
		)
	)
	return true


## This drive is about the buttons, so the body carries one marker for each number key
## instead of a match's two. The book is told too, or the next placement would undo it.
func _carry_a_marker_for_every_key() -> void:
	kit.assign(ctx.catalog.weapons.slice(0, NUMBER_KEYS.size()))
	ctx.loadouts.offer(body.id, [kit[0]], kit.slice(1))
	body.weapon_mount.set_loadout(kit, kit[0].key)


## Takes the brains out of the bots so they stand still and never shoot.
func freeze_bots() -> void:
	for combatant: Combatant in ctx.combatants.all():
		if combatant.id != ctx.local_id:
			combatant.set_brain(null)


## Shipped bindings and look values, whatever this machine has saved.
func _use_known_settings() -> void:
	InputRemap.reset_to_defaults()
	var defaults := LookSettings.new()
	for field: StringName in InputPrefs.LOOK_FIELDS:
		brain.look.settings.set(field, defaults.get(field))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	has_display = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _build_floor() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.name = "TestFloor"
	floor_body.collision_layer = PhysicsLayers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = FLOOR_SIZE
	shape.shape = box
	floor_body.add_child(shape)
	ctx.world.add_child(floor_body)
	floor_body.global_position = FLOOR_CENTRE


## Puts the player back where the match first spawned them, on the real map.
func go_home() -> void:
	body.put_in_play(home.origin, home.basis.get_euler().y)
	await frames(20)


func first_bot() -> Combatant:
	for combatant: Combatant in ctx.combatants.all():
		if combatant.id != ctx.local_id:
			return combatant
	return null


func frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func check(what: String, passed: bool, detail: String = "") -> void:
	if passed:
		_passes += 1
		print("[%s] PASS %s" % [_tag, what])
	else:
		_failures += 1
		print("[%s] FAIL %s%s" % [_tag, what, "" if detail.is_empty() else ": " + detail])


func note(text: String) -> void:
	print("[%s] NOTE %s" % [_tag, text])


func finish() -> void:
	release_everything()
	print("[%s] %d passed, %d failed" % [_tag, _passes, _failures])
	print("[%s] %s" % [_tag, "PASS" if _failures == 0 else "FAILED"])
	get_tree().quit(0 if _failures == 0 else 1)


func pad_axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = PAD
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)


func pad_button(index: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = PAD
	event.button_index = index
	event.pressed = pressed
	Input.parse_input_event(event)


## Press, hold for a few frames, let go.
func pad_tap(index: JoyButton, hold_frames: int = 3) -> void:
	pad_button(index, true)
	await frames(hold_frames)
	pad_button(index, false)
	await frames(2)


func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func key_tap(code: Key, hold_frames: int = 3) -> void:
	key(code, true)
	await frames(hold_frames)
	key(code, false)
	await frames(2)


func mouse_button(index: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	Input.parse_input_event(event)


func mouse_move(relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = relative
	Input.parse_input_event(event)


## Lets go of every stick, trigger, button and key a test may have left held.
func release_everything() -> void:
	for axis: JoyAxis in [
		JOY_AXIS_LEFT_X,
		JOY_AXIS_LEFT_Y,
		JOY_AXIS_RIGHT_X,
		JOY_AXIS_RIGHT_Y,
		JOY_AXIS_TRIGGER_LEFT,
		JOY_AXIS_TRIGGER_RIGHT,
	]:
		pad_axis(axis, 0.0)
	for action: StringName in InputRemap.actions():
		Input.action_release(action)
	PadRumble.stop(PAD)


## Holds whatever is already pressed for some frames and reports the travel along a
## direction, and the best speed reached along it. Speed still shows the push if a wall
## cuts the travel short.
func travel(direction: Vector3, frame_count: int) -> Vector2:
	var start: Vector3 = body.global_position
	var peak: float = 0.0
	for i: int in frame_count:
		await get_tree().physics_frame
		peak = maxf(peak, body.velocity.dot(direction))
	return Vector2((body.global_position - start).dot(direction), peak)


func moved(result: Vector2) -> bool:
	return result.x > 0.4 and result.y > 3.0


func travel_text(result: Vector2) -> String:
	return "moved %.2f m, best speed %.1f m/s" % [result.x, result.y]


func forward() -> Vector3:
	return -body.global_transform.basis.z


func right() -> Vector3:
	return body.global_transform.basis.x


func flat_speed() -> float:
	return body.mover.horizontal_speed()


func _on_shot(
	shooter_id: int, _key: StringName, _origin: Vector3, _dirs: PackedVector3Array
) -> void:
	if shooter_id == ctx.local_id:
		shots += 1
