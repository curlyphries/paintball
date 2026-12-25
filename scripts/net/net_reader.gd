class_name NetReader
extends RefCounted
## Reads values out of an incoming message without trusting any of them. The first value
## that is missing, the wrong type or out of range turns `ok` off and says why in `problem`.

## Nothing in a match is further out than this, so anything beyond it is a broken message.
const MAX_HORIZONTAL := 500.0
const MAX_VERTICAL := 200.0
const MAX_ID := 100000
## How far from length 1 a direction may be after its trip through JSON.
const DIRECTION_SLACK := 0.02
const MAX_TEXT := 64

var ok: bool = true
var problem: String = ""

var _data: Dictionary


func _init(data: Dictionary) -> void:
	_data = data


func fail(why: String) -> void:
	if ok:
		ok = false
		problem = why


## A finite number between low and high.
func number(key: String, low: float, high: float) -> float:
	return _number(_data.get(key), key, low, high)


## A whole number between low and high. JSON has no integers, so 3.0 counts and 3.5 doesn't.
func whole(key: String, low: int, high: int) -> int:
	return _whole(_data.get(key), key, low, high)


## A combatant id.
func id(key: String) -> int:
	return _whole(_data.get(key), key, 0, MAX_ID)


func flag(key: String) -> bool:
	var value: Variant = _data.get(key)
	if value is bool:
		return value
	fail("%s is not true or false" % key)
	return false


## A short piece of text.
func text(key: String, max_length: int = MAX_TEXT) -> String:
	return _text(_data.get(key), key, max_length)


## A point inside the generous box every map fits in.
func position(key: String) -> Vector3:
	return _position(_data.get(key), key)


func angle(key: String) -> float:
	return wrapf(_number(_data.get(key), key, -1000.0, 1000.0), -PI, PI)


## A list no longer than max_size. Longer means somebody is sending rubbish.
func list(key: String, max_size: int) -> Array:
	var value: Variant = _data.get(key)
	if not value is Array:
		fail("%s is not a list" % key)
		return []
	var items: Array = value
	if items.size() > max_size:
		fail("%s has %d entries, the most allowed is %d" % [key, items.size(), max_size])
		return []
	return items


func table(key: String, max_size: int) -> Dictionary:
	var value: Variant = _data.get(key)
	if not value is Dictionary:
		fail("%s is not a table" % key)
		return {}
	var entries: Dictionary = value
	if entries.size() > max_size:
		fail("%s has %d entries, the most allowed is %d" % [key, entries.size(), max_size])
		return {}
	return entries


## Unit vectors packed flat as x, y, z, x, y, z. At most max_count of them.
func directions(key: String, max_count: int) -> PackedVector3Array:
	return directions_from(_data.get(key), key, max_count)


## The same checks for values that are not under a key: one entry of a list, say.
func number_from(value: Variant, what: String, low: float, high: float) -> float:
	return _number(value, what, low, high)


func whole_from(value: Variant, what: String, low: int, high: int) -> int:
	return _whole(value, what, low, high)


func id_from(value: Variant, what: String) -> int:
	return _whole(value, what, 0, MAX_ID)


func text_from(value: Variant, what: String, max_length: int = MAX_TEXT) -> String:
	return _text(value, what, max_length)


func angle_from(value: Variant, what: String) -> float:
	return wrapf(_number(value, what, -1000.0, 1000.0), -PI, PI)


func position_from(x: Variant, y: Variant, z: Variant, what: String) -> Vector3:
	return Vector3(
		_number(x, what, -MAX_HORIZONTAL, MAX_HORIZONTAL),
		_number(y, what, -MAX_VERTICAL, MAX_VERTICAL),
		_number(z, what, -MAX_HORIZONTAL, MAX_HORIZONTAL)
	)


## An entry of a list that must itself be a list of exactly `size` values.
func row_from(value: Variant, what: String, size: int) -> Array:
	if value is Array and (value as Array).size() == size:
		return value
	fail("%s is not a row of %d values" % [what, size])
	var blank: Array = []
	blank.resize(size)
	return blank


func directions_from(value: Variant, what: String, max_count: int) -> PackedVector3Array:
	var result := PackedVector3Array()
	if not value is Array:
		fail("%s is not a list" % what)
		return result
	var flat: Array = value
	if flat.is_empty() or flat.size() % 3 != 0 or flat.size() > max_count * 3:
		fail("%s holds %d numbers, not 1 to %d directions" % [what, flat.size(), max_count])
		return result
	for index: int in range(0, flat.size(), 3):
		var direction := Vector3(
			_number(flat[index], what, -1.5, 1.5),
			_number(flat[index + 1], what, -1.5, 1.5),
			_number(flat[index + 2], what, -1.5, 1.5)
		)
		if absf(direction.length() - 1.0) > DIRECTION_SLACK:
			fail("%s has a direction that is not length 1" % what)
			return PackedVector3Array()
		result.append(direction.normalized())
	return result


func _number(value: Variant, what: String, low: float, high: float) -> float:
	if not (value is float or value is int):
		fail("%s is not a number" % what)
		return 0.0
	var as_float: float = value
	if not is_finite(as_float):
		fail("%s is not finite" % what)
		return 0.0
	if as_float < low or as_float > high:
		fail("%s is out of range" % what)
		return 0.0
	return as_float


func _whole(value: Variant, what: String, low: int, high: int) -> int:
	var as_float: float = _number(value, what, float(low), float(high))
	if as_float != floorf(as_float):
		fail("%s is not a whole number" % what)
		return 0
	return int(as_float)


func _text(value: Variant, what: String, max_length: int) -> String:
	if not (value is String or value is StringName):
		fail("%s is not text" % what)
		return ""
	var as_text: String = str(value)
	if as_text.length() > max_length:
		fail("%s is longer than %d characters" % [what, max_length])
		return ""
	return as_text


func _position(value: Variant, what: String) -> Vector3:
	var row: Array = row_from(value, what, 3)
	return position_from(row[0], row[1], row[2], what)
