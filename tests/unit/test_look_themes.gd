extends GutTest
## The map themes in assets/themes/: the one each map uses is there, each is sane, and
## MapEnvironment puts a theme's numbers on the sun, the sky and the haze.

const THEME_FOLDER := "res://assets/themes/"
const ENVIRONMENT_SCENE := "res://scenes/maps/_environment.tscn"
const THEMES: PackedStringArray = ["industrial", "neon", "sunlit"]
const CLOSE := 0.001


func _theme(theme_name: String) -> MapTheme:
	return load(THEME_FOLDER + theme_name + ".tres") as MapTheme


func _environment(theme: MapTheme, level: int) -> MapEnvironment:
	var node: MapEnvironment = (load(ENVIRONMENT_SCENE) as PackedScene).instantiate()
	node.theme = theme
	add_child_autofree(node)
	# The level on disk belongs to whoever ran the tests last. Pin it.
	node.apply_graphics_level(level)
	return node


func test_every_promised_theme_loads() -> void:
	for theme_name: String in THEMES:
		var theme: MapTheme = _theme(theme_name)
		assert_not_null(theme, "%s is a MapTheme" % theme_name)
		if theme != null:
			assert_eq(theme.theme_name, theme_name, "it is named for its file")


func test_numbers_stay_in_a_usable_range() -> void:
	for theme_name: String in THEMES:
		var theme: MapTheme = _theme(theme_name)
		assert_between(theme.light_energy, 0.3, 1.6, "%s sun" % theme_name)
		assert_between(theme.ambient_energy, 0.2, 1.0, "%s shade" % theme_name)
		assert_between(theme.sun_height_degrees, 5.0, 90.0, "%s sun height" % theme_name)
		assert_between(theme.fog_strength, 0.0, 1.0, "%s haze" % theme_name)
		assert_gt(
			theme.fog_end_metres,
			theme.fog_begin_metres,
			"%s haze ends after it starts" % theme_name
		)
		assert_between(theme.glow_strength, 0.0, 1.0, "%s glow" % theme_name)
		assert_between(theme.exposure, 0.7, 1.3, "%s exposure" % theme_name)


func test_no_two_themes_share_a_sky() -> void:
	var seen: Dictionary[String, String] = {}
	for theme_name: String in THEMES:
		var theme: MapTheme = _theme(theme_name)
		var sky: String = "%s %s" % [theme.sky_top.to_html(false), theme.sky_horizon.to_html(false)]
		assert_false(seen.has(sky), "%s has the same sky as %s" % [theme_name, seen.get(sky, "")])
		seen[sky] = theme_name


func test_a_new_theme_has_gentle_defaults() -> void:
	var fresh := MapTheme.new()
	assert_eq(fresh.ground_tint, Color.WHITE, "a plain theme leaves ground materials alone")
	assert_eq(fresh.surface_tint, Color.WHITE, "and wall materials")
	assert_almost_eq(fresh.exposure, 1.0, CLOSE)


func test_the_environment_takes_its_sun_and_sky_from_the_theme() -> void:
	var theme: MapTheme = _theme("neon")
	var node: MapEnvironment = _environment(theme, MapGraphics.LOW)
	assert_almost_eq(node.sun.rotation_degrees.x, -theme.sun_height_degrees, 0.01, "sun height")
	assert_almost_eq(node.sun.rotation_degrees.y, theme.sun_turn_degrees, 0.01, "sun turn")
	var environment: Environment = node.world_env.environment
	var sky: ShaderMaterial = environment.sky.sky_material as ShaderMaterial
	assert_not_null(sky, "the sky is drawn by the cloud shader")
	assert_eq(sky.get_shader_parameter(&"top_color"), theme.sky_top)
	assert_eq(sky.get_shader_parameter(&"horizon_color"), theme.sky_horizon)
	assert_almost_eq(float(sky.get_shader_parameter(&"cloud_cover")), theme.cloud_cover, CLOSE)
	assert_eq(environment.ambient_light_color, theme.ambient_color)
	assert_almost_eq(environment.ambient_light_energy, theme.ambient_energy, CLOSE)
	assert_eq(
		environment.tonemap_mode, Environment.TONE_MAPPER_LINEAR, "colours come out as picked"
	)


func test_haze_by_distance_is_used_when_a_theme_gives_an_end() -> void:
	var theme: MapTheme = _theme("industrial")
	var environment: Environment = _environment(theme, MapGraphics.LOW).world_env.environment
	assert_true(environment.fog_enabled)
	assert_eq(environment.fog_mode, Environment.FOG_MODE_DEPTH)
	assert_almost_eq(environment.fog_depth_begin, theme.fog_begin_metres, CLOSE)
	assert_almost_eq(environment.fog_depth_end, theme.fog_end_metres, CLOSE)
	assert_almost_eq(environment.fog_density, theme.fog_strength, CLOSE)
	assert_eq(environment.fog_light_color, theme.fog_color)


func test_the_older_haze_still_works_from_fog_density() -> void:
	var theme := MapTheme.new()
	theme.fog_end_metres = 0.0
	theme.fog_density = 0.004
	var environment: Environment = _environment(theme, MapGraphics.LOW).world_env.environment
	assert_true(environment.fog_enabled)
	assert_eq(environment.fog_mode, Environment.FOG_MODE_EXPONENTIAL)
	assert_almost_eq(environment.fog_density, 0.004, CLOSE)
	theme.fog_density = 0.0
	var clear: Environment = _environment(theme, MapGraphics.LOW).world_env.environment
	assert_false(clear.fog_enabled, "a density of 0 turns haze off")


func test_a_map_with_no_theme_uses_its_manual_colours() -> void:
	var node: MapEnvironment = _environment(null, MapGraphics.LOW)
	var manual: MapTheme = node.active_theme()
	assert_eq(manual.sky_top, node.override_sky_top)
	assert_eq(manual.light_color, node.override_light_color)
	assert_almost_eq(manual.fog_density, node.override_fog_density, CLOSE)
	assert_almost_eq(node.sun.light_energy, node.override_light_energy, CLOSE)
