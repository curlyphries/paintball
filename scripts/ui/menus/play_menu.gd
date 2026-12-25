class_name PlayMenu
extends Control
## The Play screen: pick the mode, size, difficulty, map and marker, see what Play will
## start, start it.

const MATCH_SCENE := "res://scenes/match.tscn"
const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const THIS_SCENE := "res://scenes/ui/menus/play_menu.tscn"
const LOADING_NOTE := "Loading %s…"
const LOADING_LABEL := "LOADING…"
const PLAY_LABEL := "PLAY"
const START_FAILED_NOTE := "Couldn't start the match. Try again."
const BACK_FAILED_NOTE := "Couldn't open the main menu. Try again."
## Pixels between rows. Seven rows, two of them two lines tall, only just fit the panel.
const ROW_GAP := 4

## What is picked right now. Play turns this into the MatchOptions.
var selection: PlaySelection
## The scene Play opens. Tests point it at nothing to see what a failed start looks like.
var match_scene: String = MATCH_SCENE
## The file the match choices are remembered in. Tests point it at their own.
var prefs_path: String = PlayPrefs.PATH

var _catalog: GameCatalog
var _frame: MenuFrame
var _mode_row: MenuOptionRow
var _size_row: MenuOptionRow
var _difficulty_row: MenuOptionRow
var _map_row: MenuOptionRow
var _tagged_row: MenuOptionRow
var _paint_row: MenuOptionRow
var _marker_row: MenuOptionRow
var _back_button: Button
var _play_button: Button
var _leaving: bool = false


func _ready() -> void:
	_catalog = GameCatalog.load_default()
	_frame = MenuFrame.new()
	add_child(_frame)
	_frame.set_titles(
		"PLAY A MATCH", "Set up a match against bots. Left and right change a choice."
	)
	_back_button = _frame.add_back_button()
	_back_button.pressed.connect(_go_back)
	_play_button = _frame.add_footer_button(PLAY_LABEL, true)
	_play_button.pressed.connect(_play)
	if _catalog == null or _catalog.modes.is_empty() or _catalog.maps.is_empty():
		push_error("PlayMenu: the catalog has no modes or no maps, so there is nothing to play")
		_frame.set_footer_note("The game's content list didn't load. Go back and try again.")
		_play_button.disabled = true
		_back_button.grab_focus()
		return
	selection = PlaySelection.new(_catalog, GameSettings.marker_key)
	PlayPrefs.load_into(selection, prefs_path)
	_build_rows()
	_refresh()
	_play_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()


func _build_rows() -> void:
	_frame.body.add_theme_constant_override(&"separation", ROW_GAP)
	_mode_row = _add_row("Game mode", _on_mode_picked)
	_size_row = _add_row("Teams and bots", _on_size_picked)
	_difficulty_row = _add_row("Bot difficulty", _on_difficulty_picked)
	_map_row = _add_row("Map", _on_map_picked)
	_tagged_row = _add_row(PlayWords.WHEN_TAGGED_TITLE, _on_when_tagged_picked)
	# Both of this row's choices are wider than the box the other rows' choices sit in.
	_tagged_row.wrap_long_choices()
	_paint_row = _add_row("Paint colours", _on_paint_picked)
	_marker_row = _add_row(PlayWords.MARKER_TITLE, _on_marker_picked)


func _add_row(title: String, on_picked: Callable) -> MenuOptionRow:
	var row := MenuOptionRow.new()
	row.set_title(title)
	row.selection_changed.connect(on_picked)
	_frame.body.add_child(row)
	return row


## Redraws every row from the selection, so one change can never leave another row stale.
func _refresh() -> void:
	var labels := PackedStringArray()
	var hints := PackedStringArray()
	var picked: int = 0
	for config: ModeConfig in _catalog.modes:
		if config.key == selection.mode_key:
			picked = labels.size()
		labels.append(config.display_name)
		hints.append(PlayWords.mode_hint(config, selection.when_tagged))
	_mode_row.set_choices(labels, hints, picked)
	_refresh_sizes()
	_refresh_difficulty_and_map()
	_tagged_row.visible = selection.shows_when_tagged()
	_tagged_row.set_choices(
		PlayWords.WHEN_TAGGED_LABELS, PlayWords.WHEN_TAGGED_HINTS, selection.when_tagged
	)
	var paint: int = 0 if selection.team_paint else 1
	if selection.is_team_mode():
		_paint_row.set_choices(PlayWords.PAINT_LABELS, PlayWords.PAINT_HINTS, paint)
	else:
		_paint_row.set_choices(PlayWords.SOLO_PAINT_LABELS, PlayWords.SOLO_PAINT_HINTS, paint)
	_refresh_marker()
	_frame.set_footer_note(selection.summary())
	_frame.set_footer_detail(selection.detail())
	_wire_focus()


func _refresh_sizes() -> void:
	var labels := PackedStringArray()
	var hints := PackedStringArray()
	var sizes: Array[int] = selection.team_sizes()
	for count: int in sizes:
		labels.append(selection.size_choice(count))
		hints.append(selection.size_hint(count))
	_size_row.set_title("Teams and bots" if selection.is_team_mode() else "Players and bots")
	_size_row.set_choices(labels, hints, sizes.find(selection.team_size))


func _refresh_difficulty_and_map() -> void:
	var labels := PackedStringArray()
	var hints := PackedStringArray()
	var picked: int = 0
	for profile: BotProfile in _catalog.bot_profiles:
		if profile.key == selection.profile_key:
			picked = labels.size()
		labels.append(profile.display_name)
		hints.append(PlayWords.difficulty_hint(profile))
	_difficulty_row.set_choices(labels, hints, picked)
	labels = PackedStringArray()
	hints = PackedStringArray()
	picked = 0
	for info: MapInfo in selection.maps():
		if info.key == selection.map_key:
			picked = labels.size()
		labels.append(info.display_name)
		hints.append(info.description if not info.description.is_empty() else "A paintball field.")
	_map_row.set_choices(labels, hints, picked)


func _refresh_marker() -> void:
	var labels := PackedStringArray()
	var hints := PackedStringArray()
	for def: WeaponDef in selection.markers():
		labels.append(def.display_name)
		hints.append(PlayWords.marker_hint(def))
	_marker_row.set_choices(labels, hints, selection.marker_index())


## Top to bottom: the rows, then Play. Back sits beside Play.
func _wire_focus() -> void:
	var column: Array[Control] = [
		_mode_row,
		_size_row,
		_difficulty_row,
		_map_row,
		_tagged_row,
		_paint_row,
		_marker_row,
		_play_button
	]
	MenuFocus.chain_vertical(column)
	MenuFocus.chain_horizontal([_back_button, _play_button])
	MenuFocus.set_vertical([_back_button], _marker_row, _mode_row)


func _on_mode_picked(index: int) -> void:
	selection.set_mode(_catalog.modes[index].key)
	_changed()


func _on_size_picked(index: int) -> void:
	selection.team_size = selection.team_sizes()[index]
	_changed()


func _on_difficulty_picked(index: int) -> void:
	selection.profile_key = _catalog.bot_profiles[index].key
	_changed()


func _on_map_picked(index: int) -> void:
	selection.map_key = selection.maps()[index].key
	_changed()


func _on_when_tagged_picked(index: int) -> void:
	selection.when_tagged = index as MatchOptions.WhenTagged
	_changed()


func _on_paint_picked(index: int) -> void:
	selection.team_paint = index == 0
	_changed()


## The marker is not kept with the match choices: a pick made in a match, or in a room with
## friends, is remembered in the same place.
func _on_marker_picked(index: int) -> void:
	if _leaving:
		return
	selection.marker_key = selection.markers()[index].key
	GameSettings.remember_marker(selection.marker_key)
	_refresh()


func _changed() -> void:
	# Once Play is pressed the match is queued. A late press must not redraw over "Loading".
	if _leaving:
		return
	selection.make_valid()
	PlayPrefs.save(selection, prefs_path)
	_refresh()


## Says "Loading <map>" first, lets that be drawn, and only then starts the match. Loading
## a map holds the picture still for a moment, and this is what stays on screen meanwhile.
func _play() -> void:
	if _leaving:
		return
	_leaving = true
	PlayPrefs.save(selection, prefs_path)
	GameSettings.next_match = selection.to_options(THIS_SCENE)
	var info: MapInfo = selection.map()
	_frame.set_footer_note(LOADING_NOTE % (info.display_name if info != null else "the map"))
	_frame.set_footer_detail("")
	_play_button.text = LOADING_LABEL
	# The first wait can end before this frame is drawn. After the second, the note has
	# been on screen for a whole frame.
	await get_tree().process_frame
	await get_tree().process_frame
	var result: Error = ERR_FILE_NOT_FOUND
	if ResourceLoader.exists(match_scene):
		result = get_tree().change_scene_to_file(match_scene)
	if result != OK:
		_stay_here(START_FAILED_NOTE, "start %s" % match_scene, result)


func _go_back() -> void:
	if _leaving:
		return
	_leaving = true
	var result: Error = get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	if result != OK:
		_stay_here(BACK_FAILED_NOTE, "open %s" % MAIN_MENU_SCENE, result)


## The next screen did not open. Wakes the buttons up again and says so, so nobody is left
## looking at "Loading" with nothing that answers.
func _stay_here(note: String, what: String, result: Error) -> void:
	push_warning("PlayMenu: could not %s (error %d)" % [what, result])
	_leaving = false
	GameSettings.next_match = null
	_play_button.text = PLAY_LABEL
	if selection != null:
		_refresh()
	_frame.set_status(note)
	_play_button.grab_focus()
