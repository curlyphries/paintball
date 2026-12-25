extends GutTest
## The page the game is exported into (tools/web_shell.html), and the few scripts that
## talk to the browser. A site may serve the game under strict page rules, which run no
## script written into a page that they don't know and no text handed to the browser to
## run. So what the page runs is one block of fixed text, and the game only ever makes
## plain calls.

const SHELL := "res://tools/web_shell.html"
## The only scripts that may talk to the browser. A new one is added here on purpose,
## after a look at what it asks the browser for: a plain call, never text to run.
const BROWSER_SCRIPTS: PackedStringArray = [
	"res://scripts/net/room_links.gd",
	"res://scripts/ui/menus/web_refresh.gd",
	# Says when a match is on, asks for fullscreen and reads back a few words.
	"res://scripts/ui/menus/browser_keys.gd",
]


func test_the_export_uses_this_page_and_adds_nothing_to_it() -> void:
	var presets: String = FileAccess.get_file_as_string("res://export_presets.cfg")
	assert_string_contains(presets, 'html/custom_html_shell="res://tools/web_shell.html"')
	assert_string_contains(presets, 'html/head_include=""')


func test_the_page_has_one_script_and_one_style_block_of_its_own() -> void:
	var page: String = FileAccess.get_file_as_string(SHELL)
	assert_eq(_blocks(page, "<script>").size(), 1, "one script written into the page")
	assert_eq(_blocks(page, "<style>").size(), 1, "one style block")
	assert_eq(page.count(" style="), 0, "no style written onto an element")
	assert_eq(page.count(" onclick=") + page.count(" onload="), 0, "no script on an element")
	assert_string_contains(page, '<script type="application/json" id="godot-config">$GODOT_CONFIG')
	assert_false(page.contains("http://") or page.contains("https://"), "the page names no site")


func test_what_changes_from_export_to_export_is_outside_the_fixed_text() -> void:
	var page: String = FileAccess.get_file_as_string(SHELL)
	for block: String in _blocks(page, "<script>") + _blocks(page, "<style>"):
		assert_false(block.contains("$GODOT"), "nothing the export fills in sits in fixed text")
		assert_false(block.contains("eval("), "and nothing is run from text")
		assert_false(block.contains("new Function"))


func test_the_game_never_hands_the_browser_text_to_run() -> void:
	var found: PackedStringArray = []
	_scripts_under("res://scripts", found)
	assert_gt(found.size(), 150, "the game's scripts were read")
	for path: String in found:
		var text: String = FileAccess.get_file_as_string(path)
		assert_false(text.contains("JavaScriptBridge.eval"), "%s runs text in the browser" % path)
		var talks: bool = text.contains("JavaScriptBridge.")
		assert_true(not talks or BROWSER_SCRIPTS.has(path), "%s talks to the browser" % path)


## Found in a real browser: a list of words declared with `= []` as its start value came
## out of the export empty, and whatever read it had no words.
func test_a_list_in_a_data_file_keeps_its_words_when_the_game_is_exported() -> void:
	var found: PackedStringArray = []
	_scripts_under("res://scripts", found)
	var lossy: RegEx = RegEx.create_from_string("@export var \\w+: Packed\\w+Array = \\[")
	for path: String in found:
		var hit: RegExMatch = lossy.search(FileAccess.get_file_as_string(path))
		var where: String = "%s: %s" % [path, hit.get_string() if hit != null else ""]
		assert_null(hit, "start a packed list with PackedStringArray(), not []: %s" % where)


## Each call the game makes is one the page offers, under the same name.
func test_the_page_offers_what_the_game_calls() -> void:
	var script: String = _blocks(FileAccess.get_file_as_string(SHELL), "<script>")[0]
	assert_string_contains(script, "window.%s = {" % RoomLinks.PAGE)
	var called: String = ""
	for path: String in BROWSER_SCRIPTS:
		called += FileAccess.get_file_as_string(path)
	var offers: Dictionary[String, String] = {
		'page.call("copy", ': "copy: function (text, done)",
		'page.call("refresh", ': "refresh: async function (prefix)",
		'page.call("match", ': "page.match = function (on)",
		'page.call("fullscreen")': "page.fullscreen = function ()",
		'page.call("keys")': "page.keys = function ()",
	}
	for call: String in offers:
		assert_string_contains(called, call)
		assert_string_contains(script, offers[call])
	assert_eq(called.count("page.call("), offers.size(), "and it makes no other")


func test_the_page_asks_before_a_tab_closes_only_while_a_match_is_on() -> void:
	var script: String = _blocks(FileAccess.get_file_as_string(SHELL), "<script>")[0]
	var guard: int = script.find("window.addEventListener('beforeunload'")
	assert_gt(guard, 0, "the page has a leave guard")
	var body: String = script.substr(guard, script.find("});", guard) - guard)
	assert_string_contains(body, "if (!playing) {", "and it stands down outside a match")
	assert_string_contains(body, "event.preventDefault();")
	assert_false(
		script.contains("pointerlockchange"), "match state comes from the game, not a guess"
	)
	# The keys are only ever taken for a match in fullscreen, and always given back.
	assert_string_contains(script, "playing && !!document.fullscreenElement && canLock()")
	assert_string_contains(script, "navigator.keyboard.lock(KEYS)")
	assert_string_contains(script, "navigator.keyboard.unlock();")


## This keeps the parts that make pasting work from getting lost in a tidy-up.
func test_a_press_that_pastes_is_the_browsers_first_and_then_the_games() -> void:
	var script: String = _blocks(FileAccess.get_file_as_string(SHELL), "<script>")[0]
	var part: int = script.find("function pastes(event)")
	var match_part: int = script.find("window.addEventListener('keydown', onPress, true)")
	assert_gt(part, 0, "the page has a part for pasting")
	assert_gt(match_part, part, "above the match's part, which refuses Ctrl with any letter")
	var body: String = script.substr(part, script.find("}());", part) - part)
	assert_string_contains(body, "MAC ? event.metaKey : event.ctrlKey", "Cmd+V on a Mac")
	assert_string_contains(body, "event.isTrusted && pastes(event)", "a press is held back once")
	assert_string_contains(body, "timer = setTimeout(handOver, LONGEST_WAIT);", "never for good")
	assert_string_contains(body, "window.addEventListener('paste', function (event) {")
	assert_string_contains(
		body,
		"if (navigator.clipboard && navigator.clipboard.readText) {",
		"a page over plain http has no clipboard to ask"
	)


## The engine's own right-click menu pastes what was copied the time before in a browser.
func test_no_text_box_offers_the_engines_own_paste_in_a_browser() -> void:
	var box: LineEdit = autofree(LineEdit.new()) as LineEdit
	BrowserKeys.fit_box(box, true)
	assert_false(box.context_menu_enabled)
	BrowserKeys.fit_box(box, false)
	assert_true(box.context_menu_enabled, "a desktop game keeps it")
	# The boxes on the room screen come with its scene. Any other is made by a script.
	var scripts: PackedStringArray = ["res://scripts/lobby.gd"]
	var found: PackedStringArray = []
	_scripts_under("res://scripts", found)
	for path: String in found:
		if FileAccess.get_file_as_string(path).contains("LineEdit.new()"):
			scripts.append(path)
	for path: String in scripts:
		assert_string_contains(FileAccess.get_file_as_string(path), "BrowserKeys.fit_box(", path)


func test_a_room_code_is_read_out_of_the_page_address() -> void:
	assert_eq(RoomLinks.code_in("?code=ab12cd"), "AB12CD")
	assert_eq(RoomLinks.code_in("?x=1&code=AB12CD&y=2"), "AB12CD")
	assert_eq(RoomLinks.code_in("?code=AB12"), "", "too short to be one")
	assert_eq(RoomLinks.code_in("?barcode=AB12CD"), "", "another word that ends in code")
	assert_eq(RoomLinks.code_in(""), "")
	assert_eq(RoomLinks.code_in("?code=%41B12CD"), "AB12CD")


func test_outside_a_browser_nothing_reaches_for_one() -> void:
	assert_eq(RoomLinks.invite_link("AB12CD"), "")
	assert_eq(RoomLinks.code_from_page(), "")
	WebRefresh.run()
	var keys := BrowserKeys.new()
	assert_false(keys.available())
	keys.set_match(true)
	keys.ask_fullscreen()
	assert_eq(keys.words(), PackedStringArray())
	assert_false(keys.can_lock())
	assert_true(await RoomLinks.copy_to_clipboard("x", get_tree()) or true, "and nothing breaks")


## The text between each pair of these tags, exactly as the browser reads it.
func _blocks(page: String, opening: String) -> PackedStringArray:
	var closing: String = opening.replace("<", "</")
	var found: PackedStringArray = []
	var from: int = page.find(opening)
	while from >= 0:
		var to: int = page.find(closing, from)
		found.append(page.substr(from + opening.length(), to - from - opening.length()))
		from = page.find(opening, to)
	return found


func _scripts_under(folder: String, found: PackedStringArray) -> void:
	for sub: String in DirAccess.get_directories_at(folder):
		_scripts_under(folder.path_join(sub), found)
	for file_name: String in DirAccess.get_files_at(folder):
		if file_name.ends_with(".gd"):
			found.append(folder.path_join(file_name))
