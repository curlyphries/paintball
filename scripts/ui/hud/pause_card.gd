class_name HudPauseCard
extends PanelContainer
## The pause menu's main card: why it is up, then Resume, Settings and Leave match in a
## column that stops at both ends.

signal resume_pressed
signal settings_pressed
signal leave_pressed

const NOTE_WIDTH := 356.0
const HINT := "%s also takes you back to the match"
const HINT_CLICK := "%s also takes you back. Then click once to aim."

var resume: Button
var settings: Button
var leave: Button

var _title: Label
var _note: Label
var _hint: Label


func _init() -> void:
	add_theme_stylebox_override(&"panel", HudStyle.backing(0.92, 8, 20))
	mouse_filter = Control.MOUSE_FILTER_STOP
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 14)
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(lines)
	_title = HudStyle.label("", 40)
	_note = HudStyle.label("", 17, HudStyle.DIM)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(NOTE_WIDTH, 0.0)
	resume = HudStyle.button("Resume")
	settings = HudStyle.button("Settings")
	leave = HudStyle.button("Leave match")
	_hint = HudStyle.label("", 15, HudStyle.DIM)
	for line: Control in [_title, _note, resume, settings, leave, _hint]:
		lines.add_child(line)
		if line is Label:
			(line as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	resume.pressed.connect(resume_pressed.emit)
	settings.pressed.connect(settings_pressed.emit)
	leave.pressed.connect(leave_pressed.emit)
	for button: Button in [resume, settings, leave]:
		button.focus_neighbor_left = button.get_path_to(button)
		button.focus_neighbor_right = button.get_path_to(button)
	_link_column()


## Says why the menu is up: the player paused, the controller dropped out, or (online) that
## the match is still running behind it.
func show_reason(online: bool, lost_pad: bool) -> void:
	var tint: Color = HudStyle.DIM
	_title.text = "Menu" if online else "Paused"
	_title.add_theme_font_size_override(&"font_size", 40)
	if lost_pad:
		_title.text = "Controller disconnected"
		_title.add_theme_font_size_override(&"font_size", 28)
		_note.text = "Plug it back in, or press any key to carry on with the keyboard."
		tint = HudStyle.WARN
	elif online:
		_note.text = "The match is still going while this is open."
		tint = HudStyle.WARN
	else:
		_note.text = "The game is stopped until you resume."
	_note.add_theme_color_override(&"font_color", tint)


## Names the button that also closes the menu. Pass InputNames.NONE to hide the line.
## `then_click`: the mouse only comes back to the game with a click (see needs_click).
func show_hint(button: String, then_click: bool = false) -> void:
	_hint.visible = button != InputNames.NONE
	_hint.text = (HINT_CLICK if then_click else HINT) % button


## True if the player has to click before the mouse aims again. Esc frees the mouse in a
## browser, and a browser hands it back on a click and not on a key. In fullscreen, with
## the browser's keys held for the game, Esc never frees it.
static func needs_click(device: InputGlyphs.Device, page: BrowserKeys) -> bool:
	if device != InputGlyphs.Device.KEYBOARD_MOUSE or not page.available():
		return false
	return not page.words().has(BrowserKeys.LOCKED)


## Up and down walk the column. One press up from Resume must never land on Leave match, so
## nothing wraps round.
func _link_column() -> void:
	var column: Array[Button] = [resume, settings, leave]
	for index: int in column.size():
		var button: Button = column[index]
		var above: Button = column[maxi(index - 1, 0)]
		var below: Button = column[mini(index + 1, column.size() - 1)]
		button.focus_neighbor_top = button.get_path_to(above)
		button.focus_neighbor_bottom = button.get_path_to(below)
		button.focus_next = button.get_path_to(below)
		button.focus_previous = button.get_path_to(above)
