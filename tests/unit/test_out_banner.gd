extends GutTest
## The OUT banner while a tagged player waits for the next round: it names the teammate the
## camera rides with, and the button for the next one while there is a next one.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const ME := 1
const MATE_A := 2
const MATE_B := 3
const OTHER := 4

var _field: RefCounted
var _ctx: MatchContext
var _banner: HudOutBanner
var _bodies: Dictionary[int, Combatant] = {}


func before_each() -> void:
	_field = FieldKit.new(self)
	_ctx = _field.ctx
	_ctx.config = _ctx.catalog.mode(&"elimination")
	_ctx.local_id = ME
	for id: int in [ME, MATE_A, MATE_B, OTHER]:
		var team_id: int = FieldKit.BLUE if id == OTHER else FieldKit.RED
		_bodies[id] = _field.add_body(id, team_id, Vector3(3.0 * id, 0.0, 0.0), id != ME)
	_banner = HudOutBanner.new()
	add_child_autofree(_banner)
	_banner.setup(_ctx, null)
	_bodies[ME].tag_out(OTHER, Vector3.ZERO)
	_ctx.spectating_id = MATE_A


func after_each() -> void:
	_field.close()


func test_it_names_the_button_while_there_is_another_teammate_to_watch() -> void:
	assert_eq(_words(), "OUT - watching Body 2 Wheel up next teammate Tagged by Body 4")


func test_with_one_teammate_left_there_is_no_button_to_name() -> void:
	_bodies[MATE_B].tag_out(OTHER, Vector3.ZERO)
	assert_eq(_words(), "OUT - watching Body 2 Tagged by Body 4")


## What the banner says after its next frame.
func _words() -> String:
	_banner._process(0.0)
	var found: PackedStringArray = []
	for label: Node in _banner.find_children("*", "Label", true, false):
		if (label as Label).is_visible_in_tree():
			found.append((label as Label).text)
	return " ".join(found)
