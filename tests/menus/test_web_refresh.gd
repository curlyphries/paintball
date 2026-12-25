extends GutTest
## "Refresh the game" in a browser: it may only drop this game's own saved copy. The old
## one cleared localStorage and sessionStorage for the whole site, wiping other pages'
## data, and unregistered every service worker the site had.


func test_it_leaves_everything_the_site_stores_alone() -> void:
	var script: String = _refresh_script()
	for word: String in ["localStorage", "sessionStorage", "indexedDB", ".clear("]:
		assert_false(script.contains(word), "the refresh must not touch %s" % word)
		assert_false(_page_script().contains(word), "and neither does the rest of the page")


func test_it_only_deletes_caches_named_for_this_game() -> void:
	assert_eq(WebRefresh.cache_prefix(), "Paintball Arena-sw-cache-")
	var script: String = _refresh_script()
	assert_string_contains(script, "refresh: async function (prefix)")
	assert_string_contains(script, "names.filter((n) => n.startsWith(prefix))")
	assert_string_contains(script, "caches.delete(n)")
	assert_eq(_page_script().count("caches.delete("), 1, "there is no second, unfiltered delete")


func test_it_only_unregisters_service_workers_that_serve_this_page() -> void:
	var script: String = _refresh_script()
	assert_string_contains(script, "found.filter((r) => location.href.startsWith(r.scope))")
	assert_string_contains(script, "mine.map((r) => r.unregister())")
	assert_eq(script.count(".unregister("), 1)
	# The page also takes an old copy's worker away when it starts, by the same rule.
	var page: String = _page_script()
	assert_eq(page.count(".unregister("), page.count("location.href.startsWith(r.scope)"))


func test_it_reloads_even_if_the_browser_refuses_a_step() -> void:
	var script: String = _refresh_script()
	var caught: int = script.find("catch")
	assert_gt(caught, 0, "a refusal is caught")
	assert_gt(script.find("location.reload()"), caught, "and the reload comes after the catch")


## The name is handed over as a value. It is never put into text that the browser runs.
func test_a_cache_name_cannot_break_out_of_the_script() -> void:
	var game_side: String = FileAccess.get_file_as_string("res://scripts/ui/menus/web_refresh.gd")
	assert_string_contains(game_side, 'page.call("refresh", cache_prefix())')
	assert_false(game_side.contains("JavaScriptBridge.eval"), "no text is run in the browser")
	assert_false(
		_refresh_script().contains("Paintball Arena"), "and the page holds no name of its own"
	)


func test_the_graphics_tab_offers_it_only_in_a_browser_and_in_plain_words() -> void:
	var desktop: SettingsGraphicsPage = add_child_autofree(SettingsGraphicsPage.new(false))
	assert_null(desktop.find_child("RefreshRow", true, false))
	var browser: SettingsGraphicsPage = add_child_autofree(SettingsGraphicsPage.new(true))
	var row: MenuActionRow = browser.find_child("RefreshRow", true, false) as MenuActionRow
	assert_not_null(row)
	assert_eq(row.title(), "Refresh the game")
	assert_eq(row.hint(), "Loads the newest version of the game. Your settings are kept.")
	assert_true(browser.stops.has(row), "and a keyboard or controller can get to it")
	# Outside a browser the row does nothing at all, and must not raise an error.
	WebRefresh.run()


## The one script written into the game's page (tools/web_shell.html).
func _page_script() -> String:
	var page: String = FileAccess.get_file_as_string("res://tools/web_shell.html")
	var from: int = page.find("<script>") + "<script>".length()
	return page.substr(from, page.find("</script>", from) - from)


## The page's "Refresh the game", from its name to the next thing the page does.
func _refresh_script() -> String:
	var script: String = _page_script()
	var from: int = script.find("refresh: async function (prefix)")
	return script.substr(from, script.find("};", from) - from)
