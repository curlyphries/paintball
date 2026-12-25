extends GutTest
## Playing in a browser with crouch on Ctrl: the page is told while a match is on, the
## fullscreen question is asked once, the Ctrl + W notice is shown once, and a desktop game
## sees none of it. A stand-in plays the browser's page.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const PATH := "user://test_tab_guard_browser.cfg"
const GRAPHICS_PATH := "user://test_tab_guard_graphics.cfg"
const NERD_PATH := "user://test_tab_guard_nerd.cfg"
const ASK := BrowserPrefs.Fullscreen.ASK
const ALWAYS := BrowserPrefs.Fullscreen.ALWAYS
const NEVER := BrowserPrefs.Fullscreen.NEVER

var _field: RefCounted
var _hud: Control
var _toasts: Array[String] = []


## The browser's page, as far as the game can tell.
class FakePage:
	extends BrowserKeys
	var there: bool = true
	var lock: bool = true
	var said: Array[String] = []
	var match_on: bool = false
	var fullscreen_asked: int = 0
	var now: PackedStringArray = PackedStringArray()

	func available() -> bool:
		return there

	func set_match(on: bool) -> void:
		match_on = on
		said.append("match %s" % on)

	func ask_fullscreen() -> void:
		fullscreen_asked += 1

	func words() -> PackedStringArray:
		var all: PackedStringArray = now.duplicate()
		if lock and there:
			all.append(BrowserKeys.CAN_LOCK)
		return all


func before_each() -> void:
	_forget()
	InputMap.load_from_project_settings()
	MenuPad.ensure_actions()
	GameSettings.last_input_device = InputGlyphs.Device.KEYBOARD_MOUSE
	GameSettings.last_pad_device = -1
	_field = FieldKit.new(self)
	# A match that is not paused for the card: pausing the tree would stop the test runner.
	_field.ctx.options.networked = true
	_hud = add_child_autofree(Control.new())
	_toasts.clear()
	_field.ctx.events.toast.connect(func(text: String) -> void: _toasts.append(text))


func after_each() -> void:
	get_tree().paused = false
	_field.close()
	_forget()
	InputMap.load_from_project_settings()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _forget() -> void:
	for path: String in [PATH, GRAPHICS_PATH, NERD_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## A match's HUD starting up with this page behind it. Returns the card.
func _start(page: FakePage) -> HudTabGuardCard:
	var gate := HudModalGate.new(_field.ctx)
	HudTabGuard.install(_hud, _field.ctx, gate, page, PATH)
	var card: HudTabGuardCard = _hud.get_child(_hud.get_child_count() - 1) as HudTabGuardCard
	card.begin()
	return card


func _text(card: HudTabGuardCard) -> String:
	var lines: PackedStringArray = []
	for label: Node in card.find_children("*", "Label", true, false):
		if (label as Label).is_visible_in_tree():
			lines.append((label as Label).text)
	return " | ".join(lines)


func _press(card: HudTabGuardCard, button: String) -> void:
	(card.find_child(button, true, false) as Button).pressed.emit()


func test_nothing_is_saved_until_the_player_answers() -> void:
	assert_eq(BrowserPrefs.fullscreen(PATH), ASK)
	assert_false(BrowserPrefs.notice_read(PATH))
	assert_false(FileAccess.file_exists(PATH), "reading never writes")
	assert_eq(BrowserPrefs.save_fullscreen(NEVER, PATH), OK)
	assert_eq(BrowserPrefs.mark_notice_read(PATH), OK)
	assert_eq(BrowserPrefs.fullscreen(PATH), NEVER, "one answer does not wipe the other")
	assert_true(BrowserPrefs.notice_read(PATH))
	BrowserPrefs.save_fullscreen(ALWAYS, PATH)
	assert_true(BrowserPrefs.notice_read(PATH))
	var file := ConfigFile.new()
	file.set_value(BrowserPrefs.SECTION, BrowserPrefs.FULLSCREEN_KEY, "sideways")
	file.set_value(BrowserPrefs.SECTION, BrowserPrefs.NOTICE_KEY, "yes")
	file.save(PATH)
	assert_eq(BrowserPrefs.fullscreen(PATH), ASK, "a hand-edited file cannot invent a choice")
	assert_false(BrowserPrefs.notice_read(PATH))


func test_the_plan_for_every_kind_of_player() -> void:
	var none := TabGuardPlan.Card.NONE
	var notice := TabGuardPlan.Card.NOTICE
	# in a browser, can lock, choice, notice read, Ctrl in hand
	assert_eq(TabGuardPlan.card(false, false, ASK, false, true), none, "a desktop game")
	assert_eq(TabGuardPlan.card(true, true, ASK, false, true), TabGuardPlan.Card.ASK)
	assert_eq(TabGuardPlan.card(true, true, ALWAYS, false, true), none, "fullscreen holds the keys")
	assert_eq(TabGuardPlan.card(true, true, NEVER, false, true), notice, "fullscreen was declined")
	assert_eq(TabGuardPlan.card(true, true, NEVER, true, true), none, "and the notice was read")
	assert_eq(TabGuardPlan.card(true, false, ASK, false, true), notice, "no Keyboard Lock here")
	assert_eq(
		TabGuardPlan.card(true, false, ALWAYS, false, true),
		notice,
		"fullscreen alone holds nothing"
	)
	assert_eq(TabGuardPlan.card(true, false, ASK, true, true), none, "shown once")
	assert_eq(
		TabGuardPlan.card(true, true, ASK, false, false), none, "nothing of theirs is on Ctrl"
	)
	assert_true(TabGuardPlan.goes_fullscreen(true, ALWAYS))
	assert_false(
		TabGuardPlan.goes_fullscreen(true, ASK) or TabGuardPlan.goes_fullscreen(true, NEVER)
	)
	assert_false(TabGuardPlan.goes_fullscreen(false, ALWAYS), "never on a desktop")
	assert_eq(TabGuardPlan.card_after_answer(true, false), none)
	assert_eq(TabGuardPlan.card_after_answer(false, false), notice)
	assert_eq(TabGuardPlan.card_after_answer(false, true), none)
	assert_eq(TabGuardPlan.on_ctrl(), [&"crouch"] as Array[StringName])


func test_a_desktop_game_shows_nothing_and_asks_for_nothing() -> void:
	var page := FakePage.new()
	page.there = false
	var card: HudTabGuardCard = _start(page)
	assert_false(card.visible)
	assert_eq(page.fullscreen_asked, 0)
	assert_false(_field.ctx.is_input_blocked())
	assert_false(FileAccess.file_exists(PATH), "and writes nothing down")


func test_the_page_hears_when_a_match_starts_ends_and_is_left() -> void:
	var page := FakePage.new()
	_start(page)
	assert_true(page.match_on, "a match is on: the browser asks before the tab closes")
	_field.ctx.events.match_over.emit(0)
	assert_false(page.match_on, "the result screen is a menu")
	assert_eq(page.said, ["match true", "match false"] as Array[String])
	var second := FakePage.new()
	var hud: Control = Control.new()
	add_child(hud)
	HudTabGuard.install(hud, _field.ctx, HudModalGate.new(_field.ctx), second, PATH)
	assert_true(second.match_on)
	hud.free()
	assert_false(second.match_on, "leaving the match takes the guard off")


func test_chrome_asks_about_fullscreen_once_and_yes_means_always() -> void:
	var page := FakePage.new()
	var card: HudTabGuardCard = _start(page)
	assert_eq(card.showing(), TabGuardPlan.Card.ASK)
	assert_true(_field.ctx.is_input_blocked(), "play waits for the answer")
	var text: String = _text(card)
	assert_string_contains(text, "Play in fullscreen?")
	assert_string_contains(text, "Crouch is on Ctrl")
	assert_string_contains(text, "Ctrl + W closes the tab")
	assert_string_contains(text, "hold Esc")
	assert_string_contains(text, "Enter chooses. Esc says no thanks.")
	assert_string_contains(text, "Settings, on the Graphics tab")
	assert_eq(get_viewport().gui_get_focus_owner(), card.find_child("Yes", true, false))
	assert_eq(page.fullscreen_asked, 0, "nothing happens before the answer")
	_press(card, "Yes")
	assert_eq(page.fullscreen_asked, 1, "asked for inside the press")
	assert_eq(BrowserPrefs.fullscreen(PATH), ALWAYS)
	assert_false(card.visible)
	assert_false(_field.ctx.is_input_blocked(), "and play is handed back")
	assert_false(BrowserPrefs.notice_read(PATH), "the notice was never needed")
	# The next match: no question, straight to fullscreen.
	var next := FakePage.new()
	var again: HudTabGuardCard = _start(next)
	assert_false(again.visible)
	assert_eq(next.fullscreen_asked, 1)


func test_no_thanks_leads_to_the_notice_and_neither_comes_back() -> void:
	var page := FakePage.new()
	var card: HudTabGuardCard = _start(page)
	_press(card, "No")
	assert_eq(BrowserPrefs.fullscreen(PATH), NEVER)
	assert_eq(page.fullscreen_asked, 0)
	assert_eq(card.showing(), TabGuardPlan.Card.NOTICE)
	var text: String = _text(card)
	assert_string_contains(text, "Ctrl + W closes this tab")
	assert_string_contains(text, "The game can't stop that key")
	assert_string_contains(text, "pick Cancel or Stay")
	assert_string_contains(text, "C crouches too, and closes nothing.")
	assert_string_contains(text, "Enter or Esc closes this. It won't come up again.")
	assert_false((card.find_child("No", true, false) as Button).visible, "one button, one press")
	assert_eq((card.find_child("Yes", true, false) as Button).text, "Got it")
	_press(card, "Yes")
	assert_false(card.visible)
	assert_true(BrowserPrefs.notice_read(PATH))
	assert_false(_field.ctx.is_input_blocked())
	var again: HudTabGuardCard = _start(FakePage.new())
	assert_false(again.visible, "the next match starts with nothing in the way")


func test_a_browser_without_keyboard_lock_gets_the_notice_once() -> void:
	var page := FakePage.new()
	page.lock = false
	var card: HudTabGuardCard = _start(page)
	assert_eq(
		card.showing(), TabGuardPlan.Card.NOTICE, "no fullscreen question: it would hold nothing"
	)
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	card._unhandled_input(cancel)
	assert_false(card.visible, "Esc, or B on a controller, closes it too")
	assert_true(BrowserPrefs.notice_read(PATH))
	assert_eq(BrowserPrefs.fullscreen(PATH), ASK, "the notice answers no question")
	assert_false(_start(page).visible)


func test_the_notice_follows_the_players_own_keys() -> void:
	InputRemap.set_binding(&"crouch_alt", false, null)
	var page := FakePage.new()
	page.lock = false
	var card: HudTabGuardCard = _start(page)
	assert_false(_text(card).contains("crouches too"), "there is no second key to offer")
	assert_string_contains(_text(card), "Crouch can go on another key in Settings")
	_press(card, "Yes")
	# Crouch moved off Ctrl altogether: nothing to warn about, and nothing is marked read.
	_forget()
	var other := InputEventKey.new()
	other.physical_keycode = KEY_X
	InputRemap.set_binding(&"crouch", false, InputRemap.normalised(other))
	assert_false(_start(page).visible)
	assert_false(BrowserPrefs.notice_read(PATH))


func test_a_controller_player_is_not_asked_about_a_keyboard() -> void:
	GameSettings.last_input_device = InputGlyphs.Device.GAMEPAD
	GameSettings.last_pad_device = 0
	var card: HudTabGuardCard = _start(FakePage.new())
	assert_false(card.visible)
	assert_false(FileAccess.file_exists(PATH), "so a keyboard match later still gets the question")


func test_solo_play_waits_while_the_card_is_up() -> void:
	_field.ctx.options.networked = false
	var card: HudTabGuardCard = _start(FakePage.new())
	assert_true(get_tree().paused, "the countdown does not run under the question")
	_press(card, "No")
	assert_true(get_tree().paused, "still waiting on the notice")
	_press(card, "Yes")
	assert_false(get_tree().paused)


## As always, whatever else is up when a match starts.
func test_it_comes_up_at_once_and_enter_answers_it() -> void:
	_field.ctx.block_input(&"pause", true)
	var page := FakePage.new()
	HudTabGuard.install(_hud, _field.ctx, HudModalGate.new(_field.ctx), page, PATH)
	await wait_process_frames(2)
	var card: HudTabGuardCard = _hud.get_node("TabGuardCard") as HudTabGuardCard
	assert_eq(card.showing(), TabGuardPlan.Card.ASK)
	for is_down: bool in [true, false]:
		var enter := InputEventKey.new()
		enter.keycode = KEY_ENTER
		enter.physical_keycode = KEY_ENTER
		enter.pressed = is_down
		Input.parse_input_event(enter)
	Input.flush_buffered_events()
	assert_eq([BrowserPrefs.fullscreen(PATH), page.fullscreen_asked], [ALWAYS, 1])
	assert_false(card.visible)


func test_a_line_on_screen_says_when_the_keys_change_hands() -> void:
	var page := FakePage.new()
	BrowserPrefs.save_fullscreen(ALWAYS, PATH)
	_start(page)
	var guard: HudTabGuard = _hud.find_child("TabGuard", true, false) as HudTabGuard
	page.now = [BrowserKeys.WAITING]
	guard._process(HudTabGuard.CHECK_SECONDS)
	assert_eq(_toasts, [TabGuardWords.WAITING] as Array[String])
	page.now = [BrowserKeys.FULLSCREEN, BrowserKeys.LOCKED]
	guard._process(HudTabGuard.CHECK_SECONDS)
	assert_eq(_toasts.back(), TabGuardWords.LOCKED)
	guard._process(HudTabGuard.CHECK_SECONDS)
	assert_eq(_toasts.size(), 2, "said once, not every half second")
	page.now = PackedStringArray()
	guard._process(HudTabGuard.CHECK_SECONDS)
	assert_eq(_toasts.back(), TabGuardWords.UNLOCKED, "the player left fullscreen")
	assert_string_contains(TabGuardWords.UNLOCKED, "the browser asks first")
	_field.ctx.events.match_over.emit(0)
	page.now = [BrowserKeys.LOCKED]
	guard._process(HudTabGuard.CHECK_SECONDS)
	assert_eq(_toasts.size(), 3, "nothing more once the match is over")


func _graphics_page(in_browser: bool) -> SettingsGraphicsPage:
	var page := SettingsGraphicsPage.new(in_browser)
	page.prefs_path = GRAPHICS_PATH
	page.nerd_prefs_path = NERD_PATH
	page.browser_prefs_path = PATH
	add_child_autofree(page)
	page.refresh()
	return page


func test_settings_holds_the_fullscreen_choice_in_a_browser_only() -> void:
	var desktop: SettingsGraphicsPage = _graphics_page(false)
	assert_null(desktop.find_child("FullscreenRow", true, false), "a desktop game has no such row")
	desktop.save_now()
	assert_false(FileAccess.file_exists(PATH))
	BrowserPrefs.save_fullscreen(NEVER, PATH)
	var page: SettingsGraphicsPage = _graphics_page(true)
	var row: MenuOptionRow = page.find_child("FullscreenRow", true, false) as MenuOptionRow
	assert_eq(row.title(), "Fullscreen when a match starts")
	assert_eq(row.value_text(), "Never", "it opens on what was answered")
	assert_true(page.stops.has(row), "and it can be reached with the d-pad")
	row.step(1)
	assert_eq(row.value_text(), "Ask")
	row.step(1)
	assert_eq(row.value_text(), "Always")
	page.save_now()
	assert_eq(BrowserPrefs.fullscreen(PATH), ALWAYS)


func test_the_pause_menu_says_when_the_mouse_needs_a_click() -> void:
	var page := FakePage.new()
	var keys := InputGlyphs.Device.KEYBOARD_MOUSE
	assert_true(HudPauseCard.needs_click(keys, page), "in a window Esc frees the mouse")
	page.now = [BrowserKeys.FULLSCREEN]
	assert_true(HudPauseCard.needs_click(keys, page), "a browser that keeps its own keys")
	page.now = [BrowserKeys.FULLSCREEN, BrowserKeys.LOCKED]
	assert_false(HudPauseCard.needs_click(keys, page), "Esc comes to the game alone")
	page.now = []
	assert_false(HudPauseCard.needs_click(InputGlyphs.Device.GAMEPAD, page), "no mouse in play")
	page.there = false
	assert_false(HudPauseCard.needs_click(keys, page), "a desktop game takes it back itself")
	var card: HudPauseCard = add_child_autofree(HudPauseCard.new())
	card.show_hint("Esc")
	assert_string_contains(_shown(card), "Esc also takes you back to the match")
	var wide: float = card.get_combined_minimum_size().x
	card.show_hint("Esc", true)
	assert_string_contains(_shown(card), "Then click once to aim.")
	assert_eq(card.get_combined_minimum_size().x, wide, "the longer line fits the card")


func _shown(card: Control) -> String:
	var lines: PackedStringArray = []
	for label: Node in card.find_children("*", "Label", true, false):
		if (label as Label).visible:
			lines.append((label as Label).text)
	return " | ".join(lines)
