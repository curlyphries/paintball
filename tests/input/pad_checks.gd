extends "res://tests/input/drive_harness.gd"
## The controller half of the input drive test: every check here feeds fake pad events
## (InputEventJoypadMotion, InputEventJoypadButton) into a live match. pad_drive_test.gd runs them.

const STICK_YAW_RATE := 3.2
const STICK_PITCH_RATE := 2.2


func _pad_moves() -> void:
	var ahead: Vector3 = forward()
	pad_axis(JOY_AXIS_LEFT_Y, -1.0)
	var went: Vector2 = await travel(ahead, 30)
	check("pad: left stick up walks forward", moved(went), travel_text(went))
	check("pad: touching the pad makes it the device in use", brain.glyphs.is_gamepad())
	check("pad: prompts name pad buttons", brain.glyphs.text_for(&"reload") == "X")
	pad_axis(JOY_AXIS_LEFT_Y, 0.0)
	await frames(20)
	check("pad: letting go stops", flat_speed() < 0.1, "speed %.2f" % flat_speed())
	pad_axis(JOY_AXIS_LEFT_X, 1.0)
	went = await travel(right(), 30)
	check("pad: left stick right strafes right", moved(went), travel_text(went))
	pad_axis(JOY_AXIS_LEFT_X, 0.0)
	await frames(20)
	pad_axis(JOY_AXIS_LEFT_Y, -0.5)
	await frames(30)
	var half: float = flat_speed()
	check("pad: half tilt walks slower than full", half > 0.5 and half < 4.0, "speed %.2f" % half)
	pad_axis(JOY_AXIS_LEFT_Y, -0.15)
	await frames(30)
	check(
		"pad: stick inside the dead zone does not move you",
		flat_speed() < 0.1,
		"speed %.2f" % flat_speed()
	)
	pad_axis(JOY_AXIS_LEFT_Y, 0.0)
	await frames(5)


func _pad_looks() -> void:
	var yaw: float = body.rotation.y
	pad_axis(JOY_AXIS_RIGHT_X, 1.0)
	await frames(20)
	pad_axis(JOY_AXIS_RIGHT_X, 0.0)
	await frames(3)
	var turned: float = angle_difference(yaw, body.rotation.y)
	var expected: float = -STICK_YAW_RATE * 20.0 / 60.0
	check(
		"pad: right stick right turns right",
		absf(turned - expected) < 0.12,
		"turned %.3f rad, expected about %.3f" % [turned, expected]
	)
	var pitch: float = body.head.rotation.x
	pad_axis(JOY_AXIS_RIGHT_Y, -1.0)
	await frames(15)
	pad_axis(JOY_AXIS_RIGHT_Y, 0.0)
	await frames(3)
	var tipped: float = body.head.rotation.x - pitch
	expected = STICK_PITCH_RATE * 15.0 / 60.0
	check(
		"pad: right stick up looks up",
		absf(tipped - expected) < 0.1,
		"pitched %.3f rad, expected about %.3f" % [tipped, expected]
	)
	var camera_yaw: float = brain.camera.global_rotation.y
	check(
		"pad: the camera faces where the body faces",
		absf(angle_difference(camera_yaw, body.rotation.y)) < 0.01,
		"camera %.3f body %.3f" % [camera_yaw, body.rotation.y]
	)
	yaw = body.rotation.y
	pad_axis(JOY_AXIS_RIGHT_X, 0.12)
	await frames(20)
	check("pad: right stick drift does not turn you", is_equal_approx(body.rotation.y, yaw))
	pad_axis(JOY_AXIS_RIGHT_X, 0.0)
	pad_axis(JOY_AXIS_RIGHT_Y, 1.0)
	await frames(15)
	pad_axis(JOY_AXIS_RIGHT_Y, 0.0)
	await frames(3)


func _pad_fires_and_reloads() -> void:
	shots = 0
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.2)
	await frames(10)
	check("pad: a resting finger on the trigger does not fire", shots == 0, "%d shots" % shots)
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await frames(3)
	var buzz: Vector2 = Input.get_joy_vibration_strength(PAD)
	await frames(40)
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await frames(3)
	check("pad: right trigger fires", shots >= 2, "%d shots in 43 frames" % shots)
	check(
		"pad: firing asks the pad for a short weak buzz",
		is_equal_approx(buzz.x, PadRumble.FIRE_WEAK) and is_zero_approx(buzz.y),
		"asked for %s" % buzz
	)
	var mount: WeaponMount = body.weapon_mount
	check("pad: shots used ammo", mount.ammo() < mount.current.magazine, "ammo %d" % mount.ammo())
	var before: int = shots
	await frames(30)
	check("pad: letting go of the trigger stops firing", shots == before)
	await pad_tap(JOY_BUTTON_X)
	check("pad: X starts a reload", mount.is_reloading())
	await frames(int(mount.current.reload_time * 60.0) + 10)
	check("pad: the reload fills the magazine", mount.ammo() == mount.current.magazine)


func _pad_buttons() -> void:
	await pad_tap(JOY_BUTTON_B)
	await frames(10)
	check("pad: B crouches and stays crouched after letting go", body.mover.is_crouching)
	await pad_tap(JOY_BUTTON_B)
	await frames(10)
	check("pad: B again stands up", not body.mover.is_crouching)
	pad_button(JOY_BUTTON_A, true)
	await frames(4)
	check(
		"pad: A jumps", body.velocity.y > 1.0 or not body.is_on_floor(), "vy %.2f" % body.velocity.y
	)
	pad_button(JOY_BUTTON_A, false)
	await frames(60)
	var weapons: Array[WeaponDef] = kit
	await pad_tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(
		"pad: RB picks the next marker",
		body.weapon_mount.current == weapons[1],
		"holding %s" % body.weapon_mount.current.key
	)
	await pad_tap(JOY_BUTTON_LEFT_SHOULDER)
	check(
		"pad: LB picks the previous marker",
		body.weapon_mount.current == weapons[0],
		"holding %s" % body.weapon_mount.current.key
	)
	await _pad_toggles_view()


func _pad_sprints() -> void:
	pad_axis(JOY_AXIS_LEFT_Y, -1.0)
	await frames(5)
	await pad_tap(JOY_BUTTON_LEFT_STICK)
	await frames(30)
	check(
		"pad: left stick click sprints and keeps sprinting after the click",
		body.mover.is_sprinting and flat_speed() > HALF_WAY_TO_A_SPRINT,
		"speed %.2f" % flat_speed()
	)
	check("sprinting widens the view", brain.camera.fov() > 78.0, "fov %.1f" % brain.camera.fov())
	pad_axis(JOY_AXIS_LEFT_Y, 0.0)
	await frames(20)
	pad_axis(JOY_AXIS_LEFT_Y, -1.0)
	await frames(20)
	check("pad: the sprint ends when you stop pushing forward", not body.mover.is_sprinting)
	pad_axis(JOY_AXIS_LEFT_Y, 0.0)
	await frames(40)
	check(
		"the view settles back to normal",
		absf(brain.camera.fov() - PlayerCamera.BASE_FOV) < 1.0,
		"fov %.1f" % brain.camera.fov()
	)


func _pad_zooms() -> void:
	pad_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await frames(30)
	var marker: WeaponDef = body.weapon_mount.current
	check(
		"pad: left trigger brings any marker up to its own aim view",
		marker.has_zoom() and absf(brain.camera.fov() - marker.zoom_fov) < 1.5,
		"fov %.1f, marker wants %.1f" % [brain.camera.fov(), marker.zoom_fov]
	)
	pad_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	var sniper: WeaponDef = ctx.catalog.weapon(&"sniper")
	var steps: int = kit.find(sniper)
	for i: int in steps:
		await pad_tap(JOY_BUTTON_RIGHT_SHOULDER)
	pad_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await frames(45)
	check(
		"pad: left trigger zooms the sniper",
		absf(brain.camera.fov() - sniper.zoom_fov) < 2.0,
		"fov %.1f, marker %s" % [brain.camera.fov(), body.weapon_mount.current.key]
	)
	var yaw: float = body.rotation.y
	pad_axis(JOY_AXIS_RIGHT_X, -1.0)
	await frames(12)
	pad_axis(JOY_AXIS_RIGHT_X, 0.0)
	await frames(2)
	var turned: float = angle_difference(yaw, body.rotation.y)
	var expected: float = STICK_YAW_RATE * 0.5 * 12.0 / 60.0
	check(
		"pad: the stick turns at half speed while zoomed",
		absf(turned - expected) < 0.06,
		"turned %.3f rad, expected about %.3f" % [turned, expected]
	)
	pad_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	for i: int in steps:
		await pad_tap(JOY_BUTTON_LEFT_SHOULDER)
	await frames(40)


func _pad_aim_slowdown() -> void:
	var bot: Combatant = first_bot()
	var bot_home: Vector3 = bot.global_position
	bot.global_position = body.global_position + forward() * 8.0
	await frames(2)
	pad_button(JOY_BUTTON_DPAD_UP, true)
	pad_button(JOY_BUTTON_DPAD_UP, false)
	await frames(12)
	check(
		"aim slowdown: on with an enemy in the crosshair and a pad in hand", brain.is_aim_slowed()
	)
	var yaw: float = body.rotation.y
	pad_axis(JOY_AXIS_RIGHT_X, 0.4)
	await frames(10)
	pad_axis(JOY_AXIS_RIGHT_X, 0.0)
	await frames(1)
	var turned: float = absf(angle_difference(yaw, body.rotation.y))
	var full: float = STICK_YAW_RATE * brain.look.settings.shape_axis(0.4) * 10.0 / 60.0
	var factor: float = brain.look.settings.aim_slowdown_factor
	check(
		"aim slowdown: the stick turns at the slowed rate, no faster and no pull",
		absf(turned - full * factor) < full * 0.08,
		"turned %.4f, full speed would be %.4f" % [turned, full]
	)
	await _aim_slowdown_needs_a_clear_view(bot)
	key(KEY_Q, true)
	key(KEY_Q, false)
	await frames(20)
	check("aim slowdown: off for keyboard and mouse", not brain.is_aim_slowed())
	pad_button(JOY_BUTTON_DPAD_UP, true)
	pad_button(JOY_BUTTON_DPAD_UP, false)
	brain.look.settings.aim_slowdown_enabled = false
	await frames(20)
	check("aim slowdown: off when the setting is off", not brain.is_aim_slowed())
	brain.look.settings.aim_slowdown_enabled = true
	bot.global_position = bot_home
	await frames(20)
	check("aim slowdown: off when nobody is in the crosshair", not brain.is_aim_slowed())


func _switches_devices_mid_match() -> void:
	pad_axis(JOY_AXIS_LEFT_Y, -1.0)
	await frames(10)
	check("switch: on the pad", brain.glyphs.is_gamepad() and brain.glyphs.text_for(&"jump") == "A")
	pad_axis(JOY_AXIS_LEFT_Y, 0.0)
	var ahead: Vector3 = forward()
	key(KEY_W, true)
	var went: Vector2 = await travel(ahead, 20)
	check("switch: W works straight after the pad, no menu", moved(went), travel_text(went))
	check(
		"switch: prompts change to keys",
		not brain.glyphs.is_gamepad() and brain.glyphs.text_for(&"jump") == "Space"
	)
	key(KEY_W, false)
	await frames(20)
	pad_axis(JOY_AXIS_LEFT_Y, 1.0)
	went = await travel(-ahead, 25)
	check("switch: and the pad works straight after the keyboard", moved(went), travel_text(went))
	check("switch: prompts change back to pad buttons", brain.glyphs.is_gamepad())
	pad_axis(JOY_AXIS_LEFT_Y, 0.0)
	await frames(20)


func _aim_slowdown_needs_a_clear_view(bot: Combatant) -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, 6.0, 0.3)
	shape.shape = box
	wall.add_child(shape)
	wall.collision_layer = PhysicsLayers.WORLD
	ctx.world.add_child(wall)
	wall.global_position = body.eye_position().lerp(bot.chest_position(), 0.5)
	wall.look_at(bot.chest_position())
	await frames(20)
	check("aim slowdown: off when a wall hides the enemy", not brain.is_aim_slowed())
	wall.queue_free()
	await frames(12)
	check("aim slowdown: back on when the wall is gone", brain.is_aim_slowed())


func _pad_toggles_view() -> void:
	check(
		"starts in first person with your own body hidden",
		brain.is_first_person() and not body.model.visible
	)
	await pad_tap(JOY_BUTTON_RIGHT_STICK)
	check(
		"pad: right stick click goes to third person and shows your body",
		not brain.is_first_person() and body.model.visible
	)
	await pad_tap(JOY_BUTTON_RIGHT_STICK)
	check(
		"pad: right stick click again goes back to first person",
		brain.is_first_person() and not body.model.visible
	)
