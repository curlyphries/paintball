extends GutTest
## A browser keeps Esc for itself while it holds the mouse for the game: it frees the
## mouse and tells the game nothing. The player's brain has to notice and ask for the pause
## menu, whatever the match is doing at that moment.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const ME := 1
const FRAME := 1.0 / 60.0

var _field: RefCounted
var _ctx: MatchContext
var _brain: HumanBrain
var _has_mouse: bool = false
var _asked: int = 0


func before_each() -> void:
	_field = FieldKit.new(self)
	_ctx = _field.ctx
	_field.add_floor()
	_ctx.local_id = ME
	var body: Combatant = _field.add_body(ME, FieldKit.RED, Vector3.ZERO, false)
	_brain = HumanBrain.new()
	_brain.configure(_ctx)
	body.set_brain(_brain)
	_brain.set_physics_process(false)
	_brain._capture.is_captured = func() -> bool: return _has_mouse
	_asked = 0
	_ctx.events.pause_requested.connect(func() -> void: _asked += 1)
	_has_mouse = true
	_step()


func after_each() -> void:
	_field.close()


func test_losing_the_mouse_asks_for_the_pause_menu_in_every_phase_of_a_match() -> void:
	for phase: MatchStage.Phase in [
		MatchStage.Phase.COUNTDOWN, MatchStage.Phase.PLAYING, MatchStage.Phase.ROUND_OVER
	]:
		_ctx.phase = phase
		_take_mouse_away()
		assert_eq(_asked, 1, "phase %d asks once" % phase)
		_give_mouse_back()


func test_it_asks_once_and_not_every_frame_after() -> void:
	_take_mouse_away()
	_step()
	_step()
	assert_eq(_asked, 1)


func test_a_menu_that_frees_the_mouse_is_not_a_loss() -> void:
	_ctx.block_input(&"a_menu", true)
	_take_mouse_away()
	assert_eq(_asked, 0, "the menu freed the mouse itself")
	_ctx.block_input(&"a_menu", false)
	_step()
	assert_eq(_asked, 0, "and closing it, before the browser gives the mouse back, asks nothing")


func _take_mouse_away() -> void:
	_has_mouse = false
	_step()


func _give_mouse_back() -> void:
	_has_mouse = true
	_step()
	_asked = 0


func _step() -> void:
	_brain._physics_process(FRAME)
