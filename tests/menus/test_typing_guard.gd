extends GutTest
## The second in which a button that came up under somebody's fingers stays switched off.

var _guard: TypingGuard


func before_each() -> void:
	# In the frame that frees the last test's nodes the engine skips the keys for new ones.
	await wait_process_frames(1)
	_guard = TypingGuard.new()
	watch_signals(_guard)


func test_it_holds_nothing_until_it_is_asked() -> void:
	add_child_autofree(_guard)
	assert_false(_guard.is_holding())
	await wait_seconds(TypingGuard.SECONDS + 0.2)
	assert_signal_emit_count(_guard, "let_go", 0)


func test_it_lets_go_after_a_second_and_says_so_once() -> void:
	add_child_autofree(_guard)
	_guard.hold()
	await wait_seconds(TypingGuard.SECONDS * 0.8)
	assert_true(_guard.is_holding())
	await wait_seconds(TypingGuard.SECONDS)
	assert_false(_guard.is_holding())
	assert_signal_emit_count(_guard, "let_go", 1)


func test_asked_before_it_is_in_the_tree_it_holds_all_the_same() -> void:
	_guard.hold()
	add_child_autofree(_guard)
	assert_true(_guard.is_holding())
	await wait_seconds(TypingGuard.SECONDS + 0.2)
	assert_signal_emit_count(_guard, "let_go", 1)


func test_each_letter_starts_the_second_again() -> void:
	add_child_autofree(_guard)
	_guard.hold()
	for letter: String in "bye":
		await wait_seconds(TypingGuard.SECONDS * 0.7)
		_type(letter)
	assert_true(_guard.is_holding())
	assert_signal_emit_count(_guard, "let_go", 0)


## Somebody waits for the button, and presses it over and over.
func test_a_space_and_enter_do_not() -> void:
	add_child_autofree(_guard)
	_guard.hold()
	for turn: int in 6:
		await wait_seconds(TypingGuard.SECONDS * 0.2)
		_type(" ")
		_press(KEY_ENTER)
	assert_false(_guard.is_holding())


## Somebody still ran when the match ended, and holds the key down. A letter they press on
## purpose starts the second again.
func test_a_key_that_is_held_down_does_not_either() -> void:
	add_child_autofree(_guard)
	_guard.hold()
	for turn: int in 6:
		await wait_seconds(TypingGuard.SECONDS * 0.2)
		_repeat("w")
	assert_false(_guard.is_holding())
	assert_signal_emit_count(_guard, "let_go", 1)
	_guard.hold()
	await wait_seconds(TypingGuard.SECONDS * 0.7)
	_type("w")
	await wait_seconds(TypingGuard.SECONDS * 0.7)
	assert_true(_guard.is_holding())


## A screen that takes two seconds to load must not have used the second up by then.
func test_a_long_frame_does_not_use_it_up() -> void:
	add_child_autofree(_guard)
	_guard.hold()
	_guard._process(2.0)
	assert_true(_guard.is_holding())


func _type(letter: String) -> void:
	_press(KEY_SPACE if letter == " " else KEY_NONE, letter.unicode_at(0))


## A key, pressed and let go, with the letter it types.
func _press(key: Key, letter: int = 0) -> void:
	for is_down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.unicode = letter
		event.pressed = is_down
		get_viewport().push_input(event, true)


## What a keyboard sends again and again while a key stays down.
func _repeat(letter: String) -> void:
	var event := InputEventKey.new()
	event.unicode = letter.unicode_at(0)
	event.pressed = true
	event.echo = true
	get_viewport().push_input(event)
