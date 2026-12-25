class_name EliminationRules
extends ModeRules
## Round-based: nobody comes back until the next round. The last team standing takes the
## round (or the bigger side when the round clock runs out) and the first team to
## rounds_to_win takes the match.

var _alive: Dictionary[int, bool] = {}
var _round_result: int = UNDECIDED


func respawn_policy() -> ModeConfig.RespawnPolicy:
	return ModeConfig.RespawnPolicy.NONE


func on_round_started(in_play_ids: Array[int]) -> void:
	_alive.clear()
	_round_result = UNDECIDED
	for id: int in in_play_ids:
		_alive[id] = true
	var standing: Array[int] = _teams_standing()
	if standing.size() == 1:
		_round_result = standing[0]
		scores.add_team_points(standing[0], 1)


func on_tagged(victim_id: int, shooter_id: int, _marker_key: StringName = &"") -> void:
	if _round_result != UNDECIDED or not _alive.has(victim_id):
		return
	_alive.erase(victim_id)
	if roster.are_enemies(victim_id, shooter_id):
		scores.add_personal(shooter_id, 1)
	var standing: Array[int] = _teams_standing()
	if standing.size() > 1:
		return
	if standing.is_empty():
		_round_result = TIE
	else:
		_round_result = standing[0]
		scores.add_team_points(standing[0], 1)


func round_result() -> int:
	return _round_result


func match_result() -> int:
	if scores.top_team_points() >= config.rounds_to_win:
		return scores.leader()
	return UNDECIDED


## In this mode the clock times a round, not the match. When it runs out the side with
## more players left takes the round, and level numbers are a tie.
func on_clock_expired() -> void:
	if _round_result != UNDECIDED:
		return
	var left: Dictionary[int, int] = {}
	for id: int in _alive:
		var team_id: int = roster.team_of(id)
		left[team_id] = left.get(team_id, 0) + 1
	var best_team: int = TIE
	var best_count: int = -1
	for team_id: int in left:
		if left[team_id] > best_count:
			best_count = left[team_id]
			best_team = team_id
		elif left[team_id] == best_count:
			best_team = TIE
	_round_result = best_team
	if best_team != TIE:
		scores.add_team_points(best_team, 1)


## Ids still in play this round.
func alive_ids() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(_alive.keys())
	ids.sort()
	return ids


func _teams_standing() -> Array[int]:
	var teams: Array[int] = []
	for id: int in _alive:
		var team_id: int = roster.team_of(id)
		if not teams.has(team_id):
			teams.append(team_id)
	return teams
