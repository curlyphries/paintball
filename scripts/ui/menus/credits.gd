class_name CreditsScreen
extends Control
## The Credits screen: what the game is built from and under which licences.

signal closed

const SCROLL_STEP := 60
## One per card: heading, who or what, licence (may be empty), a line about it.
const ENTRIES: Array[Array] = [
	[
		"THIS GAME",
		"The code (github.com/curlyphries/paintball)",
		"MIT licence",
		"Copyright (c) 2026 curlyphries. Read it, change it, build your own game from it.",
	],
	[
		"BUILT WITH",
		"Godot Engine (godotengine.org/license)",
		"MIT licence",
		(
			"Copyright (c) 2014-present Godot Engine contributors. Copyright (c) 2007-2014 "
			+ "Juan Linietsky, Ariel Manzur."
		),
	],
	[
		"PLAYERS, MARKERS AND SOUNDS",
		"Kenney (kenney.nl)",
		"CC0 1.0, public domain",
		"The player, the markers, every sound and the soft shadow under a player.",
	],
	[
		"MAP PROPS",
		"KayKit (kaylousberg.com)",
		"CC0 1.0, public domain",
		(
			"City Builder Bits, Prototype Bits, Halloween Bits, Furniture Bits, Restaurant Bits, "
			+ "Space Base Bits and the Medieval Hexagon Pack: houses, trees, cars, trucks, "
			+ "crates, banners and furniture on the maps."
		),
	],
	[
		"MAP PROPS",
		"Kenney Starter Kits: City Builder and Racing (kenney.nl)",
		"MIT licence, the models CC0 1.0",
		"Copyright (c) 2023 and 2025 Kenney. The garage, the green truck and the forest.",
	],
	[
		"SHADERS",
		"Hash without Sine (shadertoy.com/view/4djSRW)",
		"MIT licence",
		"Copyright (c) 2014 David Hoskins. The random numbers behind the ground, walls and sky.",
	],
	[
		"TESTING",
		"GUT, the Godot Unit Test tool (github.com/bitwes/Gut)",
		"MIT licence",
		"Runs the checks that keep the game working. It is not part of the game you play.",
	],
]

## Where Back goes when this is the scene on screen.
@export_file("*.tscn") var return_scene: String = "res://scenes/main_menu.tscn"

var _frame: MenuFrame
var _scroll: ScrollContainer
var _list: VBoxContainer
var _back_button: Button


func _ready() -> void:
	_frame = MenuFrame.new()
	add_child(_frame)
	var game: String = str(
		ProjectSettings.get_setting("application/config/name", "Paintball Arena")
	)
	_frame.set_titles(
		"CREDITS",
		"%s is free and open source. The game's own code is under the MIT licence." % game
	)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_frame.body.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override(&"separation", 8)
	_scroll.add_child(_list)
	_add_entries()
	_back_button = _frame.add_back_button()
	_back_button.pressed.connect(_close)
	_back_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
	elif event.is_action_pressed(&"ui_down", true):
		_scroll.scroll_vertical += SCROLL_STEP
	elif event.is_action_pressed(&"ui_up", true):
		_scroll.scroll_vertical -= SCROLL_STEP


func _add_entries() -> void:
	for entry: Array in ENTRIES:
		_add_entry(str(entry[0]), str(entry[1]), str(entry[2]), str(entry[3]))


func _add_entry(heading: String, who: String, licence: String, about: String) -> void:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"InfoPanel"
	_list.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 0)
	panel.add_child(column)
	var heading_label := Label.new()
	heading_label.theme_type_variation = &"SectionTitle"
	heading_label.text = heading
	column.add_child(heading_label)
	var who_label := Label.new()
	who_label.theme_type_variation = &"RowTitle"
	who_label.text = who if licence.is_empty() else "%s  -  %s" % [who, licence]
	who_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(who_label)
	var about_label := Label.new()
	about_label.theme_type_variation = &"RowHint"
	about_label.text = about
	about_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(about_label)


## Tells the opener, and goes back to the menu if this is the scene on screen.
func _close() -> void:
	closed.emit()
	if get_tree().current_scene == self:
		get_tree().change_scene_to_file(return_scene)
	else:
		hide()
