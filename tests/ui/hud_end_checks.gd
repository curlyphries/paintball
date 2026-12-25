extends RefCounted
## Test helper: the last part of the HUD state walk. Plays the match out and checks the
## break between rounds and the end-of-match screen.

const Probe: GDScript = preload("res://tests/ui/hud_probe.gd")
const QUICK_SCORE := 3
const QUICK_ROUNDS := 2

var _probe: Probe
var _ctx: MatchContext
var _hud: MatchHud
var _round_over_seen: bool = false


func _init(probe: Probe, ctx: MatchContext, hud: MatchHud) -> void:
	_probe = probe
	_ctx = ctx
	_hud = hud


## Shortens the match from here so the chosen side wins within a few tags. Done late,
## because a short target from the start lets the bots end the match mid-walk.
func match_over_state(lose: bool) -> void:
	var top: int = _ctx.scores.top_team_points()
	_ctx.config.score_to_win = top + QUICK_SCORE
	_ctx.config.rounds_to_win = top + QUICK_ROUNDS
	var winners: int = _winning_team(lose)
	var waited: float = 0.0
	while _ctx.phase != MatchStage.Phase.MATCH_OVER and waited < 40.0:
		var shooters: Array[Combatant] = _ctx.combatants.on_team(winners)
		var targets: Array[Combatant] = _ctx.combatants.enemies_of_team(winners)
		if _ctx.is_playing() and not targets.is_empty():
			_ctx.tags.apply_tag(targets[0].id, shooters[0].id, targets[0].chest_position())
		await _probe.wait(0.1)
		waited += 0.1
		if _ctx.phase == MatchStage.Phase.ROUND_OVER and not _round_over_seen:
			_round_over_seen = true
			await _round_over_state(winners)
	_probe.check(_ctx.phase == MatchStage.Phase.MATCH_OVER, "the match ended")
	await _probe.wait(0.3)
	await _end_screen_opens()
	await _end_screen_focus_moves()
	await _probe.wait(3.0)
	_probe.check(
		_probe.shown(_hud, "MatchOverPanel"), "end screen stays up until the player chooses"
	)


## The break between rounds says who took the round and how the rounds stand.
func _round_over_state(winners: int) -> void:
	await _probe.wait(0.3)
	var words: String = _probe.texts(_probe.node(_hud, "RoundCard"))
	var headline: String = "%s takes the round" % _ctx.roster.team_name(winners)
	if _ctx.roster.has_member(_ctx.local_id):
		headline = "ROUND WON" if winners == _ctx.local_team() else "ROUND LOST"
	_probe.check(_probe.shown(_hud, "RoundCard"), "a card fills the break between rounds")
	_probe.check(words.begins_with(headline), "the card says %s" % headline)
	_probe.check(words.contains("Rounds:"), "the card shows how the rounds stand")
	var news: String = _probe.texts(_probe.node(_hud, "AnnouncerBanner"))
	if _ctx.scores.team_points(winners) == _ctx.config.rounds_to_win - 1:
		var wanted: String = "Match point for %s" % _ctx.roster.team_name(winners)
		_probe.check(news.contains(wanted), "match point names the team: " + wanted)
	await _probe.shot("7b_round_over")
	await _probe.wait(2.5)
	_probe.check(_probe.shown(_hud, "RoundCard"), "the card stays up for the whole break")
	await _probe.until(func() -> bool: return _ctx.phase != MatchStage.Phase.ROUND_OVER, 4.0)
	await _probe.wait(0.1)
	_probe.check(not _probe.shown(_hud, "RoundCard"), "the card goes when the next round starts")


func _end_screen_opens() -> void:
	_probe.check(_probe.shown(_hud, "MatchOverPanel"), "match over panel is showing")
	_probe.check(
		not (_probe.node(_hud, "Play") as Control).visible,
		"play layer is hidden behind the end screen"
	)
	_probe.check(_ctx.is_input_blocked(), "play input is blocked on the end screen")
	_probe.check(_probe.focused_text() == "Play again", "end screen starts on Play again")
	await _probe.tap(KEY_ENTER)
	_probe.check(
		_probe.shown(_hud, "MatchOverPanel"), "an early key press does not dismiss the end screen"
	)
	await _probe.wait(1.2)
	_probe.check(
		_probe.focused_text() == "Play again", "Play again keeps focus once the wait is over"
	)
	var words: String = _probe.texts(_probe.node(_hud, "MatchOverPanel"))
	var why: String = "won %d rounds" if _ctx.config.uses_rounds() else "reached %d tags"
	why = why % _ctx.scores.top_team_points()
	_probe.check(words.contains(why), "the end screen says why it ended: " + why)
	var played: bool = _ctx.roster.has_member(_ctx.local_id)
	var mine: bool = words.contains("| You: ") or words.contains("| You were the top player: ")
	_probe.check(mine == played, "and tells a player how their own match went: " + words)
	_probe.check(_fits_the_screen(), "the end screen fits a 720-line screen")
	_probe.check(_whole_table_shows(), "and every row of the table shows without scrolling")
	_check_leave_words()
	await _probe.shot("8_match_over")
	await _probe.tap(KEY_ESCAPE)
	_probe.check(
		not _probe.shown(_hud, "PauseMenu"), "Esc does not open the pause menu on the end screen"
	)


## The way out is named for where it goes.
func _check_leave_words() -> void:
	var options := MatchOptions.new()
	_probe.check(HudMatchSummary.leave_words(options) == "Main menu", "home is called Main menu")
	options.return_scene = "res://scenes/ui/menus/play_menu.tscn"
	var words: String = HudMatchSummary.leave_words(options)
	_probe.check(words == "Change match", "the Play screen is called Change match")
	options.networked = true
	words = HudMatchSummary.leave_words(options)
	_probe.check(words == "Back to the room", "online it is Back to the room")


func _end_screen_focus_moves() -> void:
	await _probe.tap(KEY_RIGHT)
	_probe.check(_probe.focused_text() == "Main menu", "right moves to Main menu")
	await _probe.tap(KEY_LEFT)
	_probe.check(_probe.focused_text() == "Play again", "left moves back to Play again")
	await _probe.pad_tap(JOY_BUTTON_DPAD_RIGHT)
	_probe.check(_probe.focused_text() == "Main menu", "d-pad right moves to Main menu")
	await _probe.pad_tap(JOY_BUTTON_DPAD_DOWN)
	_probe.check(_probe.focused_text() == "Main menu", "d-pad down does not lose the focus")
	await _probe.pad_tap(JOY_BUTTON_DPAD_LEFT)
	_probe.check(_probe.focused_text() == "Play again", "d-pad left moves back to Play again")
	await _probe.pad_tap(JOY_BUTTON_B)
	_probe.check(
		_probe.shown(_hud, "MatchOverPanel"), "controller B does not dismiss the end screen"
	)


## True if the end screen's panel is inside the picture, measured the way the HUD scales it.
func _fits_the_screen() -> bool:
	var panel: Control = _probe.node(_hud, "MatchOverPanel") as Control
	var window: Rect2 = Rect2(Vector2.ZERO, _hud.size).grow(1.0)
	for frame: Node in panel.find_children("*", "PanelContainer", true, false):
		var box: Control = frame as Control
		if box.get_parent() is CenterContainer:
			return window.encloses(Rect2(box.position, box.size))
	return false


## True if the table on the end screen is no taller than the room it was given.
func _whole_table_shows() -> bool:
	var panel: Node = _probe.node(_hud, "MatchOverPanel")
	for node: Node in panel.find_children("*", "ScrollContainer", true, false):
		var scroll: ScrollContainer = node as ScrollContainer
		var table: Control = scroll.get_child(0) as Control
		return table.get_combined_minimum_size().y <= scroll.size.y + 0.5
	return false


func _winning_team(lose: bool) -> int:
	var team_ids: Array[int] = _ctx.roster.team_ids()
	if _ctx.roster.has_member(_ctx.local_id):
		if not lose:
			return _ctx.local_team()
		for team_id: int in team_ids:
			if team_id != _ctx.local_team():
				return team_id
	return team_ids[0]
