extends Node
## Shared by the menu walk tests: presses pad and keyboard buttons as real input, waits for
## scenes, counts checks and exits with a pass or fail code. A walk script extends this.
##
## A walk changes settings, so it never runs in the player's own save folder. The game
## starts itself again with its save folder moved to a new, empty one (WalkHome), and
## that second copy does the walking. Nothing the player saved is read, moved or deleted.

const WAIT_FRAMES := 240
## The smallest type a menu may show at 1280x720.
const SMALLEST_TEXT := 14

var _failures: Array[String] = []
var _checks: int = 0
## The settings files a walk writes. They are in the walk's own folder, which starts
## empty, so the list is only checked: a file already there means the folder is not new.
var _guarded: Array[String] = []


func _ready() -> void:
	_start.call_deferred()


## The walk itself. Overridden by each runner.
func _walk() -> void:
	pass


func _start() -> void:
	if not WalkHome.is_here():
		get_tree().quit(await WalkHome.run_again(get_tree()))
		return
	# Stay alive across scene changes: stop being the current scene before the first one.
	get_tree().current_scene = null
	# Every walk starts with the keyboard in hand, whatever the last run or screen saw.
	GameSettings.last_input_device = InputGlyphs.Device.KEYBOARD_MOUSE
	GameSettings.last_pad_device = -1
	for path: String in _guarded:
		_check(not FileAccess.file_exists(path), "the walk starts with no %s" % path, "found")
	await _walk()
	_finish()


func _open(scene_path: String) -> void:
	get_tree().change_scene_to_file(scene_path)
	await _wait_for_scene(scene_path)


func _wait_for_scene(scene_path: String) -> void:
	for i: int in WAIT_FRAMES:
		await get_tree().process_frame
		var scene: Node = get_tree().current_scene
		if scene != null and scene.scene_file_path == scene_path and scene.is_node_ready():
			await get_tree().process_frame
			await _wait_out_the_hold(scene)
			_check(true, "now on %s" % scene_path.get_file(), "")
			return
	var current: Node = get_tree().current_scene
	_check(
		false,
		"expected to arrive at %s" % scene_path,
		current.scene_file_path if current else "no scene"
	)


## A screen that has just opened or changed may take no press for a moment
## (ClickGuard.hold_screen).
func _wait_out_the_hold(scene: Node) -> void:
	var guard: Node = scene.get_node_or_null(^"ClickGuard")
	while is_instance_valid(guard) and guard.is_processing_input():
		await get_tree().process_frame


## The control with this node name under the scene on screen, however deep it is.
func _find(node_name: String) -> Control:
	return get_tree().current_scene.find_child(node_name, true, false) as Control


## Presses and lets go, as real input: through Input, not by calling the control.
func _tap(event: InputEvent, settle: bool = true) -> void:
	var release: InputEvent = event.duplicate()
	release.set(&"pressed", false)
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	if settle:
		await get_tree().process_frame


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	return event


func _key(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	return event


func _focused() -> Control:
	return get_viewport().gui_get_focus_owner()


func _focus_name() -> String:
	var control: Control = _focused()
	if control == null:
		return "nothing"
	if control is MenuRow:
		return "row '%s'" % (control as MenuRow).title()
	if control is Button:
		return "button '%s'" % (control as Button).text
	return String(control.name)


## Presses a d-pad direction until the focused control is named `wanted`, at most `limit` times.
func _press_until(button: JoyButton, wanted: String, limit: int = 14) -> void:
	for i: int in limit:
		if _focus_name() == wanted or String(_focused().name if _focused() else &"") == wanted:
			break
		await _tap(_pad(button))
	var reached: bool = (
		_focus_name() == wanted or String(_focused().name if _focused() else &"") == wanted
	)
	_check(reached, "the d-pad reaches %s" % wanted, _focus_name())


## The words on the label or button with this node name, or "" if there is none on screen.
func _text_of(node_name: String) -> String:
	var control: Control = _find(node_name)
	if control == null or not control.is_visible_in_tree():
		return ""
	return str(control.get(&"text"))


## Checks what is on screen right now: no text smaller than 14 px, and nothing that
## carries text hanging off the edge of the window. Lists that scroll are left out of the
## second check, because being cut off is how they work.
func _check_layout(screen: String) -> void:
	var small: PackedStringArray = []
	var outside: PackedStringArray = []
	var window: Rect2 = get_viewport().get_visible_rect().grow(1.0)
	for control: Control in _text_controls(get_tree().current_scene):
		var words: String = str(control.get(&"text")).strip_edges()
		if words.is_empty():
			continue
		if control.get_theme_font_size(&"font_size") < SMALLEST_TEXT:
			small.append("%s (%d px)" % [words.left(24), control.get_theme_font_size(&"font_size")])
		if not _scrolls(control) and not window.encloses(control.get_global_rect()):
			outside.append("%s %s" % [words.left(24), control.get_global_rect()])
	_check(small.is_empty(), "%s: no text under %d px" % [screen, SMALLEST_TEXT], ", ".join(small))
	_check(outside.is_empty(), "%s: nothing hangs off the window" % screen, ", ".join(outside))


## Checks the screen's rows did not push its panel past the tallest it may be. A walk runs
## in a taller window than a player's, so a panel that grew here would hang off the bottom
## of a 720-line screen without the check above ever seeing it.
func _check_fits_panel(screen: String) -> void:
	var tallest: float = 0.0
	for node: Node in get_tree().current_scene.find_children("*", "PanelContainer", true, false):
		var panel: PanelContainer = node as PanelContainer
		if panel.theme_type_variation == &"MenuPanel" and panel.is_visible_in_tree():
			tallest = maxf(tallest, panel.size.y)
	_check(
		tallest > 0.0 and tallest <= MenuFrame.MAX_PANEL.y + 0.5,
		"%s: everything fits a 720-line screen" % screen,
		"panel is %d tall, the most is %d" % [int(tallest), int(MenuFrame.MAX_PANEL.y)]
	)


func _text_controls(root: Node) -> Array[Control]:
	var found: Array[Control] = []
	for node: Node in root.find_children("*", "Control", true, false):
		var control: Control = node as Control
		var has_words: bool = control is Label or control is Button or control is LineEdit
		if has_words and control.is_visible_in_tree():
			found.append(control)
	return found


func _scrolls(control: Control) -> bool:
	var parent: Node = control.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			return true
		parent = parent.get_parent()
	return false


func _check(passed: bool, what: String, detail: Variant) -> void:
	_checks += 1
	if passed:
		print("[menus] ok   ", what)
	else:
		_failures.append(what)
		print("[menus] FAIL ", what, " (got: ", detail, ")")


func _finish() -> void:
	if _failures.is_empty():
		print("[menus] PASS: %d checks" % _checks)
	else:
		print(
			"[menus] FAILED %d of %d checks: %s" % [_failures.size(), _checks, "; ".join(_failures)]
		)
	get_tree().quit(0 if _failures.is_empty() else 1)
