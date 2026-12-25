extends GutTest
## Names other people picked can be as wide as twenty capital W's. In the room's team boxes a
## name is cut short, and the part that tells two names apart stays, with the marks after it.

const WIDE := "WWWWWWWWWWWWWWWWWWWW"


## Puts a name in a column of a set width, the way a team box holds it.
func _in_column(who: TaggedName, width: float) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = width
	column.size = Vector2(width, 10.0)
	add_child_autofree(column)
	column.add_child(who)
	return column


func test_a_name_is_split_before_the_number_it_ends_in() -> void:
	var cases: Dictionary[String, Array] = {
		"Sam 2": ["Sam", " 2"],
		"Player 10": ["Player", " 10"],
		"Sam Smith 3": ["Sam Smith", " 3"],
		"Riley": ["Riley", ""],
		"[b]Admin[/b]": ["[b]Admin[/b]", ""],
		"Mary-Jane": ["Mary-Jane", ""],
		"R2D2": ["R2D2", ""],
		"12345": ["12345", ""],
		" 42": [" 42", ""],
		"Agent 1234": ["Agent 1234", ""],
		"": ["", ""],
	}
	for full_name: String in cases:
		assert_eq(Array(TaggedName.split(full_name)), cases[full_name], full_name)


func test_the_number_and_the_marks_stay_in_view_however_little_room_the_name_gets() -> void:
	for width: float in [130.0, 209.0, 400.0]:
		var who := TaggedName.new()
		var column: VBoxContainer = _in_column(who, width)
		who.setup("WWWWWWWWWWWWWWWWW 2", " (host)")
		await wait_process_frames(3)
		var ending: Rect2 = who.ending.get_global_rect()
		assert_eq(who.ending.text, " 2 (host)")
		var needs: float = who.ending.get_combined_minimum_size().x
		assert_gte(ending.size.x, needs - 0.5, "the ending is whole")
		assert_lte(
			ending.end.x, column.get_global_rect().end.x + 0.5, "and inside the box (%d)" % width
		)
		assert_almost_eq(
			ending.position.x, who.front.get_global_rect().end.x, 0.5, "after the name"
		)
		assert_almost_eq(column.size.x, width, 0.5, "and the box is no wider for it")
		assert_eq(who.front.text, "WWWWWWWWWWWWWWWWW", "nothing is lost")


func test_a_name_takes_one_line_and_no_more() -> void:
	var short := TaggedName.new()
	var wide := TaggedName.new()
	_in_column(short, 209.0)
	_in_column(wide, 209.0)
	short.setup("Sam", " (you) (host)")
	wide.setup(WIDE, " (not ready)")
	await wait_process_frames(3)
	assert_almost_eq(wide.size.y, short.size.y, 0.5)
	assert_eq(wide.tooltip_text, WIDE, "resting the mouse on it shows the whole name")
	var gap: float = short.ending.position.x - short.front.position.x
	assert_lt(gap, 50.0, "a short name takes only what it needs")
