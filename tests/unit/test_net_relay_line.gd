extends GutTest
## RelayLine: words the server sent, made fit to show. One short line, nothing hidden in it.


func test_an_ordinary_line_comes_through_as_it_is() -> void:
	var flat: String = "Can't join that room. Check the code. It may be full or already playing."
	assert_eq(RelayLine.clean(flat), flat)
	var slow: String = "Too many join attempts. Wait a minute."
	assert_eq(RelayLine.clean(slow), slow)
	assert_eq(RelayLine.clean(""), "")


func test_a_long_line_is_cut_and_says_so() -> void:
	var cut: String = RelayLine.clean("Too many " + "x".repeat(3000))
	assert_eq(cut.length(), RelayLine.MAX_LENGTH)
	assert_string_ends_with(cut, "...")
	assert_string_starts_with(cut, "Too many xxx")
	var fits: String = "x".repeat(RelayLine.MAX_LENGTH)
	assert_eq(RelayLine.clean(fits), fits, "a line that just fits is left alone")


func test_it_is_always_one_line() -> void:
	assert_eq(RelayLine.clean("one\ntwo\r\n\tthree   four"), "one two three four")
	assert_eq(RelayLine.clean("\n\n  padded  \n"), "padded")
	assert_false(
		RelayLine.clean("a\u2028b\u2029c").contains("\u2028"), "no line breaks of any kind"
	)


func test_nothing_hidden_and_nothing_that_turns_the_text_round_gets_through() -> void:
	var hostile: String = "\u202egnp.exe\u200b\u2066x\ufeff\u00ad\u061c\u0085"
	assert_eq(RelayLine.clean(hostile), "gnp.exex")
	assert_eq(RelayLine.clean("bell\u0007and\u007fdelete"), "bell anddelete")
	assert_eq(
		RelayLine.clean("caf\u00e9 \u00f1and\u00fa"),
		"caf\u00e9 \u00f1and\u00fa",
		"letters with marks are letters"
	)


func test_a_pile_of_accent_marks_on_one_letter_is_cut_to_two() -> void:
	var pile: String = "Z" + "\u0301\u0302\u0303".repeat(5) + "oe"
	assert_eq(RelayLine.clean(pile), "Z\u0301\u0302oe")
	assert_eq(RelayLine.clean("cafe\u0301"), "cafe\u0301", "a real accent stays")


func test_formatting_codes_stay_the_letters_they_are() -> void:
	assert_eq(RelayLine.clean("[b]bold[/b]"), "[b]bold[/b]", "shown in a plain label, so harmless")
