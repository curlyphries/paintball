class_name HudMatchOverPanel
extends Control
## The end-of-match screen: who won, the final score, how your own match went, everybody's
## numbers and what to do next.

const REASON := &"match_over"
## The table gets what is left of the screen once the header and the buttons have theirs.
## It tightens its rows first and scrolls only if that is not enough.
const SCREEN_HEIGHT := 720.0
const EDGE_GAP := 12.0
const LINE_GAP := 8
const SMALLEST_TABLE := 120.0

var _ctx: MatchContext
var _match: Match
var _gate: HudModalGate
var _frame: PanelContainer
var _lines: VBoxContainer
var _play_again: Button
var _main_menu: Button
var _table: HudScoreTable
var _scroll: ScrollContainer
## The lines about one player each. The table has the same numbers, so these give it their
## height when it needs that.
var _players: VBoxContainer
## While it holds, the buttons stay locked: a shot or a jump already under way must not
## pick one.
var _guard := TypingGuard.new()


func setup(ctx: MatchContext, p_match: Match, gate: HudModalGate) -> void:
	_ctx = ctx
	_match = p_match
	_gate = gate
	visible = false
	add_child(_guard)
	_guard.let_go.connect(_open_buttons)
	ctx.events.match_over.connect(_on_match_over)


func _open_buttons() -> void:
	_play_again.disabled = false
	_main_menu.disabled = false
	if get_viewport().gui_get_focus_owner() != _main_menu:
		_play_again.grab_focus()


func _on_match_over(result: int) -> void:
	if visible:
		return
	MenuPad.ensure_actions()
	_guard.hold()
	_build(result)
	visible = true
	_gate.open(REASON)
	_play_again.grab_focus()


func _build(result: int) -> void:
	var dim := ColorRect.new()
	dim.color = Color(HudStyle.INK, 0.74)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	_frame = HudStyle.panel(0.9, 14)
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	centre.add_child(_frame)
	_lines = VBoxContainer.new()
	_lines.add_theme_constant_override(&"separation", LINE_GAP)
	_frame.add_child(_lines)
	_add_header(result)
	_add_table()
	_add_buttons()
	_fit_table()


## Who won, why it ended, who did best and how your own match went.
func _add_header(result: int) -> void:
	var words: VBoxContainer = _add_words()
	var summary := HudMatchSummary.new(_ctx)
	_centre(words, HudStyle.label(summary.headline(result), 48, summary.headline_color(result)))
	var why: String = summary.reason(result)
	if why != "":
		var reason: Label = HudStyle.label(why, 21)
		reason.name = "Reason"
		_centre(words, reason)
	if not summary.reason_covers_score(result):
		_centre(words, summary.final_score(result))
	_players = _add_words()
	_players.name = "Players"
	for line: String in [summary.top_player(), summary.own_match()] as Array[String]:
		if line != "":
			_centre(_players, HudStyle.label(line, 16, HudStyle.DIM))
	_players.visible = _players.get_child_count() > 0


func _add_words() -> VBoxContainer:
	var words := VBoxContainer.new()
	words.add_theme_constant_override(&"separation", 2)
	_lines.add_child(words)
	return words


func _centre(words: VBoxContainer, line: Control) -> void:
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	words.add_child(line)


func _add_table() -> void:
	_table = HudScoreTable.new()
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_scroll.add_child(_table)
	_lines.add_child(_scroll)


## Sizes the table for what else is on the screen.
func _fit_table() -> void:
	var room: float = _room_for_table()
	_table.show_board(_ctx)
	var wanted: Vector2 = _table.get_combined_minimum_size()
	if wanted.y > room:
		_table.roomy_rows = 0
		_table.show_board(_ctx)
		wanted = _table.get_combined_minimum_size()
	if wanted.y > room and _players.visible:
		# Before any row has to scroll out of sight.
		_players.visible = false
		room = _room_for_table()
	_scroll.custom_minimum_size = Vector2(wanted.x, minf(wanted.y, room))


## The height the table may have: the screen less everything else on the end screen.
func _room_for_table() -> float:
	var rest: float = 0.0
	var shown: int = 0
	for child: Node in _lines.get_children():
		var item: Control = child as Control
		if item == null or not item.visible:
			continue
		shown += 1
		if item != _scroll:
			rest += item.get_combined_minimum_size().y
	rest += float(LINE_GAP * maxi(shown - 1, 0))
	# The frame's own padding, top and bottom.
	_scroll.custom_minimum_size = Vector2.ZERO
	rest += _frame.get_combined_minimum_size().y - _lines.get_combined_minimum_size().y
	var screen: float = size.y if size.y > 0.0 else SCREEN_HEIGHT
	return maxf(screen - rest - EDGE_GAP * 2.0, SMALLEST_TABLE)


func _add_buttons() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 20)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_lines.add_child(row)
	# Online, one player can't restart the match for everyone. They all go back to the room.
	var online: bool = _ctx.options.networked
	var leave_words: String = HudMatchSummary.leave_words(_ctx.options)
	_play_again = HudStyle.button(leave_words if online else "Play again")
	_main_menu = HudStyle.button(leave_words)
	_main_menu.visible = not online
	for button: Button in [_play_again, _main_menu] as Array[Button]:
		row.add_child(button)
		button.disabled = true
	_play_again.pressed.connect(_on_play_again)
	_main_menu.pressed.connect(_on_main_menu)
	_link(_play_again, _main_menu if _main_menu.visible else _play_again)
	_link(_main_menu, _play_again)


## Left and right go from one button to the other. Up and down stay put.
func _link(button: Button, other: Button) -> void:
	var here: NodePath = button.get_path_to(button)
	var there: NodePath = button.get_path_to(other)
	button.focus_neighbor_left = there
	button.focus_neighbor_right = there
	button.focus_next = there
	button.focus_previous = there
	button.focus_neighbor_top = here
	button.focus_neighbor_bottom = here


## The same match once more: the same mode on the same map.
func _on_play_again() -> void:
	if _ctx.options.networked:
		_on_main_menu()
		return
	var options: MatchOptions = _ctx.options
	if options.remember_marker:
		# With the marker they last picked, not the one they came with.
		options.marker_key = GameSettings.marker_key
	_gate.release_all()
	GameSettings.next_match = options
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_main_menu() -> void:
	_gate.release_all()
	get_tree().paused = false
	_match.leave()
