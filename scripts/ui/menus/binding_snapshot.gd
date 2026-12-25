class_name BindingSnapshot
extends RefCounted
## Every action's keys and controller buttons at one moment, so a change can be undone.

## What each slot held. A slot is one action's keys, or its controller buttons.
var _slots: Dictionary[String, Array] = {}


## The bindings as they are right now.
static func take() -> BindingSnapshot:
	var snapshot := BindingSnapshot.new()
	for action: StringName in InputRemap.actions():
		for pad: bool in [false, true]:
			snapshot._slots[_slot(action, pad)] = InputRemap.slot_events(action, pad)
	return snapshot


## Puts every binding back to what it was when this was taken. Saves nothing.
func restore() -> void:
	for action: StringName in InputRemap.actions():
		for pad: bool in [false, true]:
			if _changed(action, pad):
				InputRemap.set_slot(action, pad, _then(action, pad))


## The actions whose key or button is different now, in display order.
func changed_actions() -> Array[StringName]:
	var changed: Array[StringName] = []
	for action: StringName in InputRemap.actions():
		if _changed(action, false) or _changed(action, true):
			changed.append(action)
	return changed


func _then(action: StringName, pad: bool) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	events.assign(_slots.get(_slot(action, pad), []))
	return events


func _changed(action: StringName, pad: bool) -> bool:
	var then: Array[InputEvent] = _then(action, pad)
	var now: Array[InputEvent] = InputRemap.slot_events(action, pad)
	if then.size() != now.size():
		return true
	for index: int in then.size():
		if not InputRemap.same_input(then[index], now[index]):
			return true
	return false


static func _slot(action: StringName, pad: bool) -> String:
	return "%s/%s" % [action, "pad" if pad else "key"]
