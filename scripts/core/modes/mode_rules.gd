class_name ModeRules
extends RefCounted
## Base class for a game mode. A mode answers questions about scoring and winning.
## It owns no nodes and never touches the scene tree.

## Returned by round_result() and match_result() while play continues.
const UNDECIDED := -1
## Returned when the round or match ended level.
const TIE := ScoreKeeper.TIE

var config: ModeConfig
var roster: TeamRoster
var scores: ScoreKeeper
var _clock_expired: bool = false


func setup(p_config: ModeConfig, p_roster: TeamRoster, p_scores: ScoreKeeper) -> void:
	config = p_config
	roster = p_roster
	scores = p_scores
	_clock_expired = false
	scores.reset(roster.team_ids())


func respawn_policy() -> ModeConfig.RespawnPolicy:
	return config.respawn_policy


## True if a paintball from shooter_id should take victim_id out.
func can_tag(victim_id: int, shooter_id: int) -> bool:
	if victim_id == shooter_id:
		return false
	if roster.are_teammates(victim_id, shooter_id):
		return config.friendly_fire
	return true


## Called at the start of every round with everyone who is in play.
func on_round_started(_in_play_ids: Array[int]) -> void:
	pass


## Called once for every tag that counted. marker_key is the marker the paintball came
## from, or an empty name when nobody knows.
func on_tagged(_victim_id: int, _shooter_id: int, _marker_key: StringName = &"") -> void:
	pass


func on_clock_expired() -> void:
	_clock_expired = true


## Winner team id, TIE, or UNDECIDED. Only round-based modes ever decide a round.
func round_result() -> int:
	return UNDECIDED


## Winner team id, TIE, or UNDECIDED.
func match_result() -> int:
	return UNDECIDED


## The role key for the Nth bot on a team.
func role_for_slot(slot_index: int) -> StringName:
	if config.bot_role_mix.is_empty():
		return &"roamer"
	return config.bot_role_mix[posmod(slot_index, config.bot_role_mix.size())]


func _result_from_scores() -> int:
	if config.score_to_win > 0 and scores.top_team_points() >= config.score_to_win:
		return scores.leader()
	if _clock_expired:
		return scores.leader()
	return UNDECIDED
