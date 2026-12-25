class_name RosterBuilder
extends RefCounted
## Builds a TeamRoster for a match: places humans, then fills the gaps with bots.

const BOT_NAMES: Array[String] = [
	"Splat",
	"Dodge",
	"Hopper",
	"Barrel",
	"Bunker",
	"Tank",
	"Chrono",
	"Pod",
	"Squeegee",
	"Ramp",
	"Snake",
	"Dorito",
	"Mask",
	"Pump",
	"Loader",
	"Ref",
]


## humans maps a combatant id to {"name": String, "team": int}. A team of
## TeamRoster.NO_TEAM means "put me wherever is smallest".
static func build(
	config: ModeConfig,
	team_defs: Array[TeamDef],
	humans: Dictionary[int, Dictionary],
	fill_bots: bool
) -> TeamRoster:
	if config.is_team_mode():
		return _build_teams(config, team_defs, humans, fill_bots)
	return _build_free_for_all(config, humans, fill_bots)


static func _build_teams(
	config: ModeConfig,
	team_defs: Array[TeamDef],
	humans: Dictionary[int, Dictionary],
	fill_bots: bool
) -> TeamRoster:
	var roster := TeamRoster.new()
	for team_id: int in config.team_count:
		var def: TeamDef = team_defs[team_id % team_defs.size()]
		roster.add_team(team_id, def.display_name, def.color)

	var human_ids: Array[int] = []
	human_ids.assign(humans.keys())
	human_ids.sort()
	# Humans who picked a side go first so the undecided ones can balance around them.
	for id: int in human_ids:
		var wanted: int = int(humans[id].get("team", TeamRoster.NO_TEAM))
		if wanted >= 0 and wanted < config.team_count:
			roster.add_member(id, wanted, false, str(humans[id].get("name", "Player")))
	for id: int in human_ids:
		if not roster.has_member(id):
			roster.add_member(
				id, _smallest_team(roster), false, str(humans[id].get("name", "Player"))
			)

	if fill_bots:
		var next_bot: int = TeamRoster.FIRST_BOT_ID
		for team_id: int in roster.team_ids():
			while roster.members(team_id).size() < config.team_size:
				roster.add_member(next_bot, team_id, true, bot_name(next_bot))
				next_bot += 1
	return roster


static func _build_free_for_all(
	config: ModeConfig, humans: Dictionary[int, Dictionary], fill_bots: bool
) -> TeamRoster:
	var roster := TeamRoster.new()
	var human_ids: Array[int] = []
	human_ids.assign(humans.keys())
	human_ids.sort()
	# Everyone is a team of one, and the team id is their own id.
	for id: int in human_ids:
		var display_name: String = str(humans[id].get("name", "Player"))
		roster.add_team(id, display_name, Color.from_hsv(fmod(id * 0.137, 1.0), 0.75, 0.95))
		roster.add_member(id, id, false, display_name)
	if fill_bots:
		var total: int = maxi(config.team_size * 2, 2)
		var next_bot: int = TeamRoster.FIRST_BOT_ID
		while roster.all_members().size() < total:
			roster.add_team(
				next_bot,
				bot_name(next_bot),
				Color.from_hsv(fmod(next_bot * 0.137, 1.0), 0.75, 0.95)
			)
			roster.add_member(next_bot, next_bot, true, bot_name(next_bot))
			next_bot += 1
	return roster


static func bot_name(bot_id: int) -> String:
	var index: int = bot_id - TeamRoster.FIRST_BOT_ID
	return BOT_NAMES[posmod(index, BOT_NAMES.size())]


static func _smallest_team(roster: TeamRoster) -> int:
	var best_team: int = 0
	var best_size: int = 1 << 30
	for team_id: int in roster.team_ids():
		var size: int = roster.members(team_id).size()
		if size < best_size:
			best_size = size
			best_team = team_id
	return best_team
