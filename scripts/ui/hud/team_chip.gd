class_name HudTeamChip
extends PanelContainer
## One side's block in the score bar: its name and score, or its rounds as pips and words
## with the players it has left underneath.

var _title: Label
var _pips: HudPipRow
var _note: Label
var _score: Label
var _under: Label
var _color: Color = Color.BLACK
var _marked: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", -3)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(stack)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_child(row)
	_title = HudStyle.label("", 17)
	_pips = HudPipRow.new()
	_pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_note = HudStyle.label("", 16)
	_score = HudStyle.label("", 30)
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score.custom_minimum_size = Vector2(34.0, 0.0)
	for part: Control in [_title, _pips, _note, _score]:
		row.add_child(part)
	_under = HudStyle.label("", 15)
	_under.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(_under)
	paint(Color(0.3, 0.3, 0.3), false)


## Sets the block's colour. marked draws the white edge that says "this side is yours".
func paint(color: Color, marked: bool) -> void:
	if color == _color and marked == _marked:
		return
	_color = color
	_marked = marked
	var box := StyleBoxFlat.new()
	box.bg_color = Color(color.darkened(0.2), 0.94)
	box.set_corner_radius_all(8)
	box.border_color = HudStyle.TEXT if marked else Color(HudStyle.INK, 0.8)
	box.set_border_width_all(3 if marked else 2)
	box.content_margin_left = 14.0
	box.content_margin_right = 14.0
	box.content_margin_top = 3.0
	box.content_margin_bottom = 3.0
	add_theme_stylebox_override(&"panel", box)


## Empty strings hide a part. pips_total of 0 hides the round pips. under is a second line.
func show_values(
	title: String,
	score: String,
	note: String,
	pips_filled: int,
	pips_total: int,
	under: String = ""
) -> void:
	_title.text = title
	_title.visible = title != ""
	_score.text = score
	_score.visible = score != ""
	_note.text = note
	_note.visible = note != ""
	_pips.visible = pips_total > 0
	_pips.show_pips(pips_filled, pips_total)
	_under.text = under
	_under.visible = under != ""
