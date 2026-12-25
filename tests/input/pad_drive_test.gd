extends "res://tests/input/slide_checks.gd"
## Plays a real match through fake controller events, then through keyboard and mouse.
##   tools/godot.sh --headless --fixed-fps 60 res://tests/input/pad_drive_test.tscn -- [map=key]
## It ends with you being tagged, vanishing and coming back somewhere new. Add
## tagged=base to end with coming back at your own base.
## Prints one PASS or FAIL line per check and exits 1 if any failed.
## It runs in a save folder of its own.
## Under --headless the mouse cannot be captured, so the mouse checks say so in a NOTE and
## feed the look and the trigger in one step later. On a display (xvfb) they use real events.


func _ready() -> void:
	if not WalkHome.is_here():
		get_tree().quit(await WalkHome.run_again(get_tree()))
		return
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=")
		if parts.size() == 2 and parts[0] == "map":
			options.map_key = StringName(parts[1])
		elif argument == "tagged=base":
			options.when_tagged = MatchOptions.WhenTagged.AT_BASE
	if not await start_match("pad"):
		finish()
		return
	await _pad_moves()
	await _pad_looks()
	await _pad_fires_and_reloads()
	await _pad_buttons()
	await _pad_sprints()
	await _pad_zooms()
	await _pad_aim_slowdown()
	await _switches_devices_mid_match()
	await _keyboard_moves()
	await _keyboard_sprints_and_toggles_view()
	await _keyboard_slides()
	await _keyboard_picks_markers()
	await _mouse_looks()
	await _mouse_fires()
	await _mouse_zooms()
	await _blocked_input_does_nothing()
	await _pad_unplugged()
	await _tagged_poofs_and_comes_back()
	finish()


func _blocked_input_does_nothing() -> void:
	ctx.block_input(&"test_menu", true)
	var start: Vector3 = body.global_position
	var yaw: float = body.rotation.y
	var camera_yaw: float = brain.camera.global_rotation.y
	shots = 0
	key(KEY_W, true)
	pad_axis(JOY_AXIS_RIGHT_X, 1.0)
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_move_mouse(Vector2(300.0, 0.0))
	await frames(30)
	check("menu open: you do not move", body.global_position.distance_to(start) < 0.05)
	check("menu open: you do not turn", is_equal_approx(body.rotation.y, yaw))
	check(
		"menu open: the camera stays where it was",
		absf(angle_difference(camera_yaw, brain.camera.global_rotation.y)) < 0.001
	)
	check("menu open: you do not fire", shots == 0, "%d shots" % shots)
	pad_axis(JOY_AXIS_RIGHT_X, 0.0)
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await frames(3)
	ctx.block_input(&"test_menu", false)
	await frames(20)
	check("menu closed: held W moves you again", body.global_position.distance_to(start) > 0.5)
	check(
		"menu closed: mouse travel from behind the menu is thrown away",
		absf(angle_difference(yaw, body.rotation.y)) < 0.001
	)
	key(KEY_W, false)
	await frames(20)


## Nothing fake can unplug a pad, so this calls the same signal Godot fires when one drops.
func _pad_unplugged() -> void:
	note("hot-plug: joy_connection_changed is emitted by the test, no device is involved")
	toasts.clear()
	Input.joy_connection_changed.emit(PAD, true)
	check(
		"hot-plug: connecting shows a toast",
		toasts.size() == 1 and toasts[0].begins_with("Controller connected: "),
		str(toasts)
	)
	await pad_tap(JOY_BUTTON_DPAD_UP)
	toasts.clear()
	Input.joy_connection_changed.emit(PAD, false)
	check(
		"hot-plug: disconnecting shows a toast", toasts == ["Controller disconnected"], str(toasts)
	)
	check("hot-plug: losing the pad in use blocks play in a solo match", ctx.is_input_blocked())
	check("hot-plug: prompts fall back to keys", not brain.glyphs.is_gamepad())
	await frames(10)
	check("hot-plug: play stays blocked until something is pressed", ctx.is_input_blocked())
	await key_tap(KEY_Q)
	check("hot-plug: any key press hands play back", not ctx.is_input_blocked())
	Input.joy_connection_changed.emit(PAD, false)
	check(
		"hot-plug: losing a pad that is not in use does not block play", not ctx.is_input_blocked()
	)


func _tagged_poofs_and_comes_back() -> void:
	var bot: Combatant = first_bot()
	await go_home()
	await pad_tap(JOY_BUTTON_DPAD_UP)
	PadRumble.stop(PAD)
	ctx.tags.apply_tag(body.id, bot.id, body.chest_position())
	var buzz: Vector2 = Input.get_joy_vibration_strength(PAD)
	check(
		"tagged: the pad is asked for a long strong buzz",
		(
			is_equal_approx(buzz.x, PadRumble.TAGGED_WEAK)
			and is_equal_approx(buzz.y, PadRumble.TAGGED_STRONG)
		),
		"asked for %s" % buzz
	)
	var tagged_at: Vector3 = body.global_position
	await frames(10)
	check("tagged: you are out", body.status == Combatant.Status.OUT)
	check("tagged: the camera pulls back to third person", not brain.is_first_person())
	check("tagged: your body is gone at once", not body.is_visible_in_tree())
	await _out_camera_swings()
	check(
		"tagged: nothing moves your body while you are out",
		body.global_position.distance_to(tagged_at) < 0.1,
		"%.1f m" % body.global_position.distance_to(tagged_at)
	)
	await _waits_out_the_hold()
	var moved: float = body.global_position.distance_to(tagged_at)
	if ctx.comes_back_at_base(body.team_id):
		# The test tags you while you stand at your own spawn, so there may be no distance
		# to cover. What matters is where you come back in.
		check(
			"back in: at your own base",
			ctx.map.is_in_base(body.team_id, body.global_position),
			str(body.global_position.snapped(Vector3.ONE * 0.1))
		)
	else:
		check("back in: somewhere new, not where you were tagged", moved > 6.0, "%.1f m" % moved)
	check("back in: your body can be seen again", body.is_visible_in_tree())
	await _back_in_play()


func _waits_out_the_hold() -> void:
	# A press before you are ready is not a way back in.
	await pad_tap(JOY_BUTTON_A)
	var waited: int = 0
	while game.comebacks.hold_left(body.id) < 0.0 and waited < 2400:
		await frames(10)
		waited += 10
	check(
		"tagged: after the wait you are held ready, still out",
		body.status == Combatant.Status.OUT and game.comebacks.hold_left(body.id) > 8.0,
		"after %d frames, %.1f s of hold left" % [waited, game.comebacks.hold_left(body.id)]
	)
	await frames(30)
	check("tagged: the hold waits for you", body.status == Combatant.Status.OUT)
	await pad_tap(JOY_BUTTON_A)
	check(
		"tagged: the jump button puts you back in at once",
		body.status == Combatant.Status.IN_PLAY,
		"still out after pressing A"
	)


func _back_in_play() -> void:
	await frames(5)
	check(
		"back in: first person again with your body hidden",
		brain.is_first_person() and not body.model.visible
	)
	check(
		"back in: the camera faces the way the body faces",
		absf(angle_difference(brain.camera.global_rotation.y, body.rotation.y)) < 0.01
	)
	check("back in: looking level", absf(body.head.rotation.x) < 0.01)


func _out_camera_swings() -> void:
	# For its first moment out the camera is held on whoever tagged you, and the stick
	# does not move it. The swing is checked once that moment is over.
	await frames(ceili(OutWatch.FACE_SHOOTER_SECONDS * 60.0))
	shots = 0
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	pad_axis(JOY_AXIS_RIGHT_X, 1.0)
	await frames(20)
	var swing: float = angle_difference(body.rotation.y, brain.camera.global_rotation.y)
	check(
		"tagged: the right stick swings the camera around your body",
		absf(swing) > 0.5,
		"camera is %.2f rad off the body" % swing
	)
	check("tagged: you cannot fire", shots == 0, "%d shots" % shots)
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	pad_axis(JOY_AXIS_RIGHT_X, 0.0)
