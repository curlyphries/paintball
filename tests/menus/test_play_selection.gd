extends GutTest
## The Play screen's choices: defaults, staying valid, the words shown, and remembering them.

const PREFS_PATH := "user://test_play_prefs.cfg"

var _catalog: GameCatalog


func before_all() -> void:
	_catalog = GameCatalog.load_default()


func after_each() -> void:
	if FileAccess.file_exists(PREFS_PATH):
		DirAccess.remove_absolute(PREFS_PATH)


func test_first_launch_is_five_a_side_team_deathmatch_on_normal() -> void:
	var selection := PlaySelection.new(_catalog)
	assert_eq(selection.mode_key, &"tdm")
	assert_eq(selection.team_size, 5)
	assert_eq(selection.profile_key, &"normal")
	assert_eq(selection.map_key, selection.maps()[0].key, "the first map that suits the mode")
	assert_eq(selection.when_tagged, MatchOptions.WhenTagged.SOMEWHERE_NEW)
	assert_true(selection.team_paint)


func test_the_map_list_is_never_empty_for_any_mode() -> void:
	for config: ModeConfig in _catalog.modes:
		var selection := PlaySelection.new(_catalog)
		selection.set_mode(config.key)
		assert_gt(selection.maps().size(), 0, "%s should offer at least one map" % config.key)
		assert_ne(selection.map(), null, "%s should have a map picked" % config.key)


func test_a_mode_with_marked_maps_offers_only_those() -> void:
	var catalog := _small_catalog()
	var selection := PlaySelection.new(catalog)
	selection.set_mode(&"ffa")
	assert_eq(selection.maps().size(), 1, "only the map marked for ffa")
	assert_eq(selection.map_key, &"pit")
	selection.set_mode(&"tdm")
	assert_eq(selection.maps().size(), 2, "no map is marked for tdm, so every map is offered")


func test_changing_mode_takes_that_modes_team_size() -> void:
	var selection := PlaySelection.new(_catalog)
	selection.team_size = 2
	selection.set_mode(&"elimination")
	assert_eq(selection.team_size, _catalog.mode(&"elimination").team_size)


func test_team_size_is_capped_by_the_map() -> void:
	var catalog := _small_catalog()
	var selection := PlaySelection.new(catalog)
	selection.map_key = &"pit"
	selection.team_size = 5
	selection.make_valid()
	assert_eq(selection.team_sizes(), [1, 2, 3] as Array[int])
	assert_eq(selection.team_size, 3)


func test_unknown_saved_values_fall_back_to_something_real() -> void:
	var selection := PlaySelection.new(_catalog)
	selection.mode_key = &"gone_mode"
	selection.map_key = &"gone_map"
	selection.profile_key = &"gone_profile"
	selection.team_size = 99
	selection.make_valid()
	assert_eq(selection.mode_key, _catalog.modes[0].key)
	assert_eq(selection.profile_key, &"normal")
	assert_eq(selection.map_key, selection.maps()[0].key)
	assert_eq(selection.team_size, 5)


func test_where_you_come_back_is_only_asked_where_your_team_has_a_base_to_offer() -> void:
	var selection := PlaySelection.new(_catalog)
	for config: ModeConfig in _catalog.modes:
		selection.set_mode(config.key)
		assert_eq(selection.shows_when_tagged(), config.key == &"tdm", String(config.key))
	assert_eq(PlayWords.WHEN_TAGGED_TITLE, "When you're tagged")
	assert_eq(
		PlayWords.WHEN_TAGGED_LABELS,
		PackedStringArray(["Come back somewhere new", "Come back at your base"]),
		"two ways back, and no third"
	)
	assert_eq(PlayWords.WHEN_TAGGED_LABELS[MatchOptions.WhenTagged.SOMEWHERE_NEW].find("new"), 20)
	assert_string_contains(
		PlayWords.WHEN_TAGGED_LABELS[MatchOptions.WhenTagged.AT_BASE], "at your base"
	)
	for hint: String in PlayWords.WHEN_TAGGED_HINTS:
		assert_string_contains(hint, "vanish in a puff of paint", "either way you poof out")
	assert_eq(PlayWords.WHEN_TAGGED_LABELS.size(), MatchOptions.WhenTagged.size())
	assert_eq(PlayWords.WHEN_TAGGED_HINTS.size(), MatchOptions.WhenTagged.size())
	assert_eq(PlayWords.WHEN_TAGGED_SHORT.size(), MatchOptions.WhenTagged.size())


func test_summary_says_what_play_will_start() -> void:
	var selection := PlaySelection.new(_catalog)
	selection.map_key = &"courtyard"
	selection.make_valid()
	assert_eq(selection.summary(), "5v5 Team Deathmatch on Courtyard")
	selection.set_mode(&"ffa")
	selection.map_key = &"arena"
	assert_eq(selection.summary(), "8-player Free-for-All on Arena")


func test_detail_is_built_from_the_choices() -> void:
	var selection := PlaySelection.new(_catalog)
	assert_eq(
		selection.detail(),
		"Normal bots. First to 20 tags, or most after 5 minutes.",
		"the usual way of coming back adds nothing to a line that is already full"
	)
	selection.when_tagged = MatchOptions.WhenTagged.AT_BASE
	selection.profile_key = &"hard"
	assert_eq(
		selection.detail(),
		"Hard bots. First to 20 tags, or most after 5 minutes. Back at your base."
	)
	selection.set_mode(&"elimination")
	assert_eq(selection.detail(), "Hard bots. First to 3 rounds, 2 minutes a round.")
	selection.set_mode(&"ffa")
	assert_eq(
		selection.detail(),
		"Hard bots. Most tags after 5 minutes.",
		"a mode with no bases says nothing about yours"
	)


func test_the_mode_line_follows_the_when_tagged_choice() -> void:
	var tdm: ModeConfig = _catalog.mode(&"tdm")
	var fresh: String = PlayWords.mode_hint(tdm, MatchOptions.WhenTagged.SOMEWHERE_NEW)
	var home: String = PlayWords.mode_hint(tdm, MatchOptions.WhenTagged.AT_BASE)
	assert_string_contains(fresh, "you come back somewhere new after 3 seconds")
	assert_false(fresh.contains("base"), "somewhere new must not talk about your base")
	assert_string_contains(home, "you come back at your base after 3 seconds")
	assert_false(home.contains("somewhere new"), "and your base is not somewhere new")
	for line: String in [fresh, home]:
		assert_string_contains(
			line, "First team to 20 tags wins, or the most tags after 5 minutes."
		)


func test_the_mode_line_follows_the_mode_numbers() -> void:
	var config := ModeConfig.new()
	config.score_to_win = 7
	config.time_limit_seconds = 0
	assert_string_contains(
		PlayWords.mode_hint(config, MatchOptions.WhenTagged.AT_BASE), "First team to 7 tags wins."
	)
	config.kind = ModeConfig.Kind.FREE_FOR_ALL
	config.respawn_seconds = 1.0
	config.score_to_win = 0
	config.time_limit_seconds = 90
	assert_eq(
		PlayWords.mode_hint(config, MatchOptions.WhenTagged.AT_BASE),
		(
			"Everyone for themselves. Get tagged and you're back in after 1 second. "
			+ "Most tags after 90 seconds wins."
		),
		"with no base of your own the line promises none, whatever was picked"
	)


func test_no_screen_word_implies_dying_or_needs_friends() -> void:
	var lines: PackedStringArray = []
	for config: ModeConfig in _catalog.modes:
		lines.append(config.description)
		for choice: int in MatchOptions.WhenTagged.size():
			lines.append(PlayWords.mode_hint(config, choice as MatchOptions.WhenTagged))
	lines.append_array(PlayWords.WHEN_TAGGED_LABELS)
	lines.append_array(PlayWords.WHEN_TAGGED_HINTS)
	lines.append_array(PlayWords.WHEN_TAGGED_SHORT)
	# Nobody goes anywhere on their own legs after a tag: they are gone, then back.
	for line: String in lines:
		for banned: String in ["walk", "run", "jog", "steer", "hands up", "on foot"]:
			assert_false(line.to_lower().contains(banned), "'%s' says '%s'" % [line, banned])
	for profile: BotProfile in _catalog.bot_profiles:
		lines.append(PlayWords.difficulty_hint(profile))
	for line: String in lines:
		var lowered: String = line.to_lower()
		for banned: String in ["kill", "dead", "die", "eliminated", "weapon", "friend", "point"]:
			assert_false(lowered.contains(banned), "'%s' has the word '%s'" % [line, banned])


func test_size_words_count_the_bots_correctly() -> void:
	var selection := PlaySelection.new(_catalog)
	assert_eq(selection.size_text(3), "3v3")
	assert_eq(selection.size_hint(3), "You and 2 bot teammates against 3 bots.")
	assert_eq(selection.size_hint(2), "You and 1 bot teammate against 2 bots.")
	assert_eq(selection.size_hint(1), "Just you against one bot.")
	selection.set_mode(&"ffa")
	assert_eq(selection.size_text(3), "6 players")
	assert_eq(selection.size_choice(3), "6 players · 5 bots", "the row says how many bots")
	assert_eq(selection.size_hint(1), "You against 1 bot. Everyone for themselves.")


func test_options_carry_every_choice() -> void:
	var selection := PlaySelection.new(_catalog)
	selection.set_mode(&"elimination")
	selection.team_size = 2
	selection.profile_key = &"hard"
	selection.map_key = &"arena"
	selection.when_tagged = MatchOptions.WhenTagged.AT_BASE
	selection.team_paint = false
	selection.marker_key = &"smg"
	var options: MatchOptions = selection.to_options("res://somewhere.tscn")
	assert_eq(options.mode_key, &"elimination")
	assert_eq(options.team_size, 2)
	assert_eq(options.bot_profile_key, &"hard")
	assert_eq(options.map_key, &"arena")
	assert_eq(options.when_tagged, MatchOptions.WhenTagged.AT_BASE)
	assert_false(options.team_paint)
	assert_eq(options.marker_key, &"smg")
	assert_true(options.fill_bots)
	assert_false(options.bots_only)
	assert_eq(options.return_scene, "res://somewhere.tscn")


func test_choices_round_trip_through_the_prefs_file() -> void:
	var saved := PlaySelection.new(_catalog)
	saved.set_mode(&"ffa")
	saved.team_size = 3
	saved.profile_key = &"easy"
	saved.map_key = &"arena"
	saved.when_tagged = MatchOptions.WhenTagged.AT_BASE
	saved.team_paint = false
	PlayPrefs.save(saved, PREFS_PATH)
	var loaded := PlaySelection.new(_catalog)
	PlayPrefs.load_into(loaded, PREFS_PATH)
	assert_eq(loaded.mode_key, &"ffa")
	assert_eq(loaded.team_size, 3)
	assert_eq(loaded.profile_key, &"easy")
	assert_eq(loaded.map_key, &"arena")
	assert_eq(loaded.when_tagged, MatchOptions.WhenTagged.AT_BASE)
	assert_false(loaded.team_paint)
	var file := ConfigFile.new()
	file.load(PREFS_PATH)
	assert_eq(file.get_value(PlayPrefs.SECTION, PlayPrefs.COMES_BACK_KEY), "base", "by name")
	saved.when_tagged = MatchOptions.WhenTagged.SOMEWHERE_NEW
	PlayPrefs.save(saved, PREFS_PATH)
	PlayPrefs.load_into(loaded, PREFS_PATH)
	assert_eq(loaded.when_tagged, MatchOptions.WhenTagged.SOMEWHERE_NEW, "and back again")


func test_a_name_this_build_does_not_know_loads_as_somewhere_new() -> void:
	for odd: Variant in ["on_foot", "", 7, [1], "BASE"]:
		var file := ConfigFile.new()
		file.set_value(PlayPrefs.SECTION, PlayPrefs.COMES_BACK_KEY, odd)
		file.save(PREFS_PATH)
		var selection := PlaySelection.new(_catalog)
		PlayPrefs.load_into(selection, PREFS_PATH)
		assert_eq(selection.when_tagged, MatchOptions.WhenTagged.SOMEWHERE_NEW, str(odd))


func test_a_missing_prefs_file_leaves_the_defaults() -> void:
	var selection := PlaySelection.new(_catalog)
	PlayPrefs.load_into(selection, PREFS_PATH)
	assert_eq(selection.summary(), PlaySelection.new(_catalog).summary())


func test_a_damaged_prefs_file_cannot_pick_something_that_does_not_exist() -> void:
	var file := ConfigFile.new()
	file.set_value(PlayPrefs.SECTION, "mode", "nonsense")
	file.set_value(PlayPrefs.SECTION, "team_size", -4)
	file.set_value(PlayPrefs.SECTION, PlayPrefs.COMES_BACK_KEY, 77)
	file.save(PREFS_PATH)
	var selection := PlaySelection.new(_catalog)
	PlayPrefs.load_into(selection, PREFS_PATH)
	assert_eq(selection.mode_key, _catalog.modes[0].key)
	assert_between(selection.team_size, 1, 5)
	assert_eq(selection.when_tagged, MatchOptions.WhenTagged.SOMEWHERE_NEW, "the usual way")


func test_every_difficulty_and_mode_has_an_explanation() -> void:
	for profile: BotProfile in _catalog.bot_profiles:
		assert_ne(PlayWords.difficulty_hint(profile), "", String(profile.key))
	var unknown := BotProfile.new()
	unknown.key = &"brutal"
	assert_string_contains(PlayWords.difficulty_hint(unknown), "% of their shots")
	for config: ModeConfig in _catalog.modes:
		assert_ne(
			PlayWords.mode_hint(config, MatchOptions.WhenTagged.SOMEWHERE_NEW),
			"",
			String(config.key)
		)


func test_option_row_wraps_and_reports_the_new_choice() -> void:
	var row: MenuOptionRow = autofree(MenuOptionRow.new())
	row.set_choices(["One", "Two", "Three"], ["first", "second", "third"], 2)
	watch_signals(row)
	row.step(1)
	assert_eq(row.selected, 0, "right from the last choice wraps to the first")
	assert_eq(row.value_text(), "One")
	assert_eq(row.hint(), "first", "the explanation follows the choice")
	assert_signal_emitted_with_parameters(row, "selection_changed", [0])
	row.step(-1)
	assert_eq(row.selected, 2)


func test_a_long_choice_in_a_row_that_wraps_breaks_into_two_even_lines() -> void:
	assert_eq(MenuOptionRow.evenly_split("Come back at your base"), "Come back at\nyour base")
	assert_eq(MenuOptionRow.evenly_split("Come back somewhere new"), "Come back\nsomewhere new")
	assert_eq(MenuOptionRow.evenly_split("Trailblazer"), "Trailblazer", "one word stays whole")
	var row: MenuOptionRow = add_child_autofree(MenuOptionRow.new())
	row.wrap_long_choices()
	var long: String = "Come back somewhere new and stay a good long while"
	row.set_choices([long, "Team"], [], 0)
	assert_eq(row.value_text(), long, "what was picked is still said on one line")
	assert_eq(row.shown_text().count("\n"), 1, "what is drawn is on two")
	assert_eq(row.shown_text().replace("\n", " "), long, "with no word lost")
	row.step(1)
	assert_eq(row.shown_text(), "Team", "a short choice is left alone")
	var plain: MenuOptionRow = add_child_autofree(MenuOptionRow.new())
	plain.set_choices([long], [], 0)
	assert_eq(plain.shown_text(), long, "a row that was not asked to wrap never breaks a choice")


func test_option_row_with_one_choice_stays_put() -> void:
	var row: MenuOptionRow = autofree(MenuOptionRow.new())
	row.set_choices(["Only"], ["the one"], 0)
	watch_signals(row)
	row.step(1)
	assert_eq(row.selected, 0)
	assert_signal_not_emitted(row, "selection_changed")


func test_menu_pad_adds_accept_and_back_once() -> void:
	MenuPad.ensure_actions()
	MenuPad.ensure_actions()
	assert_eq(_pad_buttons(&"ui_accept"), [JOY_BUTTON_A] as Array[int])
	assert_eq(_pad_buttons(&"ui_cancel"), [JOY_BUTTON_B] as Array[int])


func _pad_buttons(action: StringName) -> Array[int]:
	var buttons: Array[int] = []
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventJoypadButton:
			buttons.append((event as InputEventJoypadButton).button_index)
	return buttons


## Two modes and two maps, one of them small and marked for free-for-all only.
func _small_catalog() -> GameCatalog:
	var catalog := GameCatalog.new()
	catalog.modes = [_catalog.mode(&"tdm"), _catalog.mode(&"ffa")]
	catalog.bot_profiles = _catalog.bot_profiles
	var yard := MapInfo.new()
	yard.key = &"yard"
	yard.display_name = "Yard"
	var pit := MapInfo.new()
	pit.key = &"pit"
	pit.display_name = "Pit"
	pit.supported_modes = [&"ffa"]
	pit.max_team_size = 3
	catalog.maps = [yard, pit]
	return catalog
