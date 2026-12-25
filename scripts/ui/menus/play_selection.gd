class_name PlaySelection
extends RefCounted
## The choices on the Play screen, kept valid against the catalog and turned into MatchOptions.

const DEFAULT_MODE: StringName = &"tdm"
const DEFAULT_PROFILE: StringName = &"normal"
const MIN_TEAM_SIZE := 1
const MAX_TEAM_SIZE := 5

var mode_key: StringName = DEFAULT_MODE
## Players per team. Free-for-all has twice this many players in total. 0 means the mode's own size.
var team_size: int = 0
var profile_key: StringName = DEFAULT_PROFILE
## Empty means the first map that suits the mode.
var map_key: StringName = &""
## What happens when you are tagged, in a mode that lets you come back.
var when_tagged: MatchOptions.WhenTagged = MatchOptions.WhenTagged.SOMEWHERE_NEW
var team_paint: bool = true
## The main marker to start with. Empty means the first one.
var marker_key: StringName = &""

var _catalog: GameCatalog


## `marker` is the main marker the player brought last time, if there was one.
func _init(catalog: GameCatalog, marker: StringName = &"") -> void:
	_catalog = catalog
	marker_key = marker
	make_valid()


func mode() -> ModeConfig:
	return _catalog.mode(mode_key)


func map() -> MapInfo:
	return _catalog.map(map_key)


func profile() -> BotProfile:
	return _catalog.bot_profile(profile_key)


## The main markers to choose from. The backup marker comes along by itself.
func markers() -> Array[WeaponDef]:
	return _catalog.primaries()


## Where the player's main marker sits in markers(). The first one if theirs isn't there.
func marker_index() -> int:
	var choices: Array[WeaponDef] = markers()
	for index: int in choices.size():
		if choices[index].key == marker_key:
			return index
	return 0


## Maps marked for the chosen mode. Every map if none is marked, because bases are
## worked out on unmarked maps, so the list is never empty while the catalog has maps.
func maps() -> Array[MapInfo]:
	var marked: Array[MapInfo] = _catalog.maps_for_mode(mode_key)
	return marked if not marked.is_empty() else _catalog.maps.duplicate()


## The team sizes on offer: 1 up to 5, or fewer if the chosen map is small.
func team_sizes() -> Array[int]:
	var top: int = MAX_TEAM_SIZE
	var info: MapInfo = map()
	if info != null:
		top = clampi(info.max_team_size, MIN_TEAM_SIZE, MAX_TEAM_SIZE)
	var sizes: Array[int] = []
	for size: int in range(MIN_TEAM_SIZE, top + 1):
		sizes.append(size)
	return sizes


## Switches mode and goes back to that mode's usual team size.
func set_mode(key: StringName) -> void:
	mode_key = key
	team_size = 0
	make_valid()


func is_team_mode() -> bool:
	var config: ModeConfig = mode()
	return config == null or config.is_team_mode()


## Only modes where a tagged player comes back and has a base have anything to choose here.
func shows_when_tagged() -> bool:
	var config: ModeConfig = mode()
	return config != null and config.asks_where_to_come_back()


## Swaps anything the catalog doesn't have (an old save, a removed map) for a sensible default.
func make_valid() -> void:
	if _catalog.modes.is_empty():
		return
	if not _catalog.has_mode(mode_key):
		mode_key = DEFAULT_MODE if _catalog.has_mode(DEFAULT_MODE) else _catalog.modes[0].key
	var config: ModeConfig = mode()
	var current_profile: BotProfile = profile()
	if current_profile != null and current_profile.key != profile_key:
		profile_key = _catalog.bot_profile(DEFAULT_PROFILE).key
	var choices: Array[MapInfo] = maps()
	var found: bool = false
	for info: MapInfo in choices:
		found = found or info.key == map_key
	if not found and not choices.is_empty():
		map_key = choices[0].key
	var sizes: Array[int] = team_sizes()
	if team_size <= 0:
		team_size = config.team_size
	team_size = clampi(team_size, sizes[0], sizes[sizes.size() - 1])
	if not markers().is_empty():
		marker_key = markers()[marker_index()].key


## "5v5", or "10 players" when everyone is on their own.
func size_text(size: int) -> String:
	if is_team_mode():
		return "%dv%d" % [size, size]
	return "%d players" % (size * 2)


## What the row on the Play screen shows for a size: the size and how many bots that
## means, such as "5v5 · 9 bots". This row is where the number of bots is chosen.
func size_choice(size: int) -> String:
	return "%s · %s" % [size_text(size), _bots(size * 2 - 1)]


## What the chosen size means in bots, in plain words.
func size_hint(size: int) -> String:
	if not is_team_mode():
		return "You against %s. Everyone for themselves." % _bots(size * 2 - 1)
	if size == 1:
		return "Just you against one bot."
	return "You and %s against %s." % [_bots(size - 1, "teammate"), _bots(size)]


## The headline of what Play will start, such as "5v5 Team Deathmatch on Courtyard".
func summary() -> String:
	var config: ModeConfig = mode()
	var info: MapInfo = map()
	if config == null or info == null:
		return ""
	var size: String = size_text(team_size)
	if not is_team_mode():
		size = "%d-player" % (team_size * 2)
	return "%s %s on %s" % [size, config.display_name, info.display_name]


## The rest of what was chosen, under the headline: the bots, how the match is won and
## where you come back after a tag when that is not the usual place. Such as "Normal bots.
## First to 20 tags, or most after 5 minutes. Back at your base."
func detail() -> String:
	var config: ModeConfig = mode()
	var bots: BotProfile = profile()
	if config == null or bots == null:
		return ""
	var text: String = "%s bots. %s" % [bots.display_name, PlayWords.win_summary(config)]
	if shows_when_tagged() and PlayWords.WHEN_TAGGED_SHORT[when_tagged] != "":
		text += " %s" % PlayWords.WHEN_TAGGED_SHORT[when_tagged]
	return text


func to_options(return_scene: String) -> MatchOptions:
	var options := MatchOptions.new()
	options.mode_key = mode_key
	options.map_key = map_key
	options.bot_profile_key = profile_key
	options.team_size = team_size
	options.fill_bots = true
	options.when_tagged = when_tagged
	options.team_paint = team_paint
	options.marker_key = marker_key
	options.remember_marker = true
	options.return_scene = return_scene
	return options


func _bots(count: int, word: String = "") -> String:
	var noun: String = "bot" if word.is_empty() else "bot %s" % word
	return "%d %s%s" % [count, noun, "" if count == 1 else "s"]
