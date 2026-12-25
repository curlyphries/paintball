class_name HudScoreTable
extends VBoxContainer
## A table of everybody's numbers for this match, grouped by team, most tags first. A mode
## played in rounds gets one more column, for the rounds each player came through.

const HEADINGS: Array[String] = [
	"Tags", "Outs", "Tags per out", "Hit %", "Shots", "Best run", "Longest tag"
]
const WIDTHS: Array[float] = [50.0, 50.0, 104.0, 58.0, 58.0, 78.0, 100.0]
const ROUNDS_HEADING := "Rounds survived"
const ROUNDS_WIDTH := 144.0
const NAME_WIDTH := 190.0
## Past this many players the rows tighten up so the table still fits a 720p screen.
const ROOMY_ROWS := 10
const ROOMY_FONT := 16
const COMPACT_FONT := 14
const SMALLEST_FONT := 14

## The end screen lowers this when roomy rows would not fit under its header.
var roomy_rows: int = ROOMY_ROWS

var _font_size: int = ROOMY_FONT
var _row_pad: int = 1
var _has_rounds: bool = false


## Rebuilds the table from the match as it stands right now.
func show_board(ctx: MatchContext) -> void:
	for old: Node in get_children():
		remove_child(old)
		old.queue_free()
	var board: Array[Dictionary] = HudStandings.players(ctx)
	var compact: bool = board.size() > roomy_rows
	add_theme_constant_override(&"separation", 0 if compact else 1)
	_font_size = COMPACT_FONT if compact else ROOMY_FONT
	_row_pad = 0 if compact else 1
	_has_rounds = ctx.config.uses_rounds()
	var headings: Array[String] = HEADINGS.duplicate()
	if _has_rounds:
		headings.append(ROUNDS_HEADING)
	add_child(_row(_text_cell("Name", HudStyle.DIM), headings, HudStyle.DIM, null))
	if ctx.config.is_team_mode():
		for team_id: int in ctx.roster.team_ids():
			add_child(_team_row(ctx, team_id))
			for entry: Dictionary in board:
				if int(entry["team"]) == team_id:
					add_child(_player_row(ctx, entry))
	else:
		for entry: Dictionary in board:
			add_child(_player_row(ctx, entry))
	HudStyle.ignore_mouse(self)


## A side's bar carries the one number the match is decided on, and nothing else.
func _team_row(ctx: MatchContext, team_id: int) -> Control:
	var points: int = ctx.scores.team_points(team_id)
	var unit: String = HudScoreWords.point_word(ctx.config)
	var title: String = (
		"%s · %d %s%s"
		% [ctx.roster.team_name(team_id).to_upper(), points, unit, "" if points == 1 else "s"]
	)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(ctx.roster.team_color(team_id).darkened(0.25), 0.9)
	box.set_corner_radius_all(5)
	var cells: Array[String] = []
	cells.resize(HEADINGS.size() + int(_has_rounds))
	cells.fill("")
	return _row(_text_cell(title, HudStyle.TEXT), cells, HudStyle.TEXT, box)


func _player_row(ctx: MatchContext, entry: Dictionary) -> Control:
	var id: int = entry["id"]
	var name_cell := HBoxContainer.new()
	name_cell.add_theme_constant_override(&"separation", 6)
	var shown: String = HudNames.display(ctx, id)
	var name_label: Label = HudStyle.label(shown, _font_size, HudNames.color(ctx, id))
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_cell.add_child(name_label)
	if ctx.roster.is_bot(id):
		var tag_size: int = maxi(_font_size - 2, SMALLEST_FONT)
		name_cell.add_child(HudStyle.label("BOT", tag_size, HudStyle.DIM))
	var box: StyleBoxFlat = null
	if id == ctx.local_id:
		box = StyleBoxFlat.new()
		box.bg_color = Color(1.0, 1.0, 1.0, 0.2)
		box.border_color = HudStyle.FOCUS
		box.border_width_left = 4
		box.set_corner_radius_all(4)
	return _row(name_cell, _numbers(entry), HudStyle.TEXT, box)


## One player's numbers as text, in column order.
func _numbers(entry: Dictionary) -> Array[String]:
	var tags: int = entry["tags"]
	var outs: int = entry["outs"]
	var longest: float = float(entry.get("longest_tag", 0.0))
	var cells: Array[String] = [
		str(tags),
		str(outs),
		"%.1f" % (float(tags) / float(maxi(outs, 1))),
		"%d%%" % roundi(float(entry["accuracy"])),
		str(int(entry["shots_fired"])),
		str(int(entry["best_streak"])),
		"%d m" % roundi(longest) if longest > 0.0 else "-",
	]
	if _has_rounds:
		cells.append(str(int(entry["rounds_survived"])))
	return cells


func _text_cell(text: String, color: Color) -> Label:
	return HudStyle.label(text, _font_size, color)


func _row(name_cell: Control, cells: Array[String], color: Color, box: StyleBoxFlat) -> Control:
	var frame := PanelContainer.new()
	var style: StyleBoxFlat = box if box != null else StyleBoxFlat.new()
	if box == null:
		style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	style.content_margin_left = 10.0
	style.content_margin_right = 8.0
	style.content_margin_top = _row_pad
	style.content_margin_bottom = _row_pad
	frame.add_theme_stylebox_override(&"panel", style)
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 6)
	frame.add_child(line)
	name_cell.custom_minimum_size = Vector2(NAME_WIDTH, 0.0)
	line.add_child(name_cell)
	for index: int in cells.size():
		var cell: Label = HudStyle.label(cells[index], _font_size, color)
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var width: float = WIDTHS[index] if index < WIDTHS.size() else ROUNDS_WIDTH
		cell.custom_minimum_size = Vector2(width, 0.0)
		line.add_child(cell)
	return frame
