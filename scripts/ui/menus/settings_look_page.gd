class_name SettingsLookPage
extends SettingsPage
## The Aiming tab: how fast and how smoothly the view turns. Speeds are shown as a
## percentage of what the game ships with, and the shipped value is marked "(default)".

const DEFAULT_MARK := " (default)"
const NUMBER_WIDTH := 150.0
const CURVES: Array[float] = [1.0, 1.5, 2.0, 3.0]
const CURVE_LABELS: PackedStringArray = ["Even", "Gentle", "Fine aim", "Extra fine"]
const CURVE_HINTS: PackedStringArray = [
	"The view turns in step with the stick, all the way across.",
	"A little finer near the middle of the stick.",
	"Small pushes aim finely, a full push turns fast.",
	"Very fine near the middle. It takes a firm push to turn quickly.",
]
const OFF_ON: PackedStringArray = ["Off", "On"]
const MOUSE_HINT := "How far the view turns when you move the mouse."
const STICK_X_HINT := "How fast the view turns sideways with the right stick pushed all the way."
const STICK_Y_HINT := "How fast the view tilts up and down with the right stick pushed all the way."
const DEAD_ZONE_HINT := (
	"How far the stick must move before it counts. " + "Raise it if the view drifts by itself."
)
## Each pair is the explanation for Off, then for On.
const INVERT_HINTS: PackedStringArray = [
	"Push the right stick up to look up.",
	"Push the right stick up to look down, like flying a plane.",
]
const SLOWDOWN_HINTS: PackedStringArray = [
	"The stick turns at the same speed all the time.",
	"The stick slows a little while your crosshair is on an opponent. It never aims for you.",
]
const RUMBLE_HINTS: PackedStringArray = [
	"The controller stays still.",
	"A tick when you fire, a buzz when you're tagged. Desktop game only.",
]
const ZOOM_HINT := "How fast the stick turns the view while you are zoomed in, next to normal."
## Lowest, highest and step, in percent, for the speeds shown against the shipped speed.
const MOUSE_SPAN := Vector3(10.0, 300.0, 10.0)
const STICK_SPAN := Vector3(25.0, 250.0, 5.0)

## The file the aiming values are kept in. Tests point it somewhere else.
var prefs_path: String = InputPrefs.PATH

var _look: LookSettings
## The values the game ships with, read once. They place the "(default)" mark.
var _shipped: LookSettings
var _sliders: Dictionary[StringName, MenuSliderRow] = {}
var _scales: Dictionary[StringName, float] = {}
var _toggles: Dictionary[StringName, MenuOptionRow] = {}
var _curve_row: MenuOptionRow


func _init() -> void:
	super()
	_shipped = _load_shipped()
	add_heading("MOUSE")
	_relative_slider(&"mouse_sensitivity", "Mouse speed", MOUSE_HINT, MOUSE_SPAN)
	add_heading("CONTROLLER")
	_relative_slider(
		&"stick_sensitivity_x", "Stick speed, left and right", STICK_X_HINT, STICK_SPAN
	)
	_relative_slider(&"stick_sensitivity_y", "Stick speed, up and down", STICK_Y_HINT, STICK_SPAN)
	_slider(
		&"stick_dead_zone",
		"Ignore small stick movement",
		DEAD_ZONE_HINT,
		Vector3(0.0, 40.0, 1.0),
		0.01
	)
	_slider(
		&"zoom_multiplier", "Stick speed while zoomed", ZOOM_HINT, Vector3(20.0, 100.0, 5.0), 0.01
	)
	_curve_row = MenuOptionRow.new()
	_curve_row.set_title("Stick feel")
	_curve_row.selection_changed.connect(_on_curve_picked)
	add_line(_curve_row)
	_toggle(&"invert_y", "Flip stick up and down", INVERT_HINTS)
	_toggle(&"aim_slowdown_enabled", "Slow the stick on a target", SLOWDOWN_HINTS)
	_toggle(&"rumble_enabled", "Controller rumble", RUMBLE_HINTS)


func tab_title() -> String:
	return "Aiming"


func refresh() -> void:
	_look = InputPrefs.look_settings(prefs_path)
	for field: StringName in _sliders:
		_sliders[field].set_quietly(float(_look.get(field)) / _scales[field])
	for field: StringName in _toggles:
		var shipped_on: bool = bool(_shipped.get(field))
		_toggles[field].set_choices(
			_marked(OFF_ON, 1 if shipped_on else 0),
			_toggle_hints(field),
			1 if bool(_look.get(field)) else 0
		)
	_curve_row.set_choices(
		_marked(CURVE_LABELS, _nearest_curve(_shipped.stick_curve)),
		CURVE_HINTS,
		_nearest_curve(_look.stick_curve)
	)


func footer_actions() -> PackedStringArray:
	return ["Reset aiming"]


## Puts the aiming values back to what the game ships with. Keys and buttons are left alone.
func run_footer_action(_index: int) -> void:
	for field: StringName in InputPrefs.LOOK_FIELDS:
		_look.set(field, _shipped.get(field))
	save_soon()
	save_now()
	refresh()
	status_changed.emit("Aiming is back to how the game shipped.")


func _load_shipped() -> LookSettings:
	var fresh: LookSettings = (
		ResourceLoader.load(InputPrefs.LOOK_SETTINGS_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
		as LookSettings
	)
	return fresh if fresh != null else LookSettings.new()


## A slider that shows the value as a percentage of the shipped one: 100% is the default.
func _relative_slider(field: StringName, title: String, hint: String, span: Vector3) -> void:
	_slider(field, title, hint, span, float(_shipped.get(field)) / 100.0)


## `span` is lowest, highest and step on the slider. The saved value is the slider times `unit`.
func _slider(field: StringName, title: String, hint: String, span: Vector3, unit: float) -> void:
	var row := MenuSliderRow.new()
	row.set_title(title)
	row.set_hint(hint)
	row.set_number_width(NUMBER_WIDTH)
	_scales[field] = unit
	row.configure(span.x, span.y, span.z, span.x, _percent.bind(field))
	row.value_changed.connect(_on_slider_changed.bind(field))
	_sliders[field] = row
	add_line(row)


func _toggle(field: StringName, title: String, hints: PackedStringArray) -> void:
	var row := MenuOptionRow.new()
	row.set_title(title)
	row.set_meta(&"hints", hints)
	row.selection_changed.connect(_on_toggle_picked.bind(field))
	_toggles[field] = row
	add_line(row)


func _toggle_hints(field: StringName) -> PackedStringArray:
	return _toggles[field].get_meta(&"hints") as PackedStringArray


## The labels with "(default)" added to the one the game ships with.
func _marked(labels: PackedStringArray, shipped_index: int) -> PackedStringArray:
	var marked: PackedStringArray = labels.duplicate()
	marked[shipped_index] += DEFAULT_MARK
	return marked


func _on_slider_changed(number: float, field: StringName) -> void:
	_look.set(field, number * _scales[field])
	_changed()


func _on_toggle_picked(index: int, field: StringName) -> void:
	_look.set(field, index == 1)
	_changed()


func _on_curve_picked(index: int) -> void:
	_look.stick_curve = CURVES[index]
	_changed()


## The value is already in use: `_look` is the object the match reads. Only the file waits.
func _changed() -> void:
	save_soon()
	status_changed.emit("")


func _save() -> void:
	InputPrefs.save(prefs_path)


func _nearest_curve(curve: float) -> int:
	var best: int = 0
	for index: int in CURVES.size():
		if absf(CURVES[index] - curve) < absf(CURVES[best] - curve):
			best = index
	return best


## "100% (default)" when the slider sits on the shipped value, the bare percentage otherwise.
func _percent(number: float, field: StringName) -> String:
	var shipped: float = float(_shipped.get(field)) / _scales[field]
	var mark: String = DEFAULT_MARK if is_equal_approx(roundf(number), roundf(shipped)) else ""
	return "%d%%%s" % [roundi(number), mark]
