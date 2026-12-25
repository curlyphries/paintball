class_name HudRosterLine
extends HBoxContainer
## One player in the roster strip: a mark for in play, out or bot, their name, and
## their tags.

const FONT_SIZE := 14
const MARK_SIZE := 9.0
const NAME_WIDTH := 86.0
const TAGS_WIDTH := 18.0
## How much of a tagged-out player's line still shows.
const OUT_ALPHA := 0.55

var name_label: Label
var tags_label: Label
var mark: HudRosterMark


## entry is one row from HudRosterStrip.rows(): id, name, tags, out, bot, you.
func setup(entry: Dictionary, color: Color) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 4)
	var is_out: bool = entry["out"]
	mark = HudRosterMark.new()
	mark.name = "Mark"
	mark.custom_minimum_size = Vector2(MARK_SIZE, MARK_SIZE)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.show_state(is_out, entry["bot"], color)
	add_child(mark)
	var shown: Color = HudStyle.FOCUS if entry["you"] else HudStyle.TEXT
	name_label = HudStyle.label(str(entry["name"]), FONT_SIZE, shown)
	name_label.name = "Name"
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.custom_minimum_size.x = NAME_WIDTH
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(name_label)
	tags_label = HudStyle.label(str(int(entry["tags"])), FONT_SIZE, shown)
	tags_label.name = "Tags"
	tags_label.custom_minimum_size.x = TAGS_WIDTH
	tags_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(tags_label)
	modulate.a = OUT_ALPHA if is_out else 1.0
