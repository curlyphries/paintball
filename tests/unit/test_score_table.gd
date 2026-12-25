extends GutTest
## HudScoreTable: the columns every mode has, and the one that rounds bring with them.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const ME := 1
const ENEMY := 3

var _field: RefCounted
var _ctx: MatchContext
var _table: HudScoreTable


func before_each() -> void:
	_field = FieldKit.new(self)
	_ctx = _field.ctx
	_ctx.local_id = ME
	_field.add_body(ME, FieldKit.RED, Vector3.ZERO, false)
	_field.add_body(ENEMY, FieldKit.BLUE, Vector3(31.0, 0.0, 0.0))
	_table = HudScoreTable.new()
	add_child_autofree(_table)


func after_each() -> void:
	_field.close()


func test_the_columns_every_mode_has() -> void:
	_table.show_board(_ctx)
	var wanted: Array[String] = [
		"Name", "Tags", "Outs", "Tags per out", "Hit %", "Shots", "Best run", "Longest tag"
	]
	assert_eq(_row_texts(0), wanted)


func test_a_players_row_carries_shots_and_the_longest_tag() -> void:
	for shot: int in 8:
		_ctx.stats.record_shot_fired(ME)
	_ctx.stats.record_shot_hit(ME)
	_ctx.stats.record_shot_hit(ME)
	_ctx.tags.apply_tag(ENEMY, ME, Vector3(31.0, 1.0, 0.0))
	_table.show_board(_ctx)
	var mine: Array[String] = _row_of("You")
	assert_eq(mine.slice(1), ["1", "0", "1.0", "25%", "8", "1", "31 m"] as Array[String])
	var theirs: Array[String] = _row_of("Body 3")
	assert_eq(theirs[theirs.size() - 1], "-", "nobody tagged yet shows a dash, not 0 m")


func test_a_mode_played_in_rounds_shows_rounds_survived() -> void:
	_ctx.config = _ctx.catalog.mode(&"elimination").duplicate() as ModeConfig
	_ctx.stats.record_round_survived(ME)
	_table.show_board(_ctx)
	assert_eq(_row_texts(0)[8], "Rounds survived")
	assert_eq(_row_of("You")[8], "1")


func test_no_heading_runs_into_the_one_before_it() -> void:
	_ctx.config = _ctx.catalog.mode(&"elimination").duplicate() as ModeConfig
	_table.theme = HudStyle.build_theme()
	_table.show_board(_ctx)
	var headings: Array[Node] = _table.get_child(0).find_children("*", "Label", true, false)
	for index: int in range(1, headings.size()):
		var heading: Label = headings[index] as Label
		var font: Font = heading.get_theme_font(&"font")
		var font_size: int = heading.get_theme_font_size(&"font_size")
		var words: Vector2 = font.get_string_size(
			heading.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size
		)
		assert_lt(words.x, heading.custom_minimum_size.x, heading.text)


func test_a_full_room_tightens_its_rows_and_nothing_goes_under_14_px() -> void:
	for id: int in range(10, 20):
		_field.add_body(id, id % 2, Vector3(float(id), 0.0, 9.0))
	_table.roomy_rows = 8
	_table.show_board(_ctx)
	for label: Node in _table.find_children("*", "Label", true, false):
		assert_gte((label as Label).get_theme_font_size(&"font_size"), 14)


## The words of every cell in one row, left to right.
func _row_texts(index: int) -> Array[String]:
	var texts: Array[String] = []
	for label: Node in _table.get_child(index).find_children("*", "Label", true, false):
		if (label as Label).text != "BOT":
			texts.append((label as Label).text)
	return texts


func _row_of(player: String) -> Array[String]:
	for index: int in _table.get_child_count():
		var texts: Array[String] = _row_texts(index)
		if not texts.is_empty() and texts[0] == player:
			return texts
	return []
