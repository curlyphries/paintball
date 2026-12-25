class_name SettingsAudioPage
extends SettingsPage
## The Audio tab: how loud everything is, and the sound effects and menu sounds each by
## themselves. Moving a slider plays a test sound through the thing it changes.

## A test sound began, on this bus.
signal test_sound_started(bus: StringName)

const PERCENT_STEP := 5.0
## The least time between two test sounds. A dragged slider would otherwise restart the
## sound on every step and play only its first click, over and over.
const TEST_SOUND_GAP := 0.25
## One per slider: the bus, the name shown, the explanation, the test sound.
const ROWS: Array[Array] = [
	[&"Master", "Master volume", "How loud the whole game is.", "res://assets/audio/hit.ogg"],
	[
		&"SFX",
		"Sound effects",
		"Markers firing, paint landing, footsteps.",
		"res://assets/audio/shoot_pistol.ogg",
	],
	[
		&"UI",
		"Menu sounds",
		"Countdown beeps, the ping when your shot lands, the sound when you're tagged.",
		"res://assets/audio/weapon_switch.ogg",
	],
]

## The file the levels are kept in. Tests point it somewhere else.
var prefs_path: String = AudioPrefs.PATH

var _rows: Dictionary[StringName, MenuSliderRow] = {}
var _players: Dictionary[StringName, AudioStreamPlayer] = {}
## Levels that are in use but not written down yet.
var _unsaved: Dictionary[StringName, float] = {}
var _gap_left: float = 0.0
## The bus whose test sound is waiting for the gap to pass. Empty if none is.
var _owed_sound: StringName = &""


func _init() -> void:
	super()
	var note := Label.new()
	note.theme_type_variation = &"RowHint"
	note.text = "Move a slider and you hear a test sound at its new loudness."
	add_pinned(note)
	for row: Array in ROWS:
		_add_bus(StringName(str(row[0])), str(row[1]), str(row[2]), str(row[3]))


func tab_title() -> String:
	return "Audio"


func refresh() -> void:
	for bus: StringName in _rows:
		_rows[bus].set_quietly(_level(bus) * 100.0)


func _add_bus(bus: StringName, title: String, hint: String, sound: String) -> void:
	var row := MenuSliderRow.new()
	row.set_title(title)
	row.set_hint(hint)
	row.configure(0.0, 100.0, PERCENT_STEP, 100.0, _percent)
	row.value_changed.connect(_on_changed.bind(bus))
	add_line(row)
	_rows[bus] = row
	var player := AudioStreamPlayer.new()
	player.name = "%sTestSound" % bus
	# A bus the game doesn't have would play on Master, which is the honest fallback.
	player.bus = bus
	if ResourceLoader.exists(sound):
		player.stream = load(sound) as AudioStream
	add_child(player)
	_players[bus] = player


func _process(delta: float) -> void:
	if _gap_left <= 0.0:
		return
	_gap_left -= delta
	# The last step of a drag is the loudness the player chose, so it is always heard.
	if _gap_left <= 0.0 and _owed_sound != &"":
		_play_test_sound(_owed_sound)


func _level(bus: StringName) -> float:
	return _unsaved[bus] if _unsaved.has(bus) else AudioPrefs.volume(bus, prefs_path)


## Heard at once. Written down when the player stops: see SettingsPage.save_soon().
func _on_changed(percent: float, bus: StringName) -> void:
	var level: float = clampf(percent / 100.0, 0.0, 1.0)
	AudioPrefs.apply(bus, level)
	_unsaved[bus] = level
	save_soon()
	if _gap_left > 0.0:
		_owed_sound = bus
	else:
		_play_test_sound(bus)


func _save() -> void:
	if not _unsaved.is_empty():
		AudioPrefs.save_levels(_unsaved, prefs_path)
		_unsaved.clear()


func _play_test_sound(bus: StringName) -> void:
	_owed_sound = &""
	_gap_left = TEST_SOUND_GAP
	if _players[bus].stream == null or not is_visible_in_tree():
		return
	_players[bus].play()
	test_sound_started.emit(bus)


func _percent(number: float) -> String:
	if number <= 0.0:
		return "Off"
	return "%d%%" % roundi(number)
