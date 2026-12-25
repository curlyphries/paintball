class_name HudKillFeed
extends VBoxContainer
## The running list of who tagged whom, newest on top.

const MAX_LINES := 5
const LINE_SECONDS := 5.0
const FADE_SECONDS := 0.6
const FONT_SIZE := 16

var _ctx: MatchContext


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	add_theme_constant_override(&"separation", 4)
	ctx.events.combatant_tagged.connect(_on_tagged)


func _on_tagged(victim_id: int, shooter_id: int, _position: Vector3) -> void:
	var line: PanelContainer = _build_line(victim_id, shooter_id)
	add_child(line)
	move_child(line, 0)
	_trim()
	var fade: Tween = line.create_tween()
	fade.tween_interval(LINE_SECONDS - FADE_SECONDS)
	fade.tween_property(line, "modulate:a", 0.0, FADE_SECONDS)
	fade.tween_callback(line.queue_free)


func _trim() -> void:
	while get_child_count() > MAX_LINES:
		var oldest: Node = get_child(get_child_count() - 1)
		remove_child(oldest)
		oldest.queue_free()


func _build_line(victim_id: int, shooter_id: int) -> PanelContainer:
	var involves_local: bool = (
		_ctx.local_id >= 0 and (victim_id == _ctx.local_id or shooter_id == _ctx.local_id)
	)
	var line: PanelContainer = HudStyle.panel(0.62, 3)
	line.size_flags_horizontal = Control.SIZE_SHRINK_END
	if involves_local:
		var box: StyleBoxFlat = HudStyle.backing(0.85, 8, 3)
		box.border_color = HudStyle.TEXT
		box.set_border_width_all(2)
		line.add_theme_stylebox_override(&"panel", box)
	var words := HBoxContainer.new()
	words.add_theme_constant_override(&"separation", 6)
	line.add_child(words)
	var has_shooter: bool = shooter_id != victim_id and HudNames.is_known(_ctx, shooter_id)
	if has_shooter:
		words.add_child(_name_label(shooter_id))
		words.add_child(HudStyle.label("tagged", FONT_SIZE, HudStyle.DIM))
		words.add_child(_name_label(victim_id))
	else:
		words.add_child(_name_label(victim_id))
		var verb: String = "are out" if victim_id == _ctx.local_id else "is out"
		words.add_child(HudStyle.label(verb, FONT_SIZE, HudStyle.DIM))
	HudStyle.ignore_mouse(line)
	return line


func _name_label(id: int) -> Label:
	return HudStyle.label(HudNames.display(_ctx, id), FONT_SIZE, HudNames.color(_ctx, id))
