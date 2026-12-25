class_name SettingsGraphicsPage
extends SettingsPage
## The Graphics tab: one choice of Low, Medium or High, plus the switch for the nerd stats
## panel. A map on screen changes at once, and so does the panel. In a browser it also
## holds the choice of fullscreen when a match starts, and a way to fetch the newest copy
## of the game.

const TITLE := "Graphics quality"
const DEFAULT_MARK := " (default)"
const LABELS: PackedStringArray = ["Low", "Medium", "High"]
const HINTS: PackedStringArray = [
	"The fastest. No sun shadows and no glow. Pick this if the game feels slow.",
	"Sun shadows and glow, kept light enough for a web browser.",
	"The sharpest shadows and the smoothest edges. Best on a computer with a graphics card.",
]

const NERD_TITLE := "Show nerd stats"
const OFF_ON: PackedStringArray = ["Off", "On"]
const NERD_HINTS: PackedStringArray = [
	"Off. Turn it on to see extra numbers in the corner while you play.",
	"Frames per second, ping, your speed, shots a second and more. F4 hides it in a match.",
]

const FULLSCREEN_TITLE := "Fullscreen when a match starts"
const FULLSCREEN_LABELS: PackedStringArray = ["Ask", "Always", "Never"]
const FULLSCREEN_HINTS: PackedStringArray = [
	"The game asks once, the first time a match starts in this browser.",
	"Every match starts fullscreen. In Chrome and Edge, Ctrl + W can't close the tab there.",
	"Stays in the window. The browser still asks before a tab closes in a match.",
]

const REFRESH_TITLE := "Refresh the game"
const REFRESH_HINT := "Loads the newest version of the game. Your settings are kept."

## The file the level is kept in. Tests point it somewhere else.
var prefs_path: String = GraphicsPrefs.PATH
## The file the nerd stats switch is kept in. Tests point it somewhere else.
var nerd_prefs_path: String = NerdPrefs.PATH
## The file the fullscreen choice is kept in. Tests point it somewhere else.
var browser_prefs_path: String = BrowserPrefs.PATH

var _row: MenuOptionRow
var _level: GraphicsPrefs.Level = GraphicsPrefs.Level.MEDIUM
var _nerd_row: MenuOptionRow
var _nerd_stats: bool = false
## Only there in a browser: a desktop window has a fullscreen switch of its own.
var _fullscreen_row: MenuOptionRow
var _fullscreen: BrowserPrefs.Fullscreen = BrowserPrefs.Fullscreen.ASK


## `in_browser` decides whether the browser's own rows are offered. Tests pass true to see them.
func _init(in_browser: bool = OS.has_feature("web")) -> void:
	super()
	var note := Label.new()
	note.theme_type_variation = &"RowHint"
	note.text = "Lower it if the game stutters. Raise it if you have power to spare."
	add_pinned(note)
	_row = MenuOptionRow.new()
	_row.set_title(TITLE)
	_row.selection_changed.connect(_on_picked)
	add_line(_row)
	_nerd_row = MenuOptionRow.new()
	_nerd_row.name = "NerdStatsRow"
	_nerd_row.set_title(NERD_TITLE)
	_nerd_row.selection_changed.connect(_on_nerd_picked)
	add_line(_nerd_row)
	if in_browser:
		_fullscreen_row = MenuOptionRow.new()
		_fullscreen_row.name = "FullscreenRow"
		_fullscreen_row.set_title(FULLSCREEN_TITLE)
		_fullscreen_row.selection_changed.connect(_on_fullscreen_picked)
		add_line(_fullscreen_row)
		var refresh_row := MenuActionRow.new()
		refresh_row.name = "RefreshRow"
		refresh_row.set_title(REFRESH_TITLE)
		refresh_row.set_hint(REFRESH_HINT)
		refresh_row.pressed.connect(WebRefresh.run)
		add_line(refresh_row)


func tab_title() -> String:
	return "Graphics"


func refresh() -> void:
	_level = GraphicsPrefs.level(prefs_path)
	var labels: PackedStringArray = LABELS.duplicate()
	labels[int(GraphicsPrefs.default_level())] += DEFAULT_MARK
	_row.set_choices(labels, HINTS, int(_level))
	_nerd_stats = NerdPrefs.shown(nerd_prefs_path)
	_nerd_row.set_choices(OFF_ON, NERD_HINTS, 1 if _nerd_stats else 0)
	if _fullscreen_row != null:
		_fullscreen = BrowserPrefs.fullscreen(browser_prefs_path)
		_fullscreen_row.set_choices(FULLSCREEN_LABELS, FULLSCREEN_HINTS, int(_fullscreen))


## The level shown on the row right now.
func level() -> GraphicsPrefs.Level:
	return _level


## Seen at once: every map on screen switches. Written down a moment later.
func _on_picked(index: int) -> void:
	_level = index as GraphicsPrefs.Level
	GraphicsPrefs.announce(get_tree() if is_inside_tree() else null, _level)
	save_soon()
	status_changed.emit("")


## True while the nerd stats switch on the row is on.
func nerd_stats() -> bool:
	return _nerd_stats


## Seen at once: a panel in the match behind this screen shows or hides.
func _on_nerd_picked(index: int) -> void:
	_nerd_stats = index == 1
	NerdPrefs.announce(get_tree() if is_inside_tree() else null, _nerd_stats)
	save_soon()
	status_changed.emit("")


## Used when the next match starts, so there is nothing on screen to change now.
func _on_fullscreen_picked(index: int) -> void:
	_fullscreen = index as BrowserPrefs.Fullscreen
	save_soon()
	status_changed.emit("")


func _save() -> void:
	GraphicsPrefs.save_level(_level, prefs_path)
	if _nerd_stats != NerdPrefs.shown(nerd_prefs_path):
		NerdPrefs.save_shown(_nerd_stats, nerd_prefs_path)
	if _fullscreen_row != null and _fullscreen != BrowserPrefs.fullscreen(browser_prefs_path):
		BrowserPrefs.save_fullscreen(_fullscreen, browser_prefs_path)
