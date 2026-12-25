class_name CombatantRegistry
extends RefCounted
## Looks up the bodies in a match by id.

var _by_id: Dictionary[int, Combatant] = {}


func add(combatant: Combatant) -> void:
	_by_id[combatant.id] = combatant


func find(id: int) -> Combatant:
	if not _by_id.has(id):
		return null
	if not is_instance_valid(_by_id[id]):
		_by_id.erase(id)
		return null
	return _by_id[id]


func all() -> Array[Combatant]:
	var result: Array[Combatant] = []
	for id: int in _by_id:
		if is_instance_valid(_by_id[id]):
			result.append(_by_id[id])
	return result


func in_play() -> Array[Combatant]:
	var result: Array[Combatant] = []
	for combatant: Combatant in all():
		if combatant.is_in_play():
			result.append(combatant)
	return result


func in_play_ids() -> Array[int]:
	var ids: Array[int] = []
	for combatant: Combatant in in_play():
		ids.append(combatant.id)
	return ids


func on_team(team_id: int) -> Array[Combatant]:
	var result: Array[Combatant] = []
	for combatant: Combatant in all():
		if combatant.team_id == team_id:
			result.append(combatant)
	return result


## Everyone in play who is not on team_id.
func enemies_of_team(team_id: int) -> Array[Combatant]:
	var result: Array[Combatant] = []
	for combatant: Combatant in in_play():
		if combatant.team_id != team_id:
			result.append(combatant)
	return result


func clear() -> void:
	_by_id.clear()
