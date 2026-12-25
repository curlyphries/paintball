class_name FfaRules
extends ModeRules
## Free-for-all: everyone is a team of one. Most tags when the clock ends wins.


func can_tag(victim_id: int, shooter_id: int) -> bool:
	return victim_id != shooter_id


func on_tagged(victim_id: int, shooter_id: int, _marker_key: StringName = &"") -> void:
	if victim_id == shooter_id or not roster.has_member(shooter_id):
		return
	scores.add_team_points(roster.team_of(shooter_id), 1)
	scores.add_personal(shooter_id, 1)


func match_result() -> int:
	return _result_from_scores()
