extends "res://tests/input/kbm_checks.gd"
## The slide half of the keyboard drive test: Shift + Ctrl while running forward, pressed
## as real key events in both orders, on the diagonal, while aiming and with the second
## crouch key.


## Back to the middle of the bare floor, standing, with every key up and the slide rested.
func _reset_for_a_slide() -> void:
	for code: Key in [KEY_W, KEY_A, KEY_D, KEY_SHIFT, KEY_CTRL, KEY_C]:
		_send(code, false, false, false)
	body.put_in_play(FLOOR_CENTRE + Vector3.UP * (FLOOR_SIZE.y * 0.5 + 0.05), 0.0)
	await frames(45)


## Shift + Ctrl while running forward is the slide. Real key events, flagged the way a
## keyboard flags them, in both orders of pressing, on the diagonal and while aiming.
func _keyboard_slides() -> void:
	await _reset_for_a_slide()
	_send(KEY_W, true, false, false)
	await frames(25)
	_send(KEY_SHIFT, true, true, false)
	await frames(20)
	check("slide: Shift with W sprints first", body.mover.is_sprinting, "%.2f" % flat_speed())
	_send(KEY_CTRL, true, true, true)
	await frames(3)
	check(
		"slide: Shift held, then Ctrl, slides",
		body.mover.is_sliding and flat_speed() > Mover.SPRINT_SPEED,
		"speed %.2f" % flat_speed()
	)
	check("slide: the view widens for it", brain.camera.target_fov == PlayerCamera.SLIDE_FOV)
	await frames(int(Mover.SLIDE_SECONDS * 60.0) + 10)
	check("slide: it runs out and leaves you crouched", _crouched_not_sliding())
	_send(KEY_CTRL, false, true, false)
	await frames(6)
	check("slide: letting go of Ctrl stands you up", not body.mover.is_crouching)
	await _slide_with(KEY_CTRL, 0, "Shift and Ctrl pressed on the same frame, from a walk")
	await _slide_with(KEY_CTRL, 1, "Shift one frame before Ctrl")
	await _slide_with(KEY_CTRL, -3, "Ctrl three frames before Shift")
	await _slide_with(KEY_C, 0, "Shift and C, the second crouch key")
	await _slide_on_the_diagonal_and_while_aiming()
	await _crouch_walk_is_not_a_slide()


## Walks forward, then presses Shift and a crouch key `gap` frames apart: positive means
## Shift first, negative means the crouch key first.
func _slide_with(crouch_key: Key, gap: int, what: String) -> void:
	await _reset_for_a_slide()
	var is_ctrl: bool = crouch_key == KEY_CTRL
	_send(KEY_W, true, false, false)
	await frames(25)
	if gap >= 0:
		_send(KEY_SHIFT, true, true, false)
		await frames(gap)
		_send(crouch_key, true, true, is_ctrl)
	else:
		_send(crouch_key, true, false, is_ctrl)
		await frames(-gap)
		check("slide: %s: the crouch key alone only crouches" % what, _crouched_not_sliding())
		_send(KEY_SHIFT, true, true, is_ctrl)
	await frames(3)
	check(
		"slide: %s" % what,
		body.mover.is_sliding and flat_speed() > Mover.SPRINT_SPEED,
		"sliding %s, speed %.2f" % [body.mover.is_sliding, flat_speed()]
	)


func _slide_on_the_diagonal_and_while_aiming() -> void:
	await _reset_for_a_slide()
	_send(KEY_W, true, false, false)
	_send(KEY_D, true, false, false)
	await frames(25)
	_send(KEY_SHIFT, true, true, false)
	await frames(15)
	_send(KEY_CTRL, true, true, true)
	await frames(3)
	check("slide: works while strafing (W with D)", body.mover.is_sliding)
	check(
		"slide: goes the way you were running",
		body.velocity.normalized().dot((forward() + right()).normalized()) > 0.98
	)
	await _reset_for_a_slide()
	_send(KEY_D, true, false, false)
	await frames(25)
	_send(KEY_SHIFT, true, true, false)
	_send(KEY_CTRL, true, true, true)
	await frames(3)
	check("slide: a sideways step alone crouches, it does not slide", _crouched_not_sliding())
	await _reset_for_a_slide()
	_press_mouse_action(MOUSE_BUTTON_RIGHT, &"aim", true)
	_send(KEY_W, true, false, false)
	await frames(25)
	_send(KEY_SHIFT, true, true, false)
	await frames(15)
	_send(KEY_CTRL, true, true, true)
	await frames(3)
	check("slide: works while aiming", body.mover.is_sliding and body.intent.aim)
	_press_mouse_action(MOUSE_BUTTON_RIGHT, &"aim", false)


func _crouch_walk_is_not_a_slide() -> void:
	await _reset_for_a_slide()
	_send(KEY_W, true, false, false)
	await frames(25)
	_send(KEY_CTRL, true, false, true)
	await frames(30)
	_send(KEY_SHIFT, true, true, true)
	await frames(6)
	check(
		"slide: crouch-walking and then pressing Shift stays a crouch-walk",
		_crouched_not_sliding() and flat_speed() < Mover.WALK_SPEED,
		"speed %.2f" % flat_speed()
	)
	await _reset_for_a_slide()


func _crouched_not_sliding() -> bool:
	return body.mover.is_crouching and not body.mover.is_sliding
