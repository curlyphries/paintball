class_name MenuSliderRow
extends MenuRow
## A menu line that sets a number with left and right, or by dragging.

signal value_changed(value: float)
## The player let go of the slider after dragging it.
signal drag_finished

const SLIDER_WIDTH := 220.0
const NUMBER_WIDTH := 64.0

var _slider: HSlider
var _number: Label
## Turns the number into the words shown next to the slider. Takes a float, returns a String.
var _format: Callable = Callable()
var _quiet: bool = false


func _init() -> void:
	super()
	_slider = HSlider.new()
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.custom_minimum_size.x = SLIDER_WIDTH
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.value_changed.connect(_on_slider_changed)
	_slider.drag_ended.connect(_on_drag_ended)
	_value_box.add_child(_slider)
	_number = Label.new()
	_number.theme_type_variation = &"RowValue"
	_number.custom_minimum_size.x = NUMBER_WIDTH
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_value_box.add_child(_number)


## Sets the range and the starting value without telling anyone.
func configure(low: float, high: float, step_size: float, start: float, format: Callable) -> void:
	_format = format
	_quiet = true
	_slider.min_value = low
	_slider.max_value = high
	_slider.step = step_size
	_slider.value = start
	_quiet = false
	_refresh_number()


## Makes room for longer words next to the slider, such as "100% (default)".
func set_number_width(width: float) -> void:
	_number.custom_minimum_size.x = width


func current() -> float:
	return _slider.value


## Moves the slider without telling anyone.
func set_quietly(number: float) -> void:
	_quiet = true
	_slider.value = number
	_quiet = false
	_refresh_number()


func value_text() -> String:
	return _number.text


func step(direction: int) -> void:
	_slider.value += _slider.step * float(direction)


func activate() -> void:
	pass


func _on_slider_changed(number: float) -> void:
	_refresh_number()
	if not _quiet:
		value_changed.emit(number)


func _on_drag_ended(_changed: bool) -> void:
	drag_finished.emit()


func _refresh_number() -> void:
	if _format.is_valid():
		_number.text = str(_format.call(_slider.value))
	else:
		_number.text = str(_slider.value)
