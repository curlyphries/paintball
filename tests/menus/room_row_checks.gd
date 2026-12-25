extends RefCounted
## Test helper for the room screen walk: the host's rows of choices. That every choice
## fits its box, and that "When tagged" can be picked with a controller alone.

const Probe: GDScript = preload("res://tests/ui/hud_probe.gd")
const OPTIONS := "Margin/Panel/Column/Room/HostOptions"
const START := "Margin/Panel/Column/Footer/StartButton"
const SUMMARY := "Margin/Panel/Column/Room/Summary"
const SETTLE := 0.3

var _probe: Probe
var _viewport: Viewport


func _init(probe: Probe, viewport: Viewport) -> void:
	_probe = probe
	_viewport = viewport


## Every value the host can pick fits its box, whatever the mode.
func none_clipped(lobby: Control) -> void:
	for row: Node in lobby.get_node(OPTIONS).get_children():
		var option: MenuOptionRow = row as MenuOptionRow
		if option == null or not option.is_visible_in_tree():
			continue
		var value: Label = option.get("_value")
		var font: Font = value.get_theme_font(&"font")
		var font_size: int = value.get_theme_font_size(&"font_size")
		# A row that lets a long choice wrap may take two lines for it, and no more.
		var wraps: bool = value.autowrap_mode != TextServer.AUTOWRAP_OFF
		var lines: float = 2.2 if wraps else 1.2
		var room := Vector2(value.size.x, font.get_height(font_size) * lines)
		for text: String in option.get("_labels"):
			var needs: Vector2 = font.get_multiline_string_size(
				text, HORIZONTAL_ALIGNMENT_LEFT, value.size.x if wraps else -1.0, font_size
			)
			var fits: bool = needs.x <= room.x and needs.y <= room.y
			_probe.check(fits, "'%s' fits its box in %s (%s)" % [text, option.title(), needs])
		var box: Rect2 = option.get_global_rect().grow(0.5)
		_probe.check(box.encloses(value.get_global_rect()), "%s keeps its row" % option.title())
		# A hint has one line. A second one makes the row taller than the screen has room for.
		var hint: Label = option.get("_hint")
		var one_line: bool = not hint.visible or hint.get_line_count() == 1
		_probe.check(one_line, "the hint of %s is one line: %s" % [option.title(), hint.text])


## By controller alone: up from Start to "When tagged", and right picks your base
## for the whole room. The row grows no taller for it, so the screen still fits. True
## when your base is picked and the caller can look at the screen with it.
func pick_your_base(lobby: Control) -> bool:
	var session: LobbySession = lobby.get("session")
	(lobby.get_node(START) as Button).grab_focus()
	await _probe.pad_tap(JOY_BUTTON_DPAD_UP)
	await _probe.pad_tap(JOY_BUTTON_DPAD_UP)
	var row: MenuOptionRow = _viewport.gui_get_focus_owner() as MenuOptionRow
	var found: bool = row != null and row.title() == LobbyChoices.TITLES[LobbyChoices.TAGGED]
	_probe.check(found, "up twice from Start is the When tagged row")
	if not found:
		return false
	_probe.check(row.value_text() == "Come back somewhere new", "a new room: " + row.value_text())
	_probe.check(row.hint() != "", "with a line under it saying what that means")
	var height: float = row.size.y
	await _probe.pad_tap(JOY_BUTTON_DPAD_RIGHT)
	await _probe.wait(SETTLE)
	_probe.check(row.value_text() == "Come back at your base", "right picks: " + row.value_text())
	var at_base: bool = session.room.when_tagged == MatchOptions.WhenTagged.AT_BASE
	_probe.check(at_base, "and the room takes it, for every machine in the match")
	_probe.check(row.choice_count() == 2, "two ways back are offered, and no third")
	_probe.check(row.hint() == "At your team's base", "the line under it follows: " + row.hint())
	_probe.check(is_equal_approx(row.size.y, height), "the row is no taller for it")
	await _probe.pad_tap(JOY_BUTTON_DPAD_LEFT)
	_probe.check(row.value_text() == "Come back somewhere new", "left steps back")
	await _probe.pad_tap(JOY_BUTTON_DPAD_RIGHT)
	await _probe.pad_tap(JOY_BUTTON_DPAD_DOWN)
	await _probe.pad_tap(JOY_BUTTON_DPAD_DOWN)
	_probe.check(_probe.focused_text() == "START MATCH", "and down twice is Start again")
	await _probe.wait(SETTLE)
	return session.room.when_tagged == MatchOptions.WhenTagged.AT_BASE


## The host picked "at your base": a guest reads it in the line about the match.
func guest_is_told_about_the_base(lobby: Control, host_id: int) -> void:
	var theirs := LobbyRoom.new()
	theirs.make_valid(GameCatalog.load_default())
	theirs.when_tagged = MatchOptions.WhenTagged.AT_BASE
	NetworkManager.game_data_received.emit(host_id, NetProtocol.lobby_state(theirs.options(), {}))
	await _probe.wait(SETTLE)
	var summary: Label = lobby.get_node(SUMMARY) as Label
	var told: bool = (
		summary.is_visible_in_tree() and summary.text.contains("come back at their base")
	)
	_probe.check(told, "a guest is told tagged players come back at their base: " + summary.text)
