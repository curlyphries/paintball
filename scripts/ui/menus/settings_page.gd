class_name SettingsPage
extends VBoxContainer
## One tab of the Settings screen: a scrolling list of rows that keeps the focused row in view.
## A change shows and sounds at once. It is written to disk a moment later, or as soon as
## the player lets go of a slider, moves to another row or leaves the page.

## The page has something to tell the player. The screen shows it next to the buttons.
signal status_changed(text: String)
## The labels of the page's own buttons changed.
signal footer_actions_changed
## The page wants one of its own buttons focused, by its place in footer_actions().
signal footer_focus_wanted(index: int)

## Every control you can land on, top to bottom.
var stops: Array[Control] = []

var _scroll: ScrollContainer
var _list: VBoxContainer
var _late_save: LateSave


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override(&"separation", 6)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override(&"separation", 8)
	_scroll.add_child(_list)
	_late_save = LateSave.new(_save)
	add_child(_late_save)
	visibility_changed.connect(_on_page_visibility_changed)


## The name on this page's tab.
func tab_title() -> String:
	return ""


## Adds a control to the list. It becomes a stop if you can land on it.
func add_line(control: Control) -> void:
	_list.add_child(control)
	if control.focus_mode != Control.FOCUS_NONE:
		stops.append(control)
		control.focus_exited.connect(save_now)
	if control is MenuSliderRow:
		(control as MenuSliderRow).drag_finished.connect(save_now)


## Adds a control above the list, where it stays put while the list scrolls.
func add_pinned(control: Control) -> void:
	add_child(control)
	move_child(control, _scroll.get_index())


## Adds a small heading above a group of rows.
func add_heading(text: String) -> void:
	var heading := Label.new()
	heading.theme_type_variation = &"SectionTitle"
	heading.text = text
	_list.add_child(heading)


## Called each time the page is shown, so it can re-read what it displays.
func refresh() -> void:
	pass


## A setting on this page changed and is already in use. Writes it down soon.
func save_soon() -> void:
	_late_save.touch()


## Writes down anything save_soon() still owes, right now.
func save_now() -> void:
	_late_save.flush()


## Puts focus on the first row with the list scrolled to its top.
func focus_first() -> void:
	var first: Control = first_stop()
	if first == null:
		return
	first.grab_focus()
	# A page that was only just shown has no sizes yet, so the scroll can land anywhere.
	_scroll.scroll_vertical = 0
	_scroll.set_deferred(&"scroll_vertical", 0)


func first_stop() -> Control:
	return stops[0] if not stops.is_empty() else null


func last_stop() -> Control:
	return stops[stops.size() - 1] if not stops.is_empty() else null


## Where up from the buttons at the bottom lands. The last row, unless the page knows better.
func return_stop() -> Control:
	return last_stop()


## The labels for this page's own buttons next to Back, such as a reset. An empty label
## keeps its place but hides the button.
func footer_actions() -> PackedStringArray:
	return PackedStringArray()


## One of the page's own buttons was pressed. `index` is its place in footer_actions().
func run_footer_action(_index: int) -> void:
	pass


## Links the rows top to bottom, with `above` over the first one and `below` under the last.
func wire(above: Control, below: Control) -> void:
	for index: int in stops.size():
		var here: Control = stops[index]
		var up: Control = above if index == 0 else stops[index - 1]
		var down: Control = below if index == stops.size() - 1 else stops[index + 1]
		MenuFocus.set_vertical([here], up, down)


## Writes this page's settings to disk. Pages that call save_soon() override it.
func _save() -> void:
	pass


func _on_page_visibility_changed() -> void:
	if not is_visible_in_tree():
		save_now()
