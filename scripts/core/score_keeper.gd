class_name ScoreKeeper
extends RefCounted
## Team points and personal tags for one match. Pure data.

signal changed

## Returned by leader() when two or more teams share the top score.
const TIE := -2

var _team_points: Dictionary[int, int] = {}
var _personal: Dictionary[int, int] = {}


func reset(team_ids: Array[int]) -> void:
	_team_points.clear()
	_personal.clear()
	for team_id: int in team_ids:
		_team_points[team_id] = 0
	changed.emit()


func add_team_points(team_id: int, points: int) -> void:
	_team_points[team_id] = _team_points.get(team_id, 0) + points
	changed.emit()


func add_personal(combatant_id: int, points: int) -> void:
	_personal[combatant_id] = _personal.get(combatant_id, 0) + points
	changed.emit()


func team_points(team_id: int) -> int:
	return _team_points.get(team_id, 0)


func personal(combatant_id: int) -> int:
	return _personal.get(combatant_id, 0)


func top_team_points() -> int:
	var best: int = 0
	for team_id: int in _team_points:
		best = maxi(best, _team_points[team_id])
	return best


## The team with the most points, or TIE.
func leader() -> int:
	var best_team: int = TIE
	var best_points: int = -1
	var shared: bool = false
	for team_id: int in _team_points:
		var points: int = _team_points[team_id]
		if points > best_points:
			best_points = points
			best_team = team_id
			shared = false
		elif points == best_points:
			shared = true
	return TIE if shared else best_team


func snapshot() -> Dictionary:
	return {"teams": _team_points.duplicate(), "personal": _personal.duplicate()}


func apply_snapshot(data: Dictionary) -> void:
	var teams: Dictionary = data.get("teams", {})
	var personal_data: Dictionary = data.get("personal", {})
	_team_points.clear()
	_personal.clear()
	for key: Variant in teams:
		_team_points[int(key)] = int(teams[key])
	for key: Variant in personal_data:
		_personal[int(key)] = int(personal_data[key])
	changed.emit()
