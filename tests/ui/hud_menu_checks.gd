extends RefCounted
## Test helper: the menu half of the HUD state walk. Checks the held scoreboard,
## the pause menu by keyboard and by controller, and the leave question.

const Probe: GDScript = preload("res://tests/ui/hud_probe.gd")

var _probe: Probe
var _ctx: MatchContext
var _hud: MatchHud
var _tree: SceneTree


func _init(probe: Probe, ctx: MatchContext, hud: MatchHud, tree: SceneTree) -> void:
	_probe = probe
	_ctx = ctx
	_hud = hud
	_tree = tree


func scoreboard_state() -> void:
	_probe.key(KEY_TAB, true)
	await _probe.wait(0.3)
	_probe.check(_probe.shown(_hud, "Scoreboard"), "scoreboard shows while Tab is held")
	for piece: String in ["Centre", "RosterStrip", "KillFeed"]:
		var aside: bool = not (_probe.node(_hud, piece) as Control).visible
		_probe.check(aside, "%s steps aside for the scoreboard" % piece)
	_check_table()
	await _probe.shot("6_scoreboard")
	_probe.key(KEY_TAB, false)
	await _probe.wait(0.2)
	_probe.check(not _probe.shown(_hud, "Scoreboard"), "scoreboard hides when Tab is let go")
	for piece: String in ["Centre", "RosterStrip", "KillFeed"]:
		_probe.check((_probe.node(_hud, piece) as Control).visible, "%s is back" % piece)


## The table uses plain headings, lists most tags first and agrees with the score bar.
func _check_table() -> void:
	var board: Node = _probe.node(_hud, "Scoreboard")
	var words: String = _probe.texts(board)
	_probe.check(words.begins_with("Scoreboard"), "the panel is titled Scoreboard")
	for heading: String in ["Tags per out", "Hit %", "Best run", "Shots", "Longest tag"]:
		_probe.check(words.contains(heading), "the table has a %s column" % heading)
	for jargon: String in ["Ratio", "Acc %", "Streak", "Score |", "point"]:
		_probe.check(not words.contains(jargon), "the table does not say %s" % jargon)
	var smallest: int = _probe.smallest_font(board)
	_probe.check(smallest >= 14, "no scoreboard text under 14 px (%d)" % smallest)
	var rows: Array[Dictionary] = HudStandings.players(_ctx)
	var in_order: bool = true
	for index: int in range(1, rows.size()):
		in_order = in_order and int(rows[index - 1]["tags"]) >= int(rows[index]["tags"])
	_probe.check(in_order, "players are listed most tags first")
	var bar: String = _probe.texts(_probe.node(_hud, "ScoreBar"))
	if _ctx.config.is_team_mode():
		var unit: String = "round" if _ctx.config.uses_rounds() else "tag"
		_probe.check(words.contains(" %s" % unit), "team rows count in %ss" % unit)
		return
	var leader: int = HudStandings.leader_id(_ctx)
	var top_name: String = HudNames.display(_ctx, int(rows[0]["id"]))
	var last: String = HudScoreTable.HEADINGS[HudScoreTable.HEADINGS.size() - 1]
	var first_row: bool = words.find(top_name) == words.find(last) + last.length() + 3
	_probe.check(first_row, "the table's first row is %s" % top_name)
	if leader >= 0:
		_probe.check(bar.contains("LEADER | " + top_name), "the score bar names the same leader")


func pause_state() -> void:
	await _probe.tap(KEY_ESCAPE)
	await _probe.wait(0.3)
	_probe.check(_probe.shown(_hud, "PauseMenu"), "Esc opens the pause menu")
	_probe.check(_tree.paused, "a solo match pauses")
	_probe.check(_ctx.is_input_blocked(), "play input is blocked while paused")
	_probe.check(_probe.focused_text() == "Resume", "pause menu starts on Resume")
	var words: String = _probe.texts(_probe.node(_hud, "PauseMenu"))
	_probe.check(words.contains("Esc"), "the pause hint names the keyboard key")
	_probe.check(words.begins_with("Paused"), "the pause menu is titled Paused")
	var has_controls: bool = words.contains("Controls") and words.contains("Switch marker")
	var playing: bool = _ctx.local_combatant() != null
	_probe.check(has_controls == playing, "the pause menu lists the controls for a player")
	var smallest: int = _probe.smallest_font(_probe.node(_hud, "PauseMenu"))
	_probe.check(smallest >= 14, "no pause menu text under 14 px (%d)" % smallest)
	await _probe.shot("7_pause")
	await _probe.tap(KEY_UP)
	_probe.check(_probe.focused_text() == "Resume", "up from Resume does not wrap to Leave match")
	await _probe.tap(KEY_DOWN)
	_probe.check(_probe.focused_text() == "Settings", "down moves to Settings")
	await _probe.tap(KEY_DOWN)
	_probe.check(_probe.focused_text() == "Leave match", "down again moves to Leave match")
	await _probe.tap(KEY_DOWN)
	_probe.check(_probe.focused_text() == "Leave match", "down from Leave match does not wrap")
	await _leave_question()
	await _probe.tap(KEY_UP)
	await _probe.tap(KEY_UP)
	_probe.check(_probe.focused_text() == "Resume", "up moves back to Resume")
	await _probe.tap(KEY_ENTER)
	await _probe.wait(0.1)
	_probe.check(not _probe.shown(_hud, "PauseMenu"), "Resume closes the pause menu")
	_probe.check(not _tree.paused, "the match runs again after Resume")
	_probe.check(not _ctx.is_input_blocked(), "play input is back after Resume")
	if DisplayServer.get_name() != "headless" and _ctx.local_combatant() != null:
		var captured: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		_probe.check(captured, "mouse is captured again for the player")
	await _probe.tap(KEY_ESCAPE)
	_probe.check(_probe.shown(_hud, "PauseMenu"), "Esc opens the pause menu again")
	await _probe.tap(KEY_ESCAPE)
	_probe.check(not _probe.shown(_hud, "PauseMenu") and not _tree.paused, "Esc closes it too")


## Leave match asks first, starts on Stay, and backing out returns to the menu.
func _leave_question() -> void:
	await _probe.tap(KEY_ENTER)
	var words: String = _probe.texts(_probe.node(_hud, "LeaveConfirm"))
	_probe.check(words.contains("Leave the match?"), "Leave match asks before leaving")
	_probe.check(_probe.focused_text() == "Stay", "the question starts on Stay")
	_probe.check(_probe.shown(_hud, "PauseMenu"), "the match has not been left")
	await _probe.shot("7_pause_leave_question")
	await _probe.tap(KEY_LEFT)
	_probe.check(_probe.focused_text() == "Stay", "left from Stay stays put")
	await _probe.tap(KEY_RIGHT)
	_probe.check(_probe.focused_text() == "Leave", "right moves to Leave")
	await _probe.tap(KEY_ESCAPE)
	var back: bool = _probe.shown(_hud, "PauseMenu") and not _probe.shown(_hud, "LeaveConfirm")
	_probe.check(back, "Esc backs out of the question, not out of the menu")
	_probe.check(_probe.focused_text() == "Leave match", "and focus is back on Leave match")
	await _probe.pad_tap(JOY_BUTTON_A)
	_probe.check(_probe.focused_text() == "Stay", "a controller gets the same question")
	await _probe.pad_tap(JOY_BUTTON_A)
	_probe.check(_probe.focused_text() == "Leave match", "choosing Stay returns to the menu")
	await _probe.tap(KEY_F1)


## The same menu, start to finish, with nothing but a controller.
func pad_state() -> void:
	_probe.pad(JOY_BUTTON_BACK, true)
	# Counted in frames, not seconds: the press is read in the next frame and the scoreboard
	# is up in the one after. Three frames is one to spare, on a fast display or a slow one.
	await _probe.frames(3)
	_probe.check(_probe.shown(_hud, "Scoreboard"), "controller Back holds the scoreboard up")
	_probe.pad(JOY_BUTTON_BACK, false)
	await _probe.wait(0.2)
	_probe.check(not _probe.shown(_hud, "Scoreboard"), "scoreboard hides when Back is let go")
	await _probe.pad_tap(JOY_BUTTON_START)
	_probe.check(_probe.shown(_hud, "PauseMenu"), "controller Start opens the pause menu")
	_probe.check(_probe.focused_text() == "Resume", "controller lands on Resume")
	var words: String = _probe.texts(_probe.node(_hud, "PauseMenu"))
	_probe.check(words.contains("Start also"), "the pause hint names the controller button")
	await _probe.pad_tap(JOY_BUTTON_DPAD_DOWN)
	_probe.check(_probe.focused_text() == "Settings", "d-pad down moves to Settings")
	await _probe.pad_tap(JOY_BUTTON_DPAD_RIGHT)
	_probe.check(_probe.focused_text() == "Settings", "d-pad right does not lose the focus")
	await _probe.pad_tap(JOY_BUTTON_DPAD_UP)
	_probe.check(_probe.focused_text() == "Resume", "d-pad up moves back to Resume")
	await _probe.pad_tap(JOY_BUTTON_A)
	await _probe.wait(0.1)
	var closed: bool = not _probe.shown(_hud, "PauseMenu") and not _tree.paused
	_probe.check(closed, "controller A on Resume closes the menu")
	await _probe.pad_tap(JOY_BUTTON_START)
	_probe.check(_probe.shown(_hud, "PauseMenu"), "controller Start opens it again")
	await _probe.pad_tap(JOY_BUTTON_B)
	closed = not _probe.shown(_hud, "PauseMenu") and not _tree.paused
	_probe.check(closed, "controller B backs out of the pause menu")


## Solo play is held when the controller in use drops out. The pause menu must say so.
func pad_lost_state() -> void:
	_ctx.events.toast.emit("Controller disconnected")
	_ctx.block_input(&"pad_lost", true)
	await _probe.wait(0.2)
	var opened: bool = _probe.shown(_hud, "PauseMenu") and _tree.paused
	_probe.check(opened, "losing the controller in solo play opens the pause menu")
	var words: String = _probe.texts(_probe.node(_hud, "PauseMenu"))
	_probe.check(words.begins_with("Controller disconnected"), "the title says why it paused")
	_probe.check(words.contains("press any key to carry on"), "the note says what to do")
	await _probe.shot("7_pause_pad_lost")
	await _probe.tap(KEY_DOWN)
	_probe.check(_probe.shown(_hud, "PauseMenu"), "arrow keys still steer the menu")
	await _probe.tap(KEY_F)
	var carried_on: bool = not _probe.shown(_hud, "PauseMenu") and not _tree.paused
	_probe.check(carried_on, "any other key carries on with the keyboard")
	_probe.check(not _ctx.is_blocked_by(&"pad_lost"), "and play is no longer held")
	_ctx.events.toast.emit("Controller disconnected")
	await _probe.wait(0.2)
	var shut: bool = not _probe.shown(_hud, "PauseMenu")
	_probe.check(shut, "a disconnect that does not hold play leaves the menu shut")


## An online match must keep running behind the menu.
func online_pause_state() -> void:
	_ctx.options.networked = true
	await _probe.tap(KEY_ESCAPE)
	await _probe.wait(0.2)
	var open_and_running: bool = _probe.shown(_hud, "PauseMenu") and not _tree.paused
	_probe.check(open_and_running, "an online match does not pause")
	_probe.check(_ctx.is_input_blocked(), "play input is still blocked in the online pause menu")
	var words: String = _probe.texts(_probe.node(_hud, "PauseMenu"))
	_probe.check(words.begins_with("Menu"), "online it is titled Menu, since nothing is paused")
	await _probe.shot("7_pause_online")
	await _probe.tap(KEY_ESCAPE)
	_ctx.options.networked = false
