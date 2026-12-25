class_name HudCountdown
extends Control
## The count before a round goes live: 3, 2, 1, GO. Before the first round it also says
## which mode this is, what you are trying to do and which buttons do what. The card is up
## from the HUD's first frame, so the screen is never empty while a match gets ready.

const GO_SECONDS := 0.8
## As wide as the marker cards under it, so every mode's words fit on one line and the
## card is short enough to sit between the crosshair and those cards.
const INTRO_WIDTH := 800.0
## The number sits just above the crosshair and the mode card just below it.
const NUMBER_BOTTOM := 0.45
const INTRO_TOP := 0.525
const WAITING_WORDS := "Waiting for everyone to load in..."

var _ctx: MatchContext
var _intro: PanelContainer
var _status: Label
var _number: Label
var _left: float = 0.0
var _go_left: float = 0.0
var _counting: bool = false
var _round: int = 1


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	_build()
	# Up straight away: the count has not started yet, but the player should not stare at nothing.
	visible = ctx.phase == MatchStage.Phase.WAITING
	ctx.events.round_started.connect(_on_round_started)
	ctx.events.countdown_started.connect(_on_countdown_started)
	ctx.events.phase_changed.connect(_on_phase_changed)


## What the card says about the mode: its own description, then what wins this match.
## The numbers come from config, which is the match as it will be played: a host may have
## picked a score or a length of their own, and the description holds no numbers at all.
static func intro_words(config: ModeConfig) -> String:
	var goal: String = HudScoreWords.goal(config)
	if goal == "":
		return config.description
	return ("%s %s." % [config.description, goal]).strip_edges()


func _process(delta: float) -> void:
	if _counting:
		_left -= delta
		_show_number(str(maxi(ceili(_left), 1)), HudStyle.TEXT)
		_pulse(_left - floorf(_left))
	elif _go_left > 0.0:
		_go_left -= delta
		_number.modulate.a = clampf(_go_left / (GO_SECONDS * 0.5), 0.0, 1.0)
		if _go_left <= 0.0:
			visible = false


func _build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro = HudStyle.panel(0.78)
	var lines := VBoxContainer.new()
	_intro.add_child(lines)
	var title: Label = HudStyle.label(_ctx.config.display_name, 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(title)
	var words: String = intro_words(_ctx.config)
	var goal: Label = HudStyle.label(words, 16, HudStyle.DIM)
	goal.name = "ModeWords"
	goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goal.custom_minimum_size = Vector2(INTRO_WIDTH, 0.0)
	goal.visible = words != ""
	lines.add_child(goal)
	_status = HudStyle.label(WAITING_WORDS if _ctx.options.networked else "Get ready", 17)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_color_override(&"font_color", HudStyle.WARN)
	lines.add_child(_status)
	_add_controls(lines)
	_pin(_intro, INTRO_TOP, Control.GROW_DIRECTION_END)
	_number = HudStyle.label("", 110)
	_number.add_theme_constant_override(&"outline_size", 22)
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pin(_number, NUMBER_BOTTOM, Control.GROW_DIRECTION_BEGIN)


## The buttons, for whoever is playing. Somebody watching has none to learn.
func _add_controls(lines: VBoxContainer) -> void:
	if not _ctx.roster.has_member(_ctx.local_id) or _ctx.roster.is_bot(_ctx.local_id):
		return
	var controls := HudControlsList.new()
	controls.name = "Controls"
	controls.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lines.add_child(controls)
	controls.setup(3)


## Centres a piece on the screen's middle line at a height, growing up or down from there.
func _pin(piece: Control, height: float, grow: Control.GrowDirection) -> void:
	piece.anchor_left = 0.5
	piece.anchor_right = 0.5
	piece.anchor_top = height
	piece.anchor_bottom = height
	piece.grow_horizontal = Control.GROW_DIRECTION_BOTH
	piece.grow_vertical = grow
	add_child(piece)


func _show_number(text: String, color: Color) -> void:
	if _number.text != text:
		_number.text = text
	_number.add_theme_color_override(&"font_color", color)


## The number lands big and settles, once a second, so the count is felt as well as read.
func _pulse(fraction_left: float) -> void:
	var grow: float = 1.0 + 0.25 * maxf(fraction_left - 0.6, 0.0) / 0.4
	_number.pivot_offset = _number.size * 0.5
	_number.scale = Vector2(grow, grow)


func _on_round_started(round_number: int) -> void:
	_round = round_number


func _on_countdown_started(seconds: float) -> void:
	_left = seconds
	_go_left = 0.0
	_counting = true
	_intro.visible = _round <= 1
	_status.visible = false
	_number.modulate.a = 1.0
	visible = true


func _on_phase_changed(phase: MatchStage.Phase) -> void:
	if phase == MatchStage.Phase.PLAYING and _counting:
		_counting = false
		_intro.visible = false
		_number.scale = Vector2.ONE
		_show_number("GO", HudStyle.GOOD)
		_go_left = GO_SECONDS
	elif phase != MatchStage.Phase.COUNTDOWN and phase != MatchStage.Phase.PLAYING:
		_counting = false
		visible = false
