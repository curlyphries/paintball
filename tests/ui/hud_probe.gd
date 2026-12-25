extends RefCounted
## Test helper: presses keys, waits and takes screenshots for the HUD state runner.

var out_prefix: String = ""
var failures: Array[String] = []
var _tree: SceneTree
## The game's own clock since the walk began, and the frames it took.
var _game_seconds: float = 0.0
var _frames: int = 0
var _began_msec: int = Time.get_ticks_msec()


func _init(tree: SceneTree) -> void:
	_tree = tree
	_tree.process_frame.connect(_on_frame)


func check(ok: bool, what: String) -> void:
	if ok:
		print("[hud] ok: ", what)
	else:
		failures.append(what)
		print("[hud] FAIL: ", what)


## Waits this many seconds of the game's own clock: the one every `_process(delta)` in the
## match and its HUD counts by. It keeps counting while the match is paused. It is not the
## clock on the wall. Godot hands a frame 0.13 s at most (eight physics steps) however long
## the frame really took, so on a slow display the game runs slower than the wall clock:
## 16% of it was measured on a hidden display, at 0.8 s a frame. A wait by the wall clock
## (a timer that ignores the time scale is one) was over there before the HUD had faded
## anything, and a short one was over in the very frame it began.
## It comes back at the start of a frame, after every node has run the last frame counted.
func wait(seconds: float) -> void:
	var waited: float = 0.0
	while waited < seconds:
		await _tree.process_frame
		waited += _tree.root.get_process_delta_time()
	await _tree.process_frame


## Waits this many frames, however long each takes. For something that has to be there in
## the frame after a press, where a wait in seconds would let it be late and still pass.
func frames(count: int) -> void:
	for _i: int in count:
		await _tree.process_frame


## One line about the two clocks, for the end of a walk: on a slow display it says how slow.
func clocks() -> String:
	var wall: float = (Time.get_ticks_msec() - _began_msec) / 1000.0
	return (
		"%.0f s of game time in %.0f s by the clock, %d frames of %.0f ms"
		% [_game_seconds, wall, _frames, 1000.0 * wall / maxi(_frames, 1)]
	)


func until(condition: Callable, timeout: float) -> bool:
	var waited: float = 0.0
	while not condition.call() and waited < timeout:
		await _tree.process_frame
		waited += _tree.root.get_process_delta_time()
	return condition.call()


func _on_frame() -> void:
	_game_seconds += _tree.root.get_process_delta_time()
	_frames += 1


func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


## A full press and release, with a frame between so the game sees both.
func tap(code: Key) -> void:
	key(code, true)
	await _tree.process_frame
	await _tree.process_frame
	key(code, false)
	await _tree.process_frame
	await _tree.process_frame


func pad(button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	event.pressure = 1.0 if pressed else 0.0
	Input.parse_input_event(event)


## The same with a button of a controller.
func pad_tap(button: JoyButton) -> void:
	pad(button, true)
	await _tree.process_frame
	await _tree.process_frame
	pad(button, false)
	await _tree.process_frame
	await _tree.process_frame


func node(hud: Node, node_name: String) -> Node:
	return hud.find_child(node_name, true, false)


## Every visible line of text under a node, joined up, for "does it say X" checks.
func texts(root: Node) -> String:
	var found: PackedStringArray = []
	for label: Node in root.find_children("*", "Label", true, false):
		var line: Label = label as Label
		if line.is_visible_in_tree() and line.modulate.a > 0.0:
			found.append(line.text)
	return " | ".join(found)


## The smallest font size on any visible line of text under a node. 99 when there is none.
func smallest_font(root: Node) -> int:
	var smallest: int = 99
	for label: Node in root.find_children("*", "Label", true, false):
		var line: Label = label as Label
		if line.is_visible_in_tree() and line.modulate.a > 0.0 and line.text.strip_edges() != "":
			smallest = mini(smallest, line.get_theme_font_size(&"font_size"))
	return smallest


func shown(hud: Node, node_name: String) -> bool:
	var found: Control = node(hud, node_name) as Control
	return found != null and found.is_visible_in_tree()


## Saves <out>_<label>.png when a real renderer is running. Headless runs skip it.
func shot(label: String) -> void:
	if out_prefix == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image: Image = _tree.root.get_texture().get_image()
	var path: String = "%s_%s.png" % [out_prefix, label]
	# A picture that was not written is a failed check. A walk pointed at a folder that is
	# not there must not pass with no pictures at all.
	var saved: Error = image.save_png(path)
	if saved == OK:
		print("[hud] saved ", path)
	else:
		check(false, "could not save %s (%s)" % [path, error_string(saved)])


func focused_text() -> String:
	var owner: Control = _tree.root.gui_get_focus_owner()
	return (owner as Button).text if owner is Button else ""
