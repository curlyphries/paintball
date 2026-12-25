class_name RoomLinks
extends RefCounted
## Works out the addresses a room needs: where the relay is and the link a friend
## opens to join. In a browser both come from the page's own address.

const CODE_LENGTH := 6
const DEFAULT_RELAY := "ws://localhost:9090"
## How often and how many times to look for the browser's answer to a copy.
const COPY_POLL_SECONDS := 0.05
const COPY_POLLS := 30
## What the game's own page offers it, as plain calls (tools/web_shell.html). The game
## never hands the browser text to run, so a page with strict rules can forbid that.
const PAGE := "paintballPage"


## The relay sits next to the game on the same site, under /ws.
static func relay_url() -> String:
	if OS.has_feature("web"):
		var origin: String = _page_text("origin")
		var folder: String = _page_text("pathname").get_base_dir().trim_suffix("/")
		return origin.replace("https://", "wss://").replace("http://", "ws://") + folder + "/ws"
	return str(ProjectSettings.get_setting("network/relay_url", DEFAULT_RELAY))


## The page address with the room code on the end, or "" outside a browser.
static func invite_link(code: String) -> String:
	if not OS.has_feature("web"):
		return ""
	return _page_text("origin") + _page_text("pathname") + "?code=" + code


## The room code from the page address (...?code=ABC234), or "" if there isn't one.
static func code_from_page() -> String:
	if not OS.has_feature("web"):
		return ""
	return code_in(_page_text("search"))


## The room code in the part of an address after its "?", or "" if there isn't one.
static func code_in(search: String) -> String:
	for pair: String in search.trim_prefix("?").split("&", false):
		var found: String = pair.trim_prefix("code=").uri_decode()
		if pair.begins_with("code=") and found.length() == CODE_LENGTH:
			return found.to_upper()
	return ""


## Puts text on the clipboard. Returns true only if it really got there, which in a
## browser is not known straight away, so call this with await.
static func copy_to_clipboard(text: String, tree: SceneTree) -> bool:
	if not OS.has_feature("web"):
		if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
			return false
		DisplayServer.clipboard_set(text)
		return true
	var page: JavaScriptObject = JavaScriptBridge.get_interface(PAGE)
	if page == null:
		return false
	# The browser answers later. Both are kept here until it has, or the wait is over.
	var answer: Array[String] = ["pending"]
	var done: JavaScriptObject = JavaScriptBridge.create_callback(
		func(arguments: Array) -> void:
			var copied: bool = not arguments.is_empty() and arguments[0] == true
			answer[0] = "ok" if copied else "failed"
	)
	page.call("copy", text, done)
	for attempt: int in COPY_POLLS:
		if answer[0] != "pending":
			return answer[0] == "ok"
		await tree.create_timer(COPY_POLL_SECONDS).timeout
	return false


## One part of the page's own address: "origin", "pathname" or "search".
static func _page_text(part: String) -> String:
	var location: JavaScriptObject = JavaScriptBridge.get_interface("location")
	return str(location.get(part)) if location != null else ""
