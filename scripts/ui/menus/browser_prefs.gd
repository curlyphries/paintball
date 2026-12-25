class_name BrowserPrefs
extends RefCounted
## Saves and reads what the game remembers about playing in a browser, in
## user://browser.cfg: whether a match starts in fullscreen, and whether the notice about
## Ctrl+W has been read. A browser keeps user:// for each site, so "saved" means "on this
## browser, for this server".
##
## Who calls what:
## - The match's HUD reads both when a match starts, and writes the answer the player gives.
## - The Graphics tab shows the fullscreen choice and saves a change.

enum Fullscreen { ASK, ALWAYS, NEVER }

const PATH := "user://browser.cfg"
const SECTION := "browser"
const FULLSCREEN_KEY := "fullscreen"
const NOTICE_KEY := "ctrl_w_notice_read"
## The words saved in the file, in the order of Fullscreen.
const FULLSCREEN_WORDS: PackedStringArray = ["ask", "always", "never"]


## What to do about fullscreen when a match starts. Ask, until the player has answered.
static func fullscreen(path: String = PATH) -> Fullscreen:
	# A hand-edited file must not be able to pick a choice that does not exist.
	var index: int = FULLSCREEN_WORDS.find(str(_open(path).get_value(SECTION, FULLSCREEN_KEY, "")))
	return (index as Fullscreen) if index >= 0 else Fullscreen.ASK


static func save_fullscreen(choice: Fullscreen, path: String = PATH) -> Error:
	var word: String = FULLSCREEN_WORDS[clampi(choice, 0, FULLSCREEN_WORDS.size() - 1)]
	return _write(path, FULLSCREEN_KEY, word)


## True once the player has pressed "Got it" on the notice about Ctrl+W.
static func notice_read(path: String = PATH) -> bool:
	var saved: Variant = _open(path).get_value(SECTION, NOTICE_KEY, false)
	return saved is bool and bool(saved)


static func mark_notice_read(path: String = PATH) -> Error:
	return _write(path, NOTICE_KEY, true)


static func _open(path: String) -> ConfigFile:
	var file := ConfigFile.new()
	if FileAccess.file_exists(path):
		var result: Error = file.load(path)
		if result != OK:
			push_warning("BrowserPrefs: could not read %s (error %d)" % [path, result])
	return file


## Changes one value and keeps the other as it was.
static func _write(path: String, key: String, value: Variant) -> Error:
	var file: ConfigFile = _open(path)
	file.set_value(SECTION, key, value)
	var result: Error = file.save(path)
	if result != OK:
		push_warning("BrowserPrefs: could not save %s (error %d)" % [path, result])
	return result
