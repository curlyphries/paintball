class_name ModeConfig
extends Resource
## The rules of one game mode as plain numbers. scripts/core/modes/ reads these.

enum Kind { TEAM_DEATHMATCH, ELIMINATION, FREE_FOR_ALL }
## TIMED: a tagged body comes back after respawn_seconds. NONE: it stays out until the
## next round.
enum RespawnPolicy { TIMED, NONE }

@export var key: StringName = &"tdm"
@export var display_name: String = "Team Deathmatch"
## What the mode is about, for the card at the start of a match. No numbers in here: a
## host can pick the score, the length and the rounds, so the card adds what wins it from
## the match as it will be played.
@export_multiline var description: String = ""
@export var kind: Kind = Kind.TEAM_DEATHMATCH

@export_group("Teams")
## Two for team modes. Ignored by free-for-all, where everyone is their own team.
@export var team_count: int = 2
@export var team_size: int = 5
@export var friendly_fire: bool = false

@export_group("Winning")
## Points a team needs to win. 0 means only the clock ends the match.
@export var score_to_win: int = 10
## 0 means no clock.
@export var time_limit_seconds: int = 300
## Only used by round-based modes.
@export var rounds_to_win: int = 3
## Round-based modes: seconds before a round is called for whoever has more players left.
## 0 means a round only ends when one side is wiped out.
@export var round_seconds: int = 0

@export_group("Respawn")
@export var respawn_policy: RespawnPolicy = RespawnPolicy.TIMED
## Seconds a tagged body is out before it may come back. Used when respawn_policy is TIMED.
@export var respawn_seconds: float = 3.0
## Once this machine's player could come back in, they are held ready for up to this long
## to pick a marker. The jump button puts them in at once. 0 means no hold.
@export var return_hold_seconds: float = 10.0

@export_group("Flow")
@export var countdown_seconds: float = 3.0
@export var round_over_seconds: float = 2.0
@export var paint_persists: bool = true

@export_group("Bots")
## Role keys handed out in order as a team fills up. Loops if the team is bigger.
@export
var bot_role_mix: Array[StringName] = [&"roamer", &"defender", &"roamer", &"flanker", &"roamer"]


func is_team_mode() -> bool:
	return kind != Kind.FREE_FOR_ALL


func uses_rounds() -> bool:
	return kind == Kind.ELIMINATION


## True where "when you're tagged" is a real choice: a tagged body comes back, and its
## team has a base of its own it could come back at.
func asks_where_to_come_back() -> bool:
	return respawn_policy == RespawnPolicy.TIMED and is_team_mode()
