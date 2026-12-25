extends "res://tests/menus/menu_walker.gd"
## Walks the front door with nothing but pad and keyboard presses, the way a player on a
## couch would: main menu -> Settings -> back -> Credits -> back -> Play Online -> back ->
## Play -> change every choice -> Play, then checks the match that starts is the one that
## was picked. The way to the full version is only looked at: pressing it opens a browser.
##   tools/godot.sh --headless --fixed-fps 60 res://tests/menus/menu_walk_runner.tscn
## Exits 0 when every check passes, 1 otherwise.

const MAIN_MENU := "res://scenes/main_menu.tscn"
const PLAY_MENU := "res://scenes/ui/menus/play_menu.tscn"
const SETTINGS_MENU := "res://scenes/ui/menus/settings_menu.tscn"
const CREDITS := "res://scenes/ui/menus/credits.tscn"
const LOBBY := "res://scenes/lobby.tscn"
const MATCH_SCENE := "res://scenes/match.tscn"
const TAGGED_ROW := "When you're tagged"


func _init() -> void:
	# The walk must start from "first launch" and must not disturb the player's own files.
	_guarded = [PlayPrefs.PATH, InputPrefs.PATH, GameSettings.PREFS_PATH, AudioPrefs.PATH]


func _walk() -> void:
	await _open(MAIN_MENU)
	_check(_focus_name() == "button 'PLAY'", "main menu opens with Play focused", _focus_name())
	_check_the_list()
	_check_layout("main menu")
	_check_fits_panel("main menu")
	await _walk_settings()
	await _walk_credits()
	await _walk_play_online()
	await _walk_play()


## One list, in one order.
func _check_the_list() -> void:
	var names: PackedStringArray = []
	for child: Node in _find("List").get_children():
		if child is Button:
			names.append((child as Button).text)
	var wanted: PackedStringArray = [
		"PLAY", "PLAY ONLINE", "SETTINGS", "CREDITS", "PLAY THE FULL VERSION", "QUIT"
	]
	_check(names == wanted, "the main menu is one list in the agreed order", ", ".join(names))
	_check(
		_text_of("HintLabel") == "Arrow keys move. Enter chooses.",
		"the hint under the list starts in keyboard words",
		_text_of("HintLabel")
	)


func _walk_settings() -> void:
	await _press_until(JOY_BUTTON_DPAD_DOWN, "button 'SETTINGS'")
	_check(
		_text_of("HintLabel") == "D-pad or left stick moves. A chooses.",
		"the hint follows the controller",
		_text_of("HintLabel")
	)
	await _tap(_pad(JOY_BUTTON_A), false)
	await _wait_for_scene(SETTINGS_MENU)
	_check(
		_text_of("BackButton") == "Back  (B)",
		"Settings opened with A names the B button straight away",
		_text_of("BackButton")
	)
	_check_layout("Settings, Audio")
	var row: MenuSliderRow = _focused() as MenuSliderRow
	_check(
		row != null and row.title() == "Master volume",
		"Settings opens on the master volume row",
		_focus_name()
	)
	if row == null:
		return
	var before: float = _master_level()
	var away: JoyButton = JOY_BUTTON_DPAD_LEFT if before > 0.5 else JOY_BUTTON_DPAD_RIGHT
	var home: JoyButton = JOY_BUTTON_DPAD_RIGHT if before > 0.5 else JOY_BUTTON_DPAD_LEFT
	await _tap(_pad(away))
	_check(
		not is_equal_approx(_master_level(), before),
		"the d-pad changes the volume",
		"%.2f -> %.2f" % [before, _master_level()]
	)
	await _tap(_pad(home))
	_check(
		is_equal_approx(_master_level(), before),
		"the d-pad the other way puts it back",
		"%.2f" % _master_level()
	)
	await _tap(_pad(JOY_BUTTON_B))
	await _wait_for_scene(MAIN_MENU)


## How loud everything together is right now, from 0 to 1.
func _master_level() -> float:
	return db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Master")))


func _walk_credits() -> void:
	await _press_until(JOY_BUTTON_DPAD_DOWN, "button 'CREDITS'")
	await _tap(_key(KEY_ENTER), false)
	await _wait_for_scene(CREDITS)
	_check(_focused() == _find("BackButton"), "Credits opens with Back focused", _focus_name())
	_check(
		_focus_name() == "button 'Back  (Esc)'",
		"Back names the Esc key after a key press",
		_focus_name()
	)
	_check_layout("Credits")
	await _tap(_pad(JOY_BUTTON_DPAD_UP))
	_check(
		_focus_name() == "button 'Back  (B)'",
		"Back names the B button after a pad press",
		_focus_name()
	)
	await _tap(_key(KEY_ESCAPE))
	await _wait_for_scene(MAIN_MENU)
	_check(_focus_name() == "button 'PLAY'", "coming back lands on Play again", _focus_name())


## The room screen, there and back. No room is made, so nothing goes over the network.
func _walk_play_online() -> void:
	await _press_until(JOY_BUTTON_DPAD_DOWN, "button 'PLAY ONLINE'")
	await _tap(_pad(JOY_BUTTON_A), false)
	await _wait_for_scene(LOBBY)
	_check_layout("Play Online")
	await _tap(_pad(JOY_BUTTON_B), false)
	await _wait_for_scene(MAIN_MENU)
	_check(_focus_name() == "button 'PLAY'", "B comes back to Play", _focus_name())


func _walk_play() -> void:
	await _tap(_pad(JOY_BUTTON_A), false)
	await _wait_for_scene(PLAY_MENU)
	var menu: PlayMenu = get_tree().current_scene as PlayMenu
	_check(menu != null, "Play opens the Play screen", "")
	if menu == null:
		return
	await _check_a_failed_start(menu)
	menu = get_tree().current_scene as PlayMenu
	if menu == null:
		return
	_check(
		_text_of("BackButton") == "Back  (B)",
		"the Play screen names the B button straight away",
		_text_of("BackButton")
	)
	var chosen: PlaySelection = menu.selection
	_check(
		chosen.mode_key == &"tdm" and chosen.team_size == 5 and chosen.profile_key == &"normal",
		"first launch offers 5v5 Team Deathmatch on Normal",
		chosen.summary()
	)
	_check(
		chosen.map_key == chosen.maps()[0].key, "first launch offers the first map", chosen.map_key
	)
	_check(
		_focus_name() == "button 'PLAY'", "the Play screen opens with Play focused", _focus_name()
	)
	_check_layout("Play screen")
	_check_fits_panel("Play screen")
	await _check_words_follow_the_way_back()
	await _change_choices_and_play(chosen)


## The match does not load (a broken download, say). The screen used to stay on "LOADING…"
## with Play, Back and Esc all dead. It has to wake up, say so and let the player leave.
func _check_a_failed_start(menu: PlayMenu) -> void:
	menu.match_scene = "res://nowhere/no_such_match.tscn"
	await _tap(_pad(JOY_BUTTON_A), false)
	_check(_text_of("PlayButton") == "LOADING…", "Play says it is loading", _text_of("PlayButton"))
	for i: int in 6:
		await get_tree().process_frame
	_check(get_tree().current_scene == menu, "a match that will not load leaves you here", "")
	_check(
		_text_of("FooterNote") == "Couldn't start the match. Try again.",
		"and the screen says so",
		_text_of("FooterNote")
	)
	_check(
		_text_of("PlayButton") == "PLAY" and _focus_name() == "button 'PLAY'",
		"Play is a button again, with focus",
		"%s / %s" % [_text_of("PlayButton"), _focus_name()]
	)
	_check(GameSettings.next_match == null, "no match is left queued", "")
	var size_before: int = menu.selection.team_size
	await _pick("Teams and bots", JOY_BUTTON_DPAD_LEFT)
	_check(menu.selection.team_size != size_before, "the rows answer again", str(size_before))
	await _tap(_pad(JOY_BUTTON_DPAD_RIGHT))
	await _tap(_pad(JOY_BUTTON_B), false)
	await _wait_for_scene(MAIN_MENU)
	_check(_focus_name() == "button 'PLAY'", "B still leaves the Play screen", _focus_name())
	await _tap(_pad(JOY_BUTTON_A), false)
	await _wait_for_scene(PLAY_MENU)


## The mode line and the summary must say what the "When you're tagged" choice really does.
func _check_words_follow_the_way_back() -> void:
	await _press_until(JOY_BUTTON_DPAD_UP, "row '%s'" % TAGGED_ROW, 10)
	var mode_row: MenuRow = _row("Game mode")
	var row: MenuOptionRow = _row(TAGGED_ROW) as MenuOptionRow
	var hint: String = mode_row.hint()
	var picked: String = row.value_text()
	_check(picked == "Come back somewhere new", "a new player comes back somewhere new", picked)
	_check(
		hint.contains("come back somewhere new") and not hint.contains("base"),
		"with that the mode line says so, and nothing about your base",
		hint
	)
	var detail: String = _text_of("FooterDetail")
	_check(not detail.contains("base"), "and the summary adds nothing: the usual way", detail)
	_check(row.choice_count() == 2, "the row offers two ways back and no third", picked)
	await _check_words_follow_your_base(mode_row, row)


## One step right on the row is "Come back at your base". A second step right wraps to
## the first choice, so this screen is left as it was found.
func _check_words_follow_your_base(mode_row: MenuRow, row: MenuOptionRow) -> void:
	await _tap(_pad(JOY_BUTTON_DPAD_RIGHT))
	var picked: String = row.value_text()
	var hint: String = mode_row.hint()
	var detail: String = _text_of("FooterDetail")
	_check(picked == "Come back at your base", "one step right is your base", picked)
	_check(hint.contains("you come back at your base after 3 seconds"), "the mode line", hint)
	_check(detail.contains("Back at your base."), "the summary names the choice", detail)
	_check(
		detail.contains("First to 20 tags, or most after 5 minutes."),
		"the summary names the tags to win and the clock",
		detail
	)
	_check_layout("Play screen, come back at your base")
	_check_fits_panel("Play screen, come back at your base")
	await _tap(_pad(JOY_BUTTON_DPAD_RIGHT))
	picked = row.value_text()
	_check(picked == "Come back somewhere new", "a second step right wraps: only two", picked)


func _row(title: String) -> MenuRow:
	for node: Node in get_tree().current_scene.find_children("*", "PanelContainer", true, false):
		if node is MenuRow and (node as MenuRow).title() == title:
			return node as MenuRow
	return null


func _change_choices_and_play(chosen: PlaySelection) -> void:
	await _pick("Game mode", JOY_BUTTON_DPAD_RIGHT)
	_check(
		chosen.mode_key == &"elimination", "right on Game mode picks the next mode", chosen.mode_key
	)
	_check(chosen.team_size == 4, "a new mode starts at its own team size", str(chosen.team_size))
	await _pick("Teams and bots", JOY_BUTTON_DPAD_LEFT)
	await _pick("Bot difficulty", JOY_BUTTON_DPAD_RIGHT)
	_check(
		not _row("Bot difficulty").hint().to_lower().contains("friend"),
		"Hard does not tell a solo player to bring friends",
		_row("Bot difficulty").hint()
	)
	await _pick("Map", JOY_BUTTON_DPAD_RIGHT)
	await _pick("Paint colours", JOY_BUTTON_DPAD_RIGHT)
	_check_layout("Play screen, Elimination")
	await _press_until(JOY_BUTTON_DPAD_DOWN, "button 'PLAY'", 2)
	print("[menus] about to play: ", chosen.summary(), " / ", chosen.detail())
	await _tap(_pad(JOY_BUTTON_A), false)
	_check(
		_text_of("FooterNote") == "Loading Courtyard…",
		"pressing Play says which map is loading before the screen changes",
		_text_of("FooterNote")
	)
	_check_options(GameSettings.next_match)
	await _wait_for_scene(MATCH_SCENE)
	var game: Match = get_tree().current_scene as Match
	_check(
		(
			game != null
			and game.ctx != null
			and game.ctx.options.mode_key == &"elimination"
			and game.ctx.config.team_size == 3
		),
		"the match that loaded is running what was picked",
		""
	)
	_check_saved_prefs()


## Presses down until the row with this title has focus, then presses `button` on it.
func _pick(title: String, button: JoyButton) -> void:
	await _press_until(JOY_BUTTON_DPAD_DOWN, "row '%s'" % title, 10)
	await _tap(_pad(button))


func _check_options(options: MatchOptions) -> void:
	_check(options != null, "Play queued a match in GameSettings.next_match", "")
	if options == null:
		return
	_check(
		options.mode_key == &"elimination", "next_match.mode_key is elimination", options.mode_key
	)
	_check(options.team_size == 3, "next_match.team_size is 3", str(options.team_size))
	_check(
		options.bot_profile_key == &"hard",
		"next_match.bot_profile_key is hard",
		options.bot_profile_key
	)
	_check(options.map_key == &"courtyard", "next_match.map_key is courtyard", options.map_key)
	_check(not options.team_paint, "next_match.team_paint is off (Marker)", str(options.team_paint))
	_check(options.fill_bots, "next_match.fill_bots is on", str(options.fill_bots))
	_check(
		options.when_tagged == MatchOptions.WhenTagged.SOMEWHERE_NEW,
		"next_match.when_tagged is Come back somewhere new",
		str(options.when_tagged)
	)
	_check(
		options.return_scene == PLAY_MENU,
		"next_match.return_scene is the Play screen",
		options.return_scene
	)


func _check_saved_prefs() -> void:
	var fresh := PlaySelection.new(GameCatalog.load_default())
	PlayPrefs.load_into(fresh)
	_check(
		(
			fresh.mode_key == &"elimination"
			and fresh.team_size == 3
			and fresh.map_key == &"courtyard"
			and fresh.profile_key == &"hard"
			and not fresh.team_paint
		),
		"the choices were remembered in %s" % PlayPrefs.PATH,
		fresh.summary()
	)
