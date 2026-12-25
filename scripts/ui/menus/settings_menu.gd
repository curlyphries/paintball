class_name SettingsMenu
extends Control
## The Settings screen: a tab each for audio, aiming, controls and graphics. Runs as its own
## scene, or as a child on top of a match. Either way it emits `closed` when the player backs
## out.

signal closed

## The most buttons of its own a page can put next to Back.
const PAGE_BUTTONS := 2

## Where Back goes when this is the scene on screen. Ignored when it sits on top of a match.
@export_file("*.tscn") var return_scene: String = "res://scenes/main_menu.tscn"

var _frame: MenuFrame
var _tab_bar: HBoxContainer
var _tabs: Array[Control] = []
var _pages: Array[SettingsPage] = []
var _current: int = -1
var _page_buttons: Array[Button] = []
var _back_button: Button


func _ready() -> void:
	# Keeps working while a match underneath is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	MenuPad.ensure_actions()
	# The saved loudness of the whole game, the sound effects and the menu sounds.
	AudioPrefs.load_and_apply()
	_frame = MenuFrame.new()
	add_child(_frame)
	_frame.set_titles("SETTINGS", "Changes apply at once and are saved for next time.")
	_tab_bar = HBoxContainer.new()
	_tab_bar.add_theme_constant_override(&"separation", 6)
	_frame.body.add_child(_tab_bar)
	for index: int in PAGE_BUTTONS:
		var button: Button = _frame.add_footer_button("")
		button.name = "PageButton%d" % index
		button.custom_minimum_size.x = 200.0
		button.pressed.connect(_on_page_button_pressed.bind(index))
		_page_buttons.append(button)
	_back_button = _frame.add_back_button()
	_back_button.pressed.connect(close)
	for page: SettingsPage in _make_pages():
		_add_page(page)
	MenuFocus.chain_horizontal(_tabs)
	if get_tree().current_scene != self:
		_frame.set_backdrop_alpha(0.9)
	visibility_changed.connect(_on_visibility_changed)
	# Which column a page opens in can depend on the device in hand.
	_frame.glyphs().device_changed.connect(_on_device_changed)
	_show_page(0)
	_focus_page()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## Leaves the screen: tells the opener, then goes back to the menu or hides.
func close() -> void:
	if _current >= 0:
		_pages[_current].save_now()
	closed.emit()
	if get_tree().current_scene == self:
		get_tree().change_scene_to_file(return_scene)
	else:
		hide()


## Opens on a named tab, such as "Controls". Does nothing if there is no such tab.
func show_tab(title: String) -> void:
	for index: int in _pages.size():
		if _pages[index].tab_title() == title:
			_show_page(index)
			_focus_page()


func _make_pages() -> Array[SettingsPage]:
	return [
		SettingsAudioPage.new(),
		SettingsLookPage.new(),
		SettingsControlsPage.new(),
		SettingsGraphicsPage.new(),
	]


func _add_page(page: SettingsPage) -> void:
	var index: int = _pages.size()
	var tab := Button.new()
	tab.text = page.tab_title()
	tab.theme_type_variation = &"TabButton"
	tab.toggle_mode = true
	tab.custom_minimum_size = Vector2(170.0, 42.0)
	tab.focus_entered.connect(_show_page.bind(index))
	tab.pressed.connect(_on_tab_pressed.bind(index))
	_tab_bar.add_child(tab)
	_tabs.append(tab)
	page.visible = false
	page.status_changed.connect(_frame.set_status)
	page.footer_actions_changed.connect(_on_footer_actions_changed)
	page.footer_focus_wanted.connect(_on_footer_focus_wanted)
	_frame.body.add_child(page)
	_pages.append(page)


func _show_page(index: int) -> void:
	if index != _current:
		_current = index
		for i: int in _pages.size():
			_pages[i].visible = i == index
		_pages[index].refresh()
		_frame.set_status("")
	for i: int in _tabs.size():
		(_tabs[i] as Button).set_pressed_no_signal(i == index)
	_refresh_page_buttons()
	_wire_focus()


## Tabs across the top, the page's rows under the current tab, then the buttons.
func _wire_focus() -> void:
	var page: SettingsPage = _pages[_current]
	var tab: Control = _tabs[_current]
	var buttons: Array[Control] = []
	buttons.assign(_page_buttons)
	buttons.append(_back_button)
	var first: Control = page.first_stop()
	var back_to: Control = page.return_stop()
	page.wire(tab, _back_button)
	MenuFocus.set_vertical(_tabs, _back_button, first if first != null else _back_button)
	MenuFocus.set_vertical(buttons, back_to if back_to != null else tab, tab)
	MenuFocus.chain_horizontal(buttons)


## Shows the page's own buttons. One that had focus and is now gone hands it to Back.
func _refresh_page_buttons() -> void:
	var labels: PackedStringArray = _pages[_current].footer_actions()
	for index: int in _page_buttons.size():
		var button: Button = _page_buttons[index]
		var had_focus: bool = button.has_focus()
		button.text = labels[index] if index < labels.size() else ""
		button.visible = not button.text.is_empty()
		if had_focus and not button.visible:
			_back_button.grab_focus()


func _on_footer_actions_changed() -> void:
	_refresh_page_buttons()
	_wire_focus()


func _on_footer_focus_wanted(index: int) -> void:
	if index < _page_buttons.size() and _page_buttons[index].visible:
		_page_buttons[index].grab_focus()


func _on_page_button_pressed(index: int) -> void:
	_pages[_current].run_footer_action(index)
	_wire_focus()


## Accept on a tab drops into its page.
func _on_tab_pressed(index: int) -> void:
	_show_page(index)
	_focus_page()


func _focus_page() -> void:
	if _pages[_current].first_stop() != null:
		_pages[_current].focus_first()
	else:
		_tabs[_current].grab_focus()


## Deferred, so every page has heard about the new device before it is asked for its stops.
func _on_device_changed(_kind: InputGlyphs.Device) -> void:
	if _current >= 0:
		_wire_focus.call_deferred()


func _on_visibility_changed() -> void:
	if is_visible_in_tree() and _current >= 0:
		_pages[_current].refresh()
		_focus_page()
