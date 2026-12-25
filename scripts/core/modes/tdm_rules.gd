class_name TdmRules
extends ModeRules
## Team Deathmatch: a tag is a point for the shooter's team. First to the target
## wins, or the leader when the clock runs out. Level scores are a tie.


func on_tagged(victim_id: int, shooter_id: int, _marker_key: StringName = &"") -> void:
	if not roster.are_enemies(victim_id, shooter_id):
		return
	scores.add_team_points(roster.team_of(shooter_id), 1)
	scores.add_personal(shooter_id, 1)


func match_result() -> int:
	return _result_from_scores()
