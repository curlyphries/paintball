class_name HudRoundCard
extends CenterContainer
## The card that fills the break between rounds: who took the round, in their colour, and
## how the rounds stand.

const POP_SECONDS := 0.25

var _ctx: MatchContext
var _frame: PanelContainer
var _headline: Label
var _winner: Label
var _standing: HBoxContainer
var _pop_left: float = 0.0


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame = PanelContainer.new()
	add_child(_frame)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 2)
	_frame.add_child(lines)
	_headline = HudStyle.label("", 60)
	_headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(_headline)
	_winner = HudStyle.label("", 24)
	_winner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(_winner)
	_standing = HBoxContainer.new()
	_standing.add_theme_constant_override(&"separation", 10)
	_standing.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_child(_standing)
	HudStyle.ignore_mouse(self)
	visible = false
	ctx.events.round_ended.connect(_on_round_ended)
	ctx.events.phase_changed.connect(_on_phase_changed)


func _process(delta: float) -> void:
	if not visible or _pop_left <= 0.0:
		return
	# Lands a little big and settles, so the eye is pulled to it.
	_pop_left = maxf(_pop_left - delta, 0.0)
	var grow: float = 1.0 + 0.18 * _pop_left / POP_SECONDS
	_frame.pivot_offset = _frame.size * 0.5
	_frame.scale = Vector2(grow, grow)


func _on_round_ended(result: int) -> void:
	if not _ctx.config.uses_rounds():
		return
	var decided: bool = _ctx.roster.team_ids().has(result)
	var tint: Color = HudNames.team_color(_ctx, result) if decided else HudStyle.TEXT
	_headline.text = _headline_words(result, decided)
	_headline.add_theme_color_override(&"font_color", tint)
	_winner.text = _winner_words(result, decided)
	_winner.visible = _winner.text != ""
	_winner.add_theme_color_override(&"font_color", tint)
	_paint_frame(tint if decided else HudStyle.DIM)
	_fill_standing()
	_pop_left = POP_SECONDS
	visible = true


func _headline_words(result: int, decided: bool) -> String:
	if not decided:
		return "ROUND TIED"
	if not _ctx.roster.has_member(_ctx.local_id):
		return "%s takes the round" % HudNames.team(_ctx, result)
	return "ROUND WON" if result == _ctx.local_team() else "ROUND LOST"


## The line under the headline names the side, so the colour is never the only clue.
func _winner_words(result: int, decided: bool) -> String:
	if not decided:
		return "Nobody scores"
	if not _ctx.roster.has_member(_ctx.local_id):
		return ""
	return "%s takes the round" % HudNames.team(_ctx, result)


func _paint_frame(edge: Color) -> void:
	var box: StyleBoxFlat = HudStyle.backing(0.86, 12, 14)
	box.content_margin_left = 34.0
	box.content_margin_right = 34.0
	box.border_color = edge
	box.border_width_top = 5
	box.border_width_bottom = 5
	_frame.add_theme_stylebox_override(&"panel", box)


func _fill_standing() -> void:
	for old: Node in _standing.get_children():
		_standing.remove_child(old)
		old.queue_free()
	_standing.add_child(HudStyle.label("Rounds:", 22, HudStyle.DIM))
	var team_ids: Array[int] = _ctx.roster.team_ids()
	for index: int in team_ids.size():
		var team_id: int = team_ids[index]
		if index > 0:
			_standing.add_child(HudStyle.label("·", 22, HudStyle.DIM))
		var words: String = (
			"%s %d" % [_ctx.roster.team_name(team_id), _ctx.scores.team_points(team_id)]
		)
		_standing.add_child(HudStyle.label(words, 22, HudNames.team_color(_ctx, team_id)))
	HudStyle.ignore_mouse(_standing)


func _on_phase_changed(phase: MatchStage.Phase) -> void:
	if phase != MatchStage.Phase.ROUND_OVER:
		visible = false
