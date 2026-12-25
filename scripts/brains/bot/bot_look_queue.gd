class_name BotLookQueue
extends RefCounted
## Decides which enemies a bot ray-tests on each look. Rays cost time, so only a few
## enemies are tested at once: the ones the bot is told to check first, then the rest
## in turn, so nobody in view goes unchecked for long.

## Somebody new to the list counts as having waited this many looks, so they are
## tested before anyone who has just had a turn.
const NEWCOMER_WAIT := 4

## Looks each enemy id has gone without a ray test.
var _waited: Dictionary[int, int] = {}


func reset() -> void:
	_waited.clear()


## Up to limit of the candidates to ray-test on this look. Ids in first_ids go first,
## in that order, but one place is always kept for the rest to take turns in, so
## nobody is starved. The rest are whoever has waited longest, nearest first on a tie
## (candidates must come nearest first).
func pick(candidates: Array[Combatant], first_ids: Array[int], limit: int) -> Array[Combatant]:
	var picked: Array[Combatant] = []
	for id: int in first_ids:
		for enemy: Combatant in candidates:
			if enemy.id == id and picked.size() < limit - 1 and not picked.has(enemy):
				picked.append(enemy)
	while picked.size() < mini(limit, candidates.size()):
		picked.append(_longest_waiting(candidates, picked))
	_note(candidates, picked)
	return picked


func _longest_waiting(candidates: Array[Combatant], picked: Array[Combatant]) -> Combatant:
	var best: Combatant = null
	var best_wait: int = -1
	for enemy: Combatant in candidates:
		var wait: int = _waited.get(enemy.id, NEWCOMER_WAIT)
		if wait > best_wait and not picked.has(enemy):
			best_wait = wait
			best = enemy
	return best


func _note(candidates: Array[Combatant], picked: Array[Combatant]) -> void:
	var waited: Dictionary[int, int] = {}
	for enemy: Combatant in candidates:
		waited[enemy.id] = 0 if picked.has(enemy) else _waited.get(enemy.id, 0) + 1
	# Anyone who left the list starts again when they come back.
	_waited = waited
