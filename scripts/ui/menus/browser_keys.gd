class_name BrowserKeys
extends RefCounted
## What the game asks its own page about the browser's shortcut keys: it says when a match
## is on, asks for fullscreen and reads back what is true. Does nothing outside a browser.
##
## The page does the work (tools/web_shell.html). While a match is on it has the browser
## ask before the tab closes. In fullscreen, in a browser that can, it holds Ctrl+W and
## the other shortcuts for the game. Tests hand the HUD a stand-in built on this class.

## The page's words for what is true (its `keys()` call).
const MATCH := "match"
const CAN_LOCK := "canlock"
const FULLSCREEN := "full"
const LOCKED := "locked"
const WAITING := "waiting"


## True in a browser, on the game's own page.
func available() -> bool:
	return _page() != null


## For every text box with the engine's own right-click menu. In a browser its Paste puts in
## what was copied the time before, and has the browser ask about the clipboard. So the menu
## stays away there. Ctrl+V pastes right.
static func fit_box(box: LineEdit, in_browser: bool = OS.has_feature("web")) -> void:
	box.context_menu_enabled = not in_browser


## Tells the page a match has started (true), or is over or was left (false).
func set_match(on: bool) -> void:
	var page: JavaScriptObject = _page()
	if page != null:
		page.call("match", on)


## Asks the page to go fullscreen: at once if the browser allows it, else on the next press.
func ask_fullscreen() -> void:
	var page: JavaScriptObject = _page()
	if page != null:
		page.call("fullscreen")


## What is true right now, in the page's words. Empty outside a browser.
func words() -> PackedStringArray:
	var page: JavaScriptObject = _page()
	if page == null:
		return PackedStringArray()
	var said: Variant = page.call("keys")
	return str(said).split(" ", false) if said is String else PackedStringArray()


## True if this browser can hand its shortcut keys to the game in fullscreen.
func can_lock() -> bool:
	return words().has(CAN_LOCK)


func _page() -> JavaScriptObject:
	if not OS.has_feature("web"):
		return null
	return JavaScriptBridge.get_interface(RoomLinks.PAGE)
