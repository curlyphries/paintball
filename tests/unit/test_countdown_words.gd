extends GutTest
## The card at the start of a match says what wins it. The number comes from the match
## as it will be played, because a host can pick a score, a length or a number of rounds
## of their own. A number written into a mode's description would then be wrong.

var _catalog: GameCatalog


func before_all() -> void:
	_catalog = GameCatalog.load_default()


func test_no_mode_description_holds_a_number() -> void:
	var digits: RegEx = RegEx.create_from_string("[0-9]")
	for config: ModeConfig in _catalog.modes:
		assert_null(digits.search(config.description), "%s: %s" % [config.key, config.description])


func test_the_card_states_each_modes_own_goal_when_nothing_was_picked() -> void:
	var said: Dictionary[StringName, String] = {
		&"tdm": "First to 20 tags.",
		&"elimination": "First to 3 rounds.",
		&"ffa": "Most tags when time runs out.",
	}
	for key: StringName in said:
		var config: ModeConfig = _catalog.mode(key)
		var words: String = HudCountdown.intro_words(config)
		assert_string_starts_with(words, config.description, String(key))
		assert_string_ends_with(words, " " + said[key], String(key))


## The card must not say "First to 3 rounds." right beside a score bar that says
## "First to 2 rounds".
func test_the_card_states_the_number_the_host_picked() -> void:
	var picks: Array[Array] = [
		[&"tdm", 50, 300, "First to 50 tags."],
		[&"elimination", 2, 60, "First to 2 rounds."],
		[&"ffa", 25, 300, "First to 25 tags."],
	]
	for pick: Array in picks:
		var options := MatchOptions.new()
		options.mode_key = pick[0]
		options.score_to_win = pick[1]
		options.time_limit_seconds = pick[2]
		var config: ModeConfig = _catalog.mode(options.mode_key).duplicate() as ModeConfig
		Match._take_win_numbers(config, options)
		var words: String = HudCountdown.intro_words(config)
		assert_string_ends_with(words, " " + (pick[3] as String), String(pick[0]))
		# And it is the very sentence the score bar shows beside it.
		assert_string_contains(words, HudScoreWords.goal(config))
		var own: ModeConfig = _catalog.mode(options.mode_key)
		var usual: String = HudScoreWords.goal(own)
		assert_false(words.contains(usual), "%s: the usual number is not stated too" % pick[0])


func test_a_match_with_no_score_and_no_clock_just_says_what_the_mode_is_about() -> void:
	var config: ModeConfig = _catalog.mode(&"ffa").duplicate() as ModeConfig
	config.score_to_win = 0
	config.time_limit_seconds = 0
	assert_eq(HudCountdown.intro_words(config), config.description)
