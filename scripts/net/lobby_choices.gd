class_name LobbyChoices
extends RefCounted
## The host's choices (mode, map, team size, bot difficulty, match length, score to win,
## how a tagged player comes back) as lists a screen can show: the labels for each, which
## one is picked, and what picking another one changes.

const MODE := &"mode"
const MAP := &"map"
const SIZE := &"size"
const BOTS := &"bots"
const LENGTH := &"length"
const SCORE := &"score"
const TAGGED := &"tagged"
const KEYS: Array[StringName] = [MODE, MAP, SIZE, BOTS, LENGTH, SCORE, TAGGED]
const TITLES: Dictionary[StringName, String] = {
	MODE: "Game mode",
	MAP: "Map",
	SIZE: "Team size",
	BOTS: "Bot difficulty",
	LENGTH: "Match length",
	SCORE: "Score to win",
	# The Play screen's "When you're tagged", cut short: any wider and this row's column
	# takes room from the one beside it, whose hints then need a second line.
	TAGGED: "When tagged",
}
## What the two number rows are called in a mode played in rounds.
const ROUND_TITLES: Dictionary[StringName, String] = {
	LENGTH: "Round length", SCORE: "Rounds to win"
}
## Where a tagged player comes back, for the whole room, in the Play screen's own words
## and in the order of MatchOptions.WhenTagged.
const TAGGED_WORDS: PackedStringArray = ["Come back somewhere new", "Come back at your base"]
## Kept short: a hint has one line beside the row's arrows.
const TAGGED_HINTS: PackedStringArray = ["At a fresh spot", "At your team's base"]
## What the others are told when the host picks the base. The usual way adds nothing: it
## is what every new player gets, and the line is long enough.
const BASE_NOTE := " Tagged players come back at their base."
const USUAL_HINT := "Usual: %s"
## What LobbyRoom holds for "the mode's own" length and score.
const OWN_LENGTH := -1
const OWN_SCORE := 0

var _session: LobbySession
var _rules: RoomChoiceRules = RoomChoiceRules.load_default()


func _init(session: LobbySession) -> void:
	_session = session


## False for a row that would do nothing in the chosen mode, so the screen can leave it out.
func offered(key: StringName) -> bool:
	if key == TAGGED:
		# Only a mode where a tagged player comes back and has a base has anything to choose.
		return _mode().asks_where_to_come_back()
	return key != LENGTH and key != SCORE or _steps(key).size() > 1


func title(key: StringName) -> String:
	var config: ModeConfig = _mode()
	if config.uses_rounds() and ROUND_TITLES.has(key):
		return ROUND_TITLES[key]
	if key == SIZE and not config.is_team_mode():
		return "Players"
	return TITLES[key]


## One line under the title, or "" for a row that needs none.
func hint(key: StringName) -> String:
	match key:
		LENGTH, SCORE:
			return USUAL_HINT % _step_text(key, _own(key)).to_lower()
		TAGGED:
			return TAGGED_HINTS[picked(TAGGED)]
	return ""


## What the host has chosen, for the players who can't change it: the session's own line,
## then the match length and the score to win in the words the host's rows use, and
## "at their base" when that is where tagged players come back. These are the numbers
## the match will run to, also when they are not one of the steps on offer.
func summary() -> String:
	var line: String = _session.summary()
	if not _session.in_step or _session.match_running() or _session.host_quiet():
		return line
	for key: StringName in [LENGTH, SCORE]:
		if offered(key):
			line += " %s: %s." % [title(key), _step_text(key, _in_use(key)).to_lower()]
	if offered(TAGGED) and _session.room.when_tagged == MatchOptions.WhenTagged.AT_BASE:
		line += BASE_NOTE
	return line


func labels(key: StringName) -> PackedStringArray:
	var room: LobbyRoom = _session.room
	var catalog: GameCatalog = _session.catalog
	var result := PackedStringArray()
	match key:
		MODE:
			for config: ModeConfig in catalog.modes:
				result.append(config.display_name)
		MAP:
			for info: MapInfo in room.maps(catalog):
				result.append(info.display_name)
		SIZE:
			for size: int in range(LobbyRoom.MIN_TEAM_SIZE, room.max_team_size(catalog) + 1):
				result.append(_session.size_text(size))
		BOTS:
			for profile: BotProfile in catalog.bot_profiles:
				result.append(profile.display_name)
		LENGTH, SCORE:
			for step: int in _steps(key):
				result.append(_step_text(key, step))
		TAGGED:
			result = TAGGED_WORDS.duplicate()
	return result


## The index of the choice the room has now.
func picked(key: StringName) -> int:
	var room: LobbyRoom = _session.room
	var catalog: GameCatalog = _session.catalog
	var index: int = 0
	match key:
		MODE:
			index = catalog.modes.find(catalog.mode(room.mode_key))
		MAP:
			index = room.maps(catalog).find(catalog.map(room.map_key))
		SIZE:
			index = room.team_size - LobbyRoom.MIN_TEAM_SIZE
		BOTS:
			index = catalog.bot_profiles.find(catalog.bot_profile(room.bot_profile_key))
		LENGTH:
			index = _step_index(key, room.time_limit_seconds, OWN_LENGTH)
		SCORE:
			index = _step_index(key, room.score_to_win, OWN_SCORE)
		TAGGED:
			index = int(room.when_tagged)
	return maxi(index, 0)


## Host only: the choice at index becomes the room's.
func pick(key: StringName, index: int) -> void:
	var catalog: GameCatalog = _session.catalog
	match key:
		MODE:
			# Another mode counts in other things, so both numbers go back to its own.
			_session.edit(
				func(room: LobbyRoom) -> void:
					room.mode_key = catalog.modes[index].key
					room.time_limit_seconds = OWN_LENGTH
					room.score_to_win = OWN_SCORE
			)
		MAP:
			var maps: Array[MapInfo] = _session.room.maps(catalog)
			_session.edit(func(room: LobbyRoom) -> void: room.map_key = maps[index].key)
		SIZE:
			_session.edit(
				func(room: LobbyRoom) -> void: room.team_size = index + LobbyRoom.MIN_TEAM_SIZE
			)
		BOTS:
			_session.edit(
				func(room: LobbyRoom) -> void:
					room.bot_profile_key = catalog.bot_profiles[index].key
			)
		LENGTH, SCORE:
			_pick_step(key, index)
		TAGGED:
			_session.edit(
				func(room: LobbyRoom) -> void: room.when_tagged = index as MatchOptions.WhenTagged
			)


## The room takes the step at index of its length or score row.
func _pick_step(key: StringName, index: int) -> void:
	if key == LENGTH:
		var seconds: int = _picked_step(key, index, OWN_LENGTH)
		_session.edit(func(room: LobbyRoom) -> void: room.time_limit_seconds = seconds)
		return
	var score: int = _picked_step(key, index, OWN_SCORE)
	_session.edit(func(room: LobbyRoom) -> void: room.score_to_win = score)


func _mode() -> ModeConfig:
	return _session.catalog.mode(_session.room.mode_key)


## What the chosen mode counts by itself: seconds for LENGTH, points or rounds for SCORE.
func _own(key: StringName) -> int:
	var config: ModeConfig = _mode()
	if key == LENGTH:
		return config.round_seconds if config.uses_rounds() else config.time_limit_seconds
	return config.rounds_to_win if config.uses_rounds() else config.score_to_win


## The number the match will really use: the room's, or the mode's own when the room
## holds none. Match reads the two numbers the same way.
func _in_use(key: StringName) -> int:
	var room: LobbyRoom = _session.room
	if key == LENGTH:
		return room.time_limit_seconds if room.time_limit_seconds >= 0 else _own(key)
	return room.score_to_win if room.score_to_win > 0 else _own(key)


## Every step on offer for LENGTH (in seconds) or SCORE, smallest first, with the mode's
## own among them. Empty when the chosen mode has no steps for that row.
func _steps(key: StringName) -> PackedInt32Array:
	var mode_key: StringName = _session.room.mode_key
	var steps := PackedInt32Array()
	if key == LENGTH:
		for minutes: int in _rules.lengths_for(mode_key):
			steps.append(minutes * 60)
	else:
		steps = _rules.scores_for(mode_key).duplicate()
	if steps.is_empty():
		return steps
	if not steps.has(_own(key)):
		steps.append(_own(key))
	steps.sort()
	return steps


## Where the room's number sits among the steps, for the host's row. The mode's own
## stands in for `keep`, and for any number that is not a step.
func _step_index(key: StringName, value: int, keep: int) -> int:
	var steps: PackedInt32Array = _steps(key)
	var index: int = steps.find(value) if value != keep else -1
	return index if index >= 0 else steps.find(_own(key))


## The number the room should hold for the step at index: `keep` for the mode's own.
func _picked_step(key: StringName, index: int, keep: int) -> int:
	var step: int = _steps(key)[index]
	return keep if step == _own(key) else step


func _step_text(key: StringName, step: int) -> String:
	if key == LENGTH:
		if step <= 0:
			return "No clock"
		@warning_ignore("integer_division")
		return _count(step / 60, "minute") if step % 60 == 0 else _count(step, "second")
	if step <= 0:
		return "No limit"
	return _count(step, _rules.score_word(_session.room.mode_key))


func _count(number: int, word: String) -> String:
	return ("%d %s" if number == 1 else "%d %ss") % [number, word]
