class_name HudScoreBar
extends VBoxContainer
## The score line at the top of the screen: each side, the clock and what it takes to win.

const LOW_TIME_SECONDS := 60
const LAST_SECONDS := 10

var _ctx: MatchContext
var _row: HBoxContainer
var _middle: PanelContainer
var _clock: Label
var _round_label: Label
var _goal: Label
var _goal_box: PanelContainer
var _team_chips: Dictionary[int, HudTeamChip] = {}
var _you_chip: HudTeamChip
var _leader_chip: HudTeamChip
var _seconds: int = 0
var _round: int = 1
var _seen_live: bool = false
var _dirty: bool = true


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	_seconds = ctx.config.time_limit_seconds
	_build()
	var events: MatchEvents = ctx.events
	events.score_changed.connect(_mark_dirty)
	events.clock_tick.connect(_on_clock_tick)
	events.phase_changed.connect(_on_phase_changed)
	events.round_started.connect(_on_round_started)
	events.combatant_tagged.connect(_on_tagged)
	events.combatant_back_in.connect(_on_back_in)
	events.combatant_spawned.connect(_on_spawned)


func _process(_delta: float) -> void:
	if _ctx == null or not _dirty:
		return
	_dirty = false
	_refresh_middle()
	if not _ctx.config.is_team_mode():
		_refresh_free_for_all()
	else:
		for team_id: int in _team_chips:
			_refresh_team(team_id, _team_chips[team_id])
	_goal.text = _goal_text()
	_goal_box.visible = _goal.text != ""


func _build() -> void:
	add_theme_constant_override(&"separation", 4)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override(&"separation", 8)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_row)
	_build_middle()
	if _ctx.config.is_team_mode():
		var team_ids: Array[int] = _ctx.roster.team_ids()
		@warning_ignore("integer_division")
		var left_count: int = (team_ids.size() + 1) / 2
		for index: int in team_ids.size():
			var chip := HudTeamChip.new()
			_team_chips[team_ids[index]] = chip
			_row.add_child(chip)
			if index < left_count:
				_row.move_child(chip, index)
	else:
		_you_chip = HudTeamChip.new()
		_row.add_child(_you_chip)
		_row.move_child(_you_chip, 0)
		_leader_chip = HudTeamChip.new()
		_row.add_child(_leader_chip)
	_goal_box = HudStyle.panel(0.6, 0)
	_goal_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(_goal_box)
	_goal = HudStyle.label("", 15)
	_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_goal_box.add_child(_goal)


func _build_middle() -> void:
	_middle = HudStyle.panel(0.82, 3)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", -4)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	_middle.add_child(stack)
	_clock = HudStyle.label("", 28)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.custom_minimum_size = Vector2(84.0, 0.0)
	stack.add_child(_clock)
	_round_label = HudStyle.label("", 16, HudStyle.DIM)
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(_round_label)
	_row.add_child(_middle)


func _refresh_middle() -> void:
	_clock.visible = _clock_shown()
	_clock.text = MatchClock.format(_seconds)
	var tint: Color = HudStyle.TEXT
	if _seen_live and _seconds <= LAST_SECONDS:
		tint = HudStyle.BAD
	elif _seen_live and _seconds <= LOW_TIME_SECONDS:
		tint = HudStyle.WARN
	_clock.add_theme_color_override(&"font_color", tint)
	_round_label.visible = _ctx.config.uses_rounds()
	_round_label.text = "Round %d" % _round
	_middle.visible = _clock.visible or _round_label.visible


## Before play starts the clock has not been set, so go by the mode's time limit.
func _clock_shown() -> bool:
	if _seen_live:
		return _ctx.clock.limited
	return _ctx.config.time_limit_seconds > 0


func _refresh_team(team_id: int, chip: HudTeamChip) -> void:
	var title: String = _ctx.roster.team_name(team_id).to_upper()
	chip.paint(_ctx.roster.team_color(team_id), team_id == _ctx.local_team())
	if _ctx.config.uses_rounds():
		var left: int = _players_left(team_id)
		var won: int = _ctx.scores.team_points(team_id)
		var needed: int = _ctx.config.rounds_to_win
		var left_words: String = "%d player%s left" % [left, "" if left == 1 else "s"]
		chip.show_values(title, "", "Rounds %d / %d" % [won, needed], won, needed, left_words)
	else:
		chip.show_values(title, str(_ctx.scores.team_points(team_id)), "", 0, 0)


## Both chips read the same standings as the scoreboard, so they always name the same leader.
func _refresh_free_for_all() -> void:
	var has_local: bool = _ctx.roster.has_member(_ctx.local_id)
	_you_chip.visible = has_local
	if has_local:
		_you_chip.paint(_ctx.roster.team_color(_ctx.local_team()), true)
		_you_chip.show_values("YOU", str(HudStandings.tags_of(_ctx, _ctx.local_id)), "", 0, 0)
	var leader: int = HudStandings.leader_id(_ctx)
	if leader < 0:
		_leader_chip.paint(Color(0.3, 0.32, 0.38), false)
		_leader_chip.show_values("LEADER", "", "Nobody yet", 0, 0)
		return
	var who: String = HudNames.display(_ctx, leader)
	if HudStandings.lead_is_shared(_ctx):
		who += " (tied)"
	_leader_chip.paint(_ctx.roster.team_color(_ctx.roster.team_of(leader)), false)
	_leader_chip.show_values("LEADER", str(HudStandings.tags_of(_ctx, leader)), who, 0, 0)


func _players_left(team_id: int) -> int:
	var left: int = 0
	for combatant: Combatant in _ctx.combatants.on_team(team_id):
		if combatant.status != Combatant.Status.OUT:
			left += 1
	return left


func _goal_text() -> String:
	var parts: PackedStringArray = []
	var goal: String = HudScoreWords.goal(_ctx.config)
	if goal != "":
		parts.append(goal)
	if _ctx.config.is_team_mode() and _ctx.roster.has_member(_ctx.local_id):
		parts.append("You are on %s" % _ctx.roster.team_name(_ctx.local_team()))
	return " · ".join(parts)


func _mark_dirty() -> void:
	_dirty = true


func _on_clock_tick(seconds_left: int) -> void:
	_seconds = seconds_left
	_dirty = true


func _on_phase_changed(phase: MatchStage.Phase) -> void:
	if phase == MatchStage.Phase.PLAYING:
		_seen_live = true
	_dirty = true


func _on_round_started(round_number: int) -> void:
	_round = round_number
	if _ctx.config.uses_rounds():
		# Every round has its own time, so what the last one left on the clock goes.
		_seconds = _ctx.config.round_seconds
	_dirty = true


func _on_tagged(_victim_id: int, _shooter_id: int, _position: Vector3) -> void:
	_dirty = true


func _on_back_in(_id: int, _position: Vector3) -> void:
	_dirty = true


func _on_spawned(_combatant: Combatant) -> void:
	_dirty = true
