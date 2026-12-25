class_name GameCatalog
extends Resource
## The one list of every weapon, difficulty, role, mode and map in the game.
## Adding content means adding a .tres file and listing it in data/catalog.tres.

const PATH := "res://data/catalog.tres"

@export var weapons: Array[WeaponDef] = []
@export var bot_profiles: Array[BotProfile] = []
@export var bot_roles: Array[BotRoleDef] = []
@export var modes: Array[ModeConfig] = []
@export var maps: Array[MapInfo] = []
@export var teams: Array[TeamDef] = []
## The numbers for coming back in after a tag, and what makes a place a fair one for it.
@export var returns: ReturnRules


static func load_default() -> GameCatalog:
	return load(PATH) as GameCatalog


func weapon(key: StringName) -> WeaponDef:
	for def: WeaponDef in weapons:
		if def.key == key:
			return def
	return weapons[0] if not weapons.is_empty() else null


## The marker with this key, or null. Unlike weapon(), never a stand-in.
func find_weapon(key: StringName) -> WeaponDef:
	for def: WeaponDef in weapons:
		if def.key == key:
			return def
	return null


## The markers that can be picked as a main marker, in the order they are listed.
func primaries() -> Array[WeaponDef]:
	var result: Array[WeaponDef] = []
	for def: WeaponDef in weapons:
		if not def.sidearm:
			result.append(def)
	return result


## The backup marker everybody carries, or null if the catalog has none.
func sidearm() -> WeaponDef:
	for def: WeaponDef in weapons:
		if def.sidearm:
			return def
	return null


func bot_profile(key: StringName) -> BotProfile:
	for profile: BotProfile in bot_profiles:
		if profile.key == key:
			return profile
	return bot_profiles[0] if not bot_profiles.is_empty() else null


func bot_role(key: StringName) -> BotRoleDef:
	for role: BotRoleDef in bot_roles:
		if role.key == key:
			return role
	return bot_roles[0] if not bot_roles.is_empty() else null


func mode(key: StringName) -> ModeConfig:
	for config: ModeConfig in modes:
		if config.key == key:
			return config
	return modes[0] if not modes.is_empty() else null


func map(key: StringName) -> MapInfo:
	for info: MapInfo in maps:
		if info.key == key:
			return info
	return maps[0] if not maps.is_empty() else null


func has_mode(key: StringName) -> bool:
	for config: ModeConfig in modes:
		if config.key == key:
			return true
	return false


func has_map(key: StringName) -> bool:
	for info: MapInfo in maps:
		if info.key == key:
			return true
	return false


func has_bot_profile(key: StringName) -> bool:
	for profile: BotProfile in bot_profiles:
		if profile.key == key:
			return true
	return false


func maps_for_mode(mode_key: StringName) -> Array[MapInfo]:
	var result: Array[MapInfo] = []
	for info: MapInfo in maps:
		if info.supports(mode_key):
			result.append(info)
	return result
