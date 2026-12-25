class_name TabGuardPlan
extends RefCounted
## Decides what a browser player meets when a match starts: the fullscreen question, the
## notice that Ctrl + W closes the tab, or nothing at all.

enum Card { NONE, ASK, NOTICE }


## True if the match goes fullscreen without asking: the player said "always".
static func goes_fullscreen(in_browser: bool, choice: BrowserPrefs.Fullscreen) -> bool:
	return in_browser and choice == BrowserPrefs.Fullscreen.ALWAYS


## The card to open when the match starts.
## `can_lock`: this browser hands its shortcut keys to the game in fullscreen.
## `ctrl_in_hand`: the player is on a keyboard, and one of their keys is Ctrl.
static func card(
	in_browser: bool,
	can_lock: bool,
	choice: BrowserPrefs.Fullscreen,
	notice_read: bool,
	ctrl_in_hand: bool
) -> Card:
	# On a desktop nothing closes, and without Ctrl in play there is nothing to warn about.
	if not in_browser or not ctrl_in_hand:
		return Card.NONE
	if can_lock and choice == BrowserPrefs.Fullscreen.ASK:
		return Card.ASK
	# Fullscreen with the keys held: Ctrl + W goes to the game, so there is nothing to say.
	if can_lock and choice == BrowserPrefs.Fullscreen.ALWAYS:
		return Card.NONE
	return Card.NONE if notice_read else Card.NOTICE


## The card that follows the player's answer to the fullscreen question.
static func card_after_answer(wants_fullscreen: bool, notice_read: bool) -> Card:
	return Card.NONE if wants_fullscreen or notice_read else Card.NOTICE


## The actions that are on Ctrl right now, in the Controls page's order. Empty when the
## player has moved everything off it.
static func on_ctrl() -> Array[StringName]:
	var ctrl := InputEventKey.new()
	ctrl.physical_keycode = KEY_CTRL
	return InputRemap.holders(ctrl, &"")
