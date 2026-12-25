class_name TabGuardWords
extends RefCounted
## The sentences a browser player reads about Ctrl + W: the fullscreen question, the
## notice, and the one-line messages while a match is on.

const ASK_TITLE := "Play in fullscreen?"
const YES := "Yes, fullscreen"
const NO := "No thanks"
const NOTICE_TITLE := "Ctrl + W closes this tab"
const GOT_IT := "Got it"
const LOCKED := "Fullscreen: Ctrl + W can't close the tab now. Hold Esc to leave fullscreen."
const UNLOCKED := "Fullscreen is off. Ctrl + W can close the tab again: the browser asks first."
const WAITING := "Click or press a key to go fullscreen."
const ASK_FOOTER := "Change this any time in Settings, on the Graphics tab."
const SETTINGS_FOOTER := "Crouch can go on another key in Settings, on the Controls tab."


## The fullscreen question. `on_ctrl` names what the player has on Ctrl, such as "Crouch".
static func ask_body(on_ctrl: String) -> String:
	return (
		(
			"%s is on Ctrl, and in a browser Ctrl + W closes the tab. In fullscreen this"
			+ " browser lets the game keep those keys, so the tab stays open while you play."
			+ "\n\nTo leave fullscreen, hold Esc for a moment."
		)
		% on_ctrl
	)


## The notice. `spare` is another key that does the same job and closes nothing, such as
## "C". Empty when there is none.
static func notice_body(on_ctrl: String, spare: String) -> String:
	var text: String = (
		(
			"%s is on Ctrl, and in this browser Ctrl + W closes the tab. The game can't stop"
			+ " that key. It asks the browser to check with you first: if a box asks whether"
			+ " to leave the page in the middle of a match, pick Cancel or Stay."
		)
		% on_ctrl
	)
	if spare != "":
		text += "\n\n%s crouches too, and closes nothing." % spare
	return text


## What the two buttons are on the device in hand: "Enter chooses. Esc says no thanks."
static func ask_keys(accept: String, cancel: String) -> String:
	return "Left and right pick. %s chooses. %s says no thanks." % [accept, cancel]


static func notice_keys(accept: String, cancel: String) -> String:
	return "%s or %s closes this. It won't come up again." % [accept, cancel]
