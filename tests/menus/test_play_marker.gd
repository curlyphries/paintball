extends GutTest
## The Marker row on the Play screen: which markers it offers, what it says about them, that
## a pick is remembered, and that the screen fits with every one of them.

const SAVED_PATH := "user://test_play_marker_saved.cfg"
const PREFS_PATH := "user://test_play_marker_prefs.cfg"
const SCENE: PackedScene = preload("res://scenes/ui/menus/play_menu.tscn")

var _catalog: GameCatalog
## What the game had before the test, put back after it.
var _real_path: String = ""
var _real_marker: StringName = &""
var _real_files: PackedStringArray = []


func before_all() -> void:
	_catalog = GameCatalog.load_default()
	_real_path = GameSettings.prefs_path
	_real_marker = GameSettings.marker_key
	_real_files = _fingerprints()


func before_each() -> void:
	GameSettings.prefs_path = SAVED_PATH
	GameSettings.marker_key = &""
	_forget()


func after_all() -> void:
	GameSettings.prefs_path = _real_path
	GameSettings.marker_key = _real_marker
	_forget()
	assert_eq(_fingerprints(), _real_files, "the player's own choices were left alone")


func test_the_selection_offers_every_main_marker_and_never_the_backup() -> void:
	var selection := PlaySelection.new(_catalog)
	assert_eq(selection.markers(), _catalog.primaries())
	assert_gt(selection.markers().size(), 1, "there is something to pick")
	assert_does_not_have(selection.markers(), _catalog.sidearm())
	assert_eq(selection.marker_key, _catalog.primaries()[0].key, "it starts on the first")


func test_a_saved_marker_the_game_does_not_have_falls_back_to_the_first() -> void:
	for odd: StringName in [&"gone", &"", _catalog.sidearm().key]:
		var selection := PlaySelection.new(_catalog, odd)
		assert_eq(selection.marker_index(), 0, odd)
		assert_eq(selection.marker_key, _catalog.primaries()[0].key, odd)


func test_the_marker_line_is_what_it_is_good_at_then_its_numbers() -> void:
	var def := WeaponDef.new()
	def.display_name = "Tester"
	def.blurb = "A marker for testing."
	def.fire_interval = 0.5
	def.magazine = 20
	def.range_metres = 40.0
	var numbers: String = "2 shots a second · 20 in the hopper · reaches 40 m"
	assert_eq(PlayWords.marker_hint(def), "A marker for testing.\n%s" % numbers)
	def.class_word = "All-rounder"
	assert_eq(
		PlayWords.marker_hint(def),
		"All-rounder · A marker for testing.\n%s" % numbers,
		"the kind of marker leads the line"
	)
	def.class_word = ""
	def.blurb = ""
	assert_eq(PlayWords.marker_hint(def), numbers)


func test_the_row_offers_them_all_and_opens_on_the_one_brought_last_time() -> void:
	var picked: WeaponDef = _catalog.primaries()[1]
	GameSettings.marker_key = picked.key
	var menu: PlayMenu = _open()
	var row: MenuOptionRow = _row(menu, PlayWords.MARKER_TITLE)
	assert_not_null(row, "the Play screen has a Marker row")
	assert_eq(row.choice_count(), _catalog.primaries().size())
	assert_eq(row.value_text(), picked.display_name)
	assert_eq(row.hint(), PlayWords.marker_hint(picked))
	assert_false(FileAccess.file_exists(SAVED_PATH), "looking at the Play screen saves nothing")
	assert_false(FileAccess.file_exists(PREFS_PATH))


func test_changing_the_marker_is_remembered() -> void:
	var menu: PlayMenu = _open()
	var row: MenuOptionRow = _row(menu, PlayWords.MARKER_TITLE)
	row.step(1)
	var wanted: WeaponDef = _catalog.primaries()[1]
	assert_eq(row.value_text(), wanted.display_name)
	assert_eq(GameSettings.marker_key, wanted.key)
	GameSettings.marker_key = &""
	GameSettings.load_prefs()
	assert_eq(GameSettings.marker_key, wanted.key, "and it is in the file")
	assert_eq(_row(_open(), PlayWords.MARKER_TITLE).value_text(), wanted.display_name)


func test_play_starts_the_match_with_the_marker_and_lets_it_be_remembered() -> void:
	var menu: PlayMenu = _open()
	_row(menu, PlayWords.MARKER_TITLE).step(-1)
	var options: MatchOptions = menu.selection.to_options("res://somewhere.tscn")
	assert_eq(options.marker_key, _catalog.primaries()[-1].key)
	assert_true(options.remember_marker, "a pick made in the match counts as one made here")


func test_the_marker_row_sits_between_paint_and_play() -> void:
	var menu: PlayMenu = _open()
	var row: MenuOptionRow = _row(menu, PlayWords.MARKER_TITLE)
	var play: Control = menu.find_child("PlayButton", true, false) as Control
	var back: Control = menu.find_child("BackButton", true, false) as Control
	assert_eq(row.get_node(row.focus_neighbor_bottom), play)
	assert_eq(play.get_node(play.focus_neighbor_top), row)
	assert_eq((row.get_node(row.focus_neighbor_top) as MenuRow).title(), "Paint colours")
	assert_eq((play.get_node(play.focus_neighbor_bottom) as MenuRow).title(), "Game mode")
	assert_eq(play.get_node(play.focus_neighbor_left), back)
	assert_eq(back.get_node(back.focus_neighbor_top), row, "up from Back is the last row too")
	assert_eq(get_viewport().gui_get_focus_owner(), play, "and the screen still opens on Play")


func test_every_markers_line_fits_the_play_screen_without_growing_it() -> void:
	var menu: PlayMenu = _open()
	var row: MenuOptionRow = _row(menu, PlayWords.MARKER_TITLE)
	for index: int in row.choice_count():
		await wait_process_frames(2)
		_check_fit(menu, "with the %s picked" % row.value_text())
		row.step(1)


func test_the_play_screen_fits_in_every_mode_and_when_tagged_choice() -> void:
	var menu: PlayMenu = _open()
	var modes: MenuOptionRow = _row(menu, "Game mode")
	var tagged: MenuOptionRow = _row(menu, PlayWords.WHEN_TAGGED_TITLE)
	assert_eq(modes.choice_count(), _catalog.modes.size())
	for index: int in modes.choice_count():
		var turns: int = tagged.choice_count() if tagged.visible else 1
		for turn: int in turns:
			await wait_process_frames(2)
			var words: String = tagged.value_text() if tagged.visible else "-"
			_check_fit(menu, "%s, when tagged: %s" % [modes.value_text(), words])
			if tagged.visible:
				tagged.step(1)
		modes.step(1)


func _open() -> PlayMenu:
	var menu: PlayMenu = SCENE.instantiate() as PlayMenu
	menu.prefs_path = PREFS_PATH
	add_child_autofree(menu)
	return menu


func _row(menu: PlayMenu, title: String) -> MenuOptionRow:
	for node: Node in menu.find_children("*", "PanelContainer", true, false):
		if node is MenuOptionRow and (node as MenuOptionRow).title() == title:
			return node as MenuOptionRow
	return null


## The panel is no taller than a 720-line screen has room for.
func _check_fit(menu: PlayMenu, words: String) -> void:
	var tall: float = 0.0
	for node: Node in menu.find_children("*", "PanelContainer", true, false):
		var panel: PanelContainer = node as PanelContainer
		if panel.theme_type_variation == &"MenuPanel" and panel.is_visible_in_tree():
			tall = maxf(tall, panel.size.y)
	assert_between(tall, 1.0, MenuFrame.MAX_PANEL.y + 0.5, words)


func _forget() -> void:
	for path: String in [SAVED_PATH, PREFS_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## What the player's own two files hold. "" for one that isn't there.
func _fingerprints() -> PackedStringArray:
	var found: PackedStringArray = []
	for path: String in [GameSettings.PREFS_PATH, PlayPrefs.PATH]:
		found.append(FileAccess.get_md5(path) if FileAccess.file_exists(path) else "")
	return found
