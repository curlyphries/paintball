extends GutTest
## The end screen: the buttons stay shut for the first second, and online there is one way
## out, back to the room, for the host and for everybody else.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const ME := 1
const OTHER := 2

var _field: RefCounted
var _ctx: MatchContext
var _game: QuietMatch
var _panel: HudMatchOverPanel


## A match that only notes it was left, so no scene is changed under the test.
class QuietMatch:
	extends Match
	var left: bool = false

	func leave() -> void:
		left = true


func before_each() -> void:
	_field = FieldKit.new(self)
	_ctx = _field.ctx
	_ctx.local_id = ME
	_field.add_body(ME, FieldKit.RED, Vector3.ZERO, false)
	_field.add_body(OTHER, FieldKit.BLUE, Vector3(9.0, 0.0, 0.0), false)
	_game = QuietMatch.new()
	autofree(_game)
	_panel = HudMatchOverPanel.new()
	add_child_autofree(_panel)
	_panel.setup(_ctx, _game, HudModalGate.new(_ctx))


func after_each() -> void:
	_field.close()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func test_a_shot_or_a_jump_already_under_way_picks_nothing() -> void:
	_ctx.events.match_over.emit(FieldKit.RED)
	assert_true(_panel.visible)
	assert_true(_ctx.is_input_blocked(), "the match no longer hears the player")
	for button: Button in _buttons():
		assert_true(button.disabled, button.text)
	_wait_out_the_guard()
	for button: Button in _buttons():
		assert_false(button.disabled, button.text)
	assert_eq(get_viewport().gui_get_focus_owner(), _buttons()[0])


func test_on_your_own_you_can_play_again_or_go_to_the_menu() -> void:
	_ctx.events.match_over.emit(FieldKit.RED)
	_wait_out_the_guard()
	assert_eq(_words(), ["Play again", "Main menu"] as Array[String])
	_buttons()[1].pressed.emit()
	assert_true(_game.left)


func test_online_the_host_and_the_others_go_back_to_the_room_at_once() -> void:
	_ctx.options.networked = true
	for as_host: bool in [true, false]:
		_game.left = false
		_ctx.is_host = as_host
		var panel := HudMatchOverPanel.new()
		add_child_autofree(panel)
		_panel = panel
		panel.setup(_ctx, _game, HudModalGate.new(_ctx))
		_ctx.events.match_over.emit(FieldKit.BLUE)
		_wait_out_the_guard()
		assert_eq(_words(), ["Back to the room"] as Array[String])
		_buttons()[0].pressed.emit()
		assert_true(_game.left, "as host: %s" % as_host)


func _wait_out_the_guard() -> void:
	while _panel._guard.is_holding():
		_panel._guard._process(0.1)


## The buttons somebody can see, left to right.
func _buttons() -> Array[Button]:
	var found: Array[Button] = []
	for node: Node in _panel.find_children("*", "Button", true, false):
		if (node as Button).visible:
			found.append(node as Button)
	return found


func _words() -> Array[String]:
	var words: Array[String] = []
	for button: Button in _buttons():
		words.append(button.text)
	return words
