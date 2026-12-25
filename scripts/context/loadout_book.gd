class_name LoadoutBook
extends RefCounted
## Which markers each combatant brings into its next life: one main marker picked from
## the ones it may use, plus the backup. Bodies read this whenever they are placed.

var _events: MatchEvents
## Combatant id to the main markers it may pick from.
var _options: Dictionary[int, Array] = {}
## Combatant id to the markers it always carries after the main one.
var _extras: Dictionary[int, Array] = {}
var _picked: Dictionary[int, int] = {}


func setup(events: MatchEvents) -> void:
	_events = events


## Gives a combatant its choices. options are main markers, extras ride along in the later slots.
func offer(
	id: int, options: Array[WeaponDef], extras: Array[WeaponDef], start_key: StringName = &""
) -> void:
	_options[id] = options.duplicate()
	_extras[id] = extras.duplicate()
	_picked[id] = 0
	for index: int in options.size():
		if options[index].key == start_key:
			_picked[id] = index
	_tell(id)


func forget(id: int) -> void:
	_options.erase(id)
	_extras.erase(id)
	_picked.erase(id)


func has_choices(id: int) -> bool:
	return _options.has(id)


## The main markers a combatant may pick from. Empty for somebody this machine knows nothing about.
func options_for(id: int) -> Array[WeaponDef]:
	var result: Array[WeaponDef] = []
	result.assign(_options.get(id, []))
	return result


func picked_index(id: int) -> int:
	return _picked.get(id, 0)


## The main marker a combatant will bring next, or null.
func picked(id: int) -> WeaponDef:
	var options: Array[WeaponDef] = options_for(id)
	return options[picked_index(id)] if not options.is_empty() else null


## Everything a combatant carries next life, main marker first. Empty if it has no choices here.
func defs_for(id: int) -> Array[WeaponDef]:
	var result: Array[WeaponDef] = []
	var main: WeaponDef = picked(id)
	if main == null:
		return result
	result.append(main)
	for extra: WeaponDef in _extras.get(id, []):
		if extra.key != main.key:
			result.append(extra)
	return result


## Picks a main marker by its place in the list. False if there is no such place.
func choose(id: int, index: int) -> bool:
	var count: int = options_for(id).size()
	if index < 0 or index >= count:
		return false
	if _picked.get(id, 0) != index:
		_picked[id] = index
		_tell(id)
	return true


## Steps to the next or previous main marker, wrapping around.
func step(id: int, by: int) -> void:
	var count: int = options_for(id).size()
	if count > 1:
		choose(id, posmod(picked_index(id) + by, count))


func _tell(id: int) -> void:
	if _events != null:
		_events.loadout_chosen.emit(id)
