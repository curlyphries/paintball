extends GutTest
## data/catalog.tres: every key is unique and everything it points at exists.

var _catalog: GameCatalog


func before_all() -> void:
	_catalog = GameCatalog.load_default()


func test_catalog_loads() -> void:
	assert_not_null(_catalog, "%s should load as a GameCatalog" % GameCatalog.PATH)


func test_every_list_has_something_in_it() -> void:
	assert_gt(_catalog.weapons.size(), 0, "weapons")
	assert_gt(_catalog.bot_profiles.size(), 0, "bot_profiles")
	assert_gt(_catalog.bot_roles.size(), 0, "bot_roles")
	assert_gt(_catalog.modes.size(), 0, "modes")
	assert_gt(_catalog.maps.size(), 0, "maps")
	assert_gte(_catalog.teams.size(), 2, "a team match needs two team definitions")


func test_no_list_has_an_empty_slot() -> void:
	for def: WeaponDef in _catalog.weapons:
		assert_not_null(def, "weapons has an empty slot")
	for profile: BotProfile in _catalog.bot_profiles:
		assert_not_null(profile, "bot_profiles has an empty slot")
	for role: BotRoleDef in _catalog.bot_roles:
		assert_not_null(role, "bot_roles has an empty slot")
	for config: ModeConfig in _catalog.modes:
		assert_not_null(config, "modes has an empty slot")
	for info: MapInfo in _catalog.maps:
		assert_not_null(info, "maps has an empty slot")
	for team: TeamDef in _catalog.teams:
		assert_not_null(team, "teams has an empty slot")


func test_weapon_keys_are_unique() -> void:
	_assert_unique(_weapon_keys(), "weapon")


func test_bot_profile_keys_are_unique() -> void:
	var keys: Array[StringName] = []
	for profile: BotProfile in _catalog.bot_profiles:
		keys.append(profile.key)
	_assert_unique(keys, "bot profile")


func test_bot_role_keys_are_unique() -> void:
	_assert_unique(_role_keys(), "bot role")


func test_mode_keys_are_unique() -> void:
	_assert_unique(_mode_keys(), "mode")


func test_map_keys_are_unique() -> void:
	var keys: Array[StringName] = []
	for info: MapInfo in _catalog.maps:
		keys.append(info.key)
	_assert_unique(keys, "map")


func test_team_names_are_unique() -> void:
	var names: Array[StringName] = []
	for team: TeamDef in _catalog.teams:
		names.append(StringName(team.display_name))
	_assert_unique(names, "team name")


func test_every_map_scene_exists() -> void:
	for info: MapInfo in _catalog.maps:
		assert_ne(info.scene_path, "", "map %s has no scene_path" % info.key)
		assert_true(
			ResourceLoader.exists(info.scene_path),
			"map %s points at %s, which does not exist" % [info.key, info.scene_path]
		)


func test_every_mode_a_map_claims_exists() -> void:
	var modes: Array[StringName] = _mode_keys()
	for info: MapInfo in _catalog.maps:
		for mode_key: StringName in info.supported_modes:
			assert_has(modes, mode_key, "map %s supports unknown mode %s" % [info.key, mode_key])


func test_every_role_in_a_bot_role_mix_exists() -> void:
	var roles: Array[StringName] = _role_keys()
	for config: ModeConfig in _catalog.modes:
		for role_key: StringName in config.bot_role_mix:
			assert_has(roles, role_key, "mode %s uses unknown role %s" % [config.key, role_key])


func test_every_preferred_weapon_exists() -> void:
	var weapons: Array[StringName] = _weapon_keys()
	for role: BotRoleDef in _catalog.bot_roles:
		assert_has(
			weapons,
			role.preferred_weapon,
			"role %s prefers unknown weapon %s" % [role.key, role.preferred_weapon]
		)


func test_weapon_numbers_are_playable() -> void:
	for def: WeaponDef in _catalog.weapons:
		assert_gt(def.magazine, 0, "%s magazine" % def.key)
		assert_gt(def.muzzle_speed, 0.0, "%s muzzle_speed" % def.key)
		assert_gt(def.fire_interval, 0.0, "%s fire_interval" % def.key)
		assert_gt(def.reload_time, 0.0, "%s reload_time" % def.key)
		assert_gte(def.pellets, 1, "%s pellets" % def.key)
		assert_gte(def.spread, 0.0, "%s spread" % def.key)
		assert_lte(def.good_range_min, def.good_range_max, "%s good range" % def.key)


func test_bot_profile_ranges_are_the_right_way_round() -> void:
	for profile: BotProfile in _catalog.bot_profiles:
		assert_lte(profile.accuracy_min, profile.accuracy_max, "%s accuracy" % profile.key)
		assert_lte(profile.reaction_min, profile.reaction_max, "%s reaction" % profile.key)
		assert_gt(profile.fire_interval_mult, 0.0, "%s fire_interval_mult" % profile.key)
		assert_gt(profile.sight_range, 0.0, "%s sight_range" % profile.key)


func test_mode_numbers_are_playable() -> void:
	for config: ModeConfig in _catalog.modes:
		assert_gte(config.team_size, 1, "%s team_size" % config.key)
		assert_gte(config.score_to_win, 0, "%s score_to_win" % config.key)
		assert_gte(config.time_limit_seconds, 0, "%s time_limit_seconds" % config.key)
		if config.is_team_mode():
			assert_gte(config.team_count, 2, "%s team_count" % config.key)
			assert_lte(
				config.team_count, _catalog.teams.size(), "%s needs more team defs" % config.key
			)
		if config.uses_rounds():
			assert_gt(config.rounds_to_win, 0, "%s rounds_to_win" % config.key)


func test_every_mode_can_end() -> void:
	for config: ModeConfig in _catalog.modes:
		var can_end: bool = (
			config.score_to_win > 0 or config.time_limit_seconds > 0 or config.uses_rounds()
		)
		assert_true(can_end, "mode %s has no score target, no clock and no rounds" % config.key)


func test_lookups_find_things_by_key() -> void:
	for def: WeaponDef in _catalog.weapons:
		assert_eq(_catalog.weapon(def.key), def)
	for role: BotRoleDef in _catalog.bot_roles:
		assert_eq(_catalog.bot_role(role.key), role)
	for profile: BotProfile in _catalog.bot_profiles:
		assert_eq(_catalog.bot_profile(profile.key), profile)
	for config: ModeConfig in _catalog.modes:
		assert_eq(_catalog.mode(config.key), config)
	for info: MapInfo in _catalog.maps:
		assert_eq(_catalog.map(info.key), info)


func test_unknown_keys_fall_back_to_the_first_entry() -> void:
	assert_eq(_catalog.weapon(&"no_such_thing"), _catalog.weapons[0])
	assert_eq(_catalog.mode(&"no_such_thing"), _catalog.modes[0])
	assert_eq(_catalog.map(&"no_such_thing"), _catalog.maps[0])


func test_defaults_in_match_options_exist() -> void:
	var options := MatchOptions.new()
	assert_has(_mode_keys(), options.mode_key, "default mode")
	assert_eq(_catalog.map(options.map_key).key, options.map_key, "default map")
	assert_eq(_catalog.bot_profile(options.bot_profile_key).key, options.bot_profile_key)


func test_maps_for_mode_lists_only_maps_that_support_it() -> void:
	for config: ModeConfig in _catalog.modes:
		for info: MapInfo in _catalog.maps_for_mode(config.key):
			assert_true(info.supports(config.key))
	assert_eq(_catalog.maps_for_mode(&"no_such_mode").size(), 0)


func _weapon_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	for def: WeaponDef in _catalog.weapons:
		keys.append(def.key)
	return keys


func _role_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	for role: BotRoleDef in _catalog.bot_roles:
		keys.append(role.key)
	return keys


func _mode_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	for config: ModeConfig in _catalog.modes:
		keys.append(config.key)
	return keys


func _assert_unique(keys: Array[StringName], what: String) -> void:
	var seen: Dictionary[StringName, bool] = {}
	for key: StringName in keys:
		assert_ne(key, &"", "a %s has an empty key" % what)
		assert_false(seen.has(key), "%s key %s is used twice" % [what, key])
		seen[key] = true


func test_there_is_one_backup_marker() -> void:
	var backups: int = 0
	for def: WeaponDef in _catalog.weapons:
		if def.sidearm:
			backups += 1
	assert_eq(backups, 1)
	assert_true(_catalog.sidearm().sidearm)


func test_main_markers_are_every_other_one_in_the_order_they_are_listed() -> void:
	var mains: Array[WeaponDef] = _catalog.primaries()
	var listed: Array[WeaponDef] = _catalog.weapons.duplicate()
	listed.erase(_catalog.sidearm())
	assert_eq(mains, listed)
	assert_gt(mains.size(), 1, "there is something to pick from")


func test_every_marker_says_what_it_is_for() -> void:
	for def: WeaponDef in _catalog.weapons:
		assert_ne(def.blurb, "", "%s has a line for its card" % def.key)
		assert_between(def.move_scale, 0.8, 1.2, "%s" % def.key)


func test_bots_only_like_main_markers() -> void:
	for role: BotRoleDef in _catalog.bot_roles:
		var liked: WeaponDef = _catalog.find_weapon(role.preferred_weapon)
		assert_not_null(liked, "%s likes a marker that exists" % role.key)
		if liked != null:
			assert_false(liked.sidearm, "%s" % role.key)
