class_name WebRefresh
extends RefCounted
## "Refresh the game" in a browser: drops this game's own saved copy of itself and loads
## the page again. It leaves alone everything else the address keeps: the player's
## settings, and whatever other pages on the same site have stored.

## How Godot's web export names the caches its service worker fills: the first 16
## characters of the project's name, then this. Only caches named like that are this game's.
const CACHE_SUFFIX := "-sw-cache-"
const NAME_SETTING := "application/config/name"
const NAME_LENGTH := 16
const FALLBACK_NAME := "Godot Game"


## The start of every cache name that belongs to this game.
static func cache_prefix() -> String:
	var project: String = str(ProjectSettings.get_setting(NAME_SETTING, ""))
	if project.is_empty():
		project = FALLBACK_NAME
	return project.substr(0, NAME_LENGTH) + CACHE_SUFFIX


## Runs it: the game's own page does the work (tools/web_shell.html, "refresh"). Service
## workers are only unregistered if they serve this page, and caches only deleted if
## their name starts with cache_prefix(). Does nothing outside a browser.
static func run() -> void:
	if not OS.has_feature("web"):
		return
	var page: JavaScriptObject = JavaScriptBridge.get_interface(RoomLinks.PAGE)
	if page != null:
		page.call("refresh", cache_prefix())
		return
	# A page that is not the game's own can still be loaded again.
	var location: JavaScriptObject = JavaScriptBridge.get_interface("location")
	if location != null:
		location.call("reload")
