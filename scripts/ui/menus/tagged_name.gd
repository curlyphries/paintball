class_name TaggedName
extends Container
## A player's name on one line, with its ending always in view: the number the relay gives
## a repeated name (" 2") and what is worth knowing about them (" (host)"). When there is no
## room, only the part before that is cut short. The number is the one thing that tells two
## look-alike names apart.

## The number is a space, then this many digits at most.
const MAX_DIGITS := 2
## The front of the name keeps at least this much width: a letter and the three dots.
const FRONT_FLOOR := 22.0

## The name without its ending. Cut short with three dots when it does not fit.
var front: Label
## The number and the marks, or an empty label for a name that has none.
var ending: Label


## full_name came from another person: it is only ever put on plain labels. marks go after
## it, each with a space before it.
func setup(full_name: String, marks: String) -> void:
	var parts: PackedStringArray = split(full_name)
	front = _label("Front", parts[0])
	front.clip_text = true
	# The dots always show when the name is cut, however few letters are left of it.
	front.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS_FORCE
	ending = _label("Ending", parts[1] + marks)
	# Resting the mouse on it shows the whole name.
	tooltip_text = full_name
	mouse_filter = Control.MOUSE_FILTER_PASS


## A name as [front, number]. The number is "" unless the name ends in a space followed by
## one or two digits.
static func split(full_name: String) -> PackedStringArray:
	var cut: int = full_name.length()
	while cut > 0 and full_name[cut - 1].is_valid_int() and full_name.length() - cut < MAX_DIGITS:
		cut -= 1
	var has_digits: bool = cut < full_name.length()
	if not has_digits or cut < 2 or full_name[cut - 1] != " ":
		return PackedStringArray([full_name, ""])
	return PackedStringArray([full_name.left(cut - 1), full_name.substr(cut - 1)])


func _get_minimum_size() -> Vector2:
	if front == null:
		return Vector2.ZERO
	var tail: Vector2 = ending.get_combined_minimum_size()
	var height: float = maxf(front.get_combined_minimum_size().y, tail.y)
	return Vector2(tail.x + FRONT_FLOOR, height)


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN and front != null:
		_lay_out()


## The ending goes straight after the front. The front gets what it needs, or whatever
## is left once the ending has its place.
func _lay_out() -> void:
	var tail_width: float = ending.get_combined_minimum_size().x if ending.text != "" else 0.0
	var font: Font = front.get_theme_font(&"font")
	var font_size: int = front.get_theme_font_size(&"font_size")
	var wanted: float = (
		font.get_string_size(front.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	)
	var front_width: float = clampf(size.x - tail_width, 0.0, ceilf(wanted) + 1.0)
	fit_child_in_rect(front, Rect2(0.0, 0.0, front_width, size.y))
	fit_child_in_rect(ending, Rect2(front_width, 0.0, tail_width, size.y))


func _label(label_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = label_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label
